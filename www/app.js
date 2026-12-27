/* Your Hoster – App (Android, iPhone). Talks to the panel's app API, no website inside.
   Rebuilt on Ionic Framework (self-hosted web components in www/ionic). */
(() => {
    'use strict';

    const VERSION = '2.1.0';
    const DEFAULT_API = 'https://yourhoster.at/api/v1/app';
    const API = (() => { try { return localStorage.getItem('yh-api') || DEFAULT_API; } catch { return DEFAULT_API; } })();
    const WEB = API.replace(/\/api\/v1\/app\/?$/, '');
    const Cap = window.Capacitor;
    const native = !!(Cap && Cap.isNativePlatform && Cap.isNativePlatform());
    const platform = Cap && Cap.getPlatform ? Cap.getPlatform() : 'web';
    const P = (Cap && Cap.Plugins) || {};
    const desktop = window.yhDesktop || null; // Windows app (Electron)

    /* ---------- helpers ---------- */
    const $ = (s, r = document) => r.querySelector(s);
    const $$ = (s, r = document) => [...r.querySelectorAll(s)];
    const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
    /** Android gets Material Design 3 (navigation bar, Material Symbols, filled fields); iPhone keeps its own look */
    const MD3 = platform === 'android' || /[?&]md3\b/.test(location.search);
    if (MD3) { document.documentElement.classList.add('md3'); document.querySelector('meta[name=theme-color]')?.setAttribute('content', '#111318'); }
    const mdIcon = (d, cls) => `<svg class="ic md ${cls}" viewBox="0 -960 960 960" fill="currentColor" aria-hidden="true">${d}</svg>`;
    const icon = (n, cls = '') => (MD3 && (window.ICONS_MD || {})[n]) ? mdIcon(window.ICONS_MD[n], cls)
        : `<svg class="ic ${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${(window.ICONS || {})[n] || ''}</svg>`;
    const bytes = (b) => { b = Number(b) || 0; if (b < 1024 ** 2) return (b / 1024).toFixed(0) + ' KB'; if (b < 1024 ** 3) return (b / 1024 ** 2).toFixed(0) + ' MB'; return (b / 1024 ** 3).toFixed(1).replace('.', ',') + ' GB'; };
    const uptime = (s) => { s = Number(s) || 0; const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60); return d ? `${d} T ${h} Std` : h ? `${h} Std ${m} Min` : `${m} Min`; };
    const haptic = () => { try { P.Haptics?.impact({ style: 'LIGHT' }); } catch {} };
    const STATES = { running: 'Online', starting: 'Startet …', stopping: 'Stoppt …', offline: 'Offline', installing: 'Wird installiert …', suspended: 'Pausiert', unknown: '…' };

    /** Read a form control's value by name (works for ion-input/ion-select/native). */
    const fel = (root, name) => (root ? root.querySelector(`[name="${name}"]`) : null);
    const fv = (root, name) => {
        const el = fel(root, name);
        if (!el) return '';
        if (el.tagName === 'ION-CHECKBOX' || el.tagName === 'ION-TOGGLE') return !!el.checked;
        return el.value ?? '';
    };
    const fc = (root, name) => !!fel(root, name)?.checked;

    /** Enter inside an ion-input submits the form (native implicit submission doesn't reach shadow inputs). */
    function bindEnter(form) {
        form.addEventListener('keydown', (e) => {
            if (e.key === 'Enter' && e.target && e.target.tagName === 'ION-INPUT') {
                e.preventDefault();
                try { form.requestSubmit(); } catch { form.querySelector('[type=submit]')?.click(); }
            }
        });
    }

    /** Wait until Ionic components are defined & hydrated before first render. */
    async function ionReady() {
        try {
            const tags = ['ion-app', 'ion-header', 'ion-toolbar', 'ion-buttons', 'ion-button', 'ion-content', 'ion-refresher',
                'ion-refresher-content', 'ion-list', 'ion-item', 'ion-badge', 'ion-card', 'ion-input', 'ion-select',
                'ion-select-option', 'ion-textarea', 'ion-checkbox', 'ion-toggle', 'ion-tab-bar', 'ion-tab-button',
                'ion-modal', 'ion-alert', 'ion-toast', 'ion-skeleton-text', 'ion-progress-bar', 'ion-segment',
                'ion-segment-button', 'ion-label', 'ion-backdrop'];
            await Promise.all([...new Set(tags)].map((t) => customElements.whenDefined(t)));
            const probe = document.createElement('ion-button');
            document.body.appendChild(probe);
            await probe.componentOnReady();
            probe.remove();
        } catch { /* components may still upgrade later */ }
    }

    let toastEl = null;
    function toast(text, err = false) {
        try { toastEl?.dismiss?.(); } catch {}
        const t = document.createElement('ion-toast');
        t.message = String(text ?? '');
        t.duration = 3200;
        // Android: a Material snackbar at the bottom, above the navigation bar
        const bar = MD3 ? document.getElementById('yh-tabbar') : null;
        t.position = MD3 ? 'bottom' : 'top';
        if (bar && !bar.classList.contains('hidden')) t.positionAnchor = bar;
        t.cssClass = err ? 'yh-toast err' : 'yh-toast';
        document.body.appendChild(t);
        toastEl = t;
        const done = () => { if (toastEl === t) toastEl = null; try { t.remove(); } catch {} };
        t.onDidDismiss?.().then(done).catch(done);
        t.present().catch(() => { try { t.isOpen = true; } catch {} });
    }

    /** Native-style confirm built on ion-alert. Resolves true when confirmed. */
    function confirmDlg(msg, okLabel = 'OK') {
        return new Promise((resolve) => {
            const a = document.createElement('ion-alert');
            a.message = String(msg ?? '');
            a.buttons = [{ text: 'Abbrechen', role: 'cancel' }, { text: okLabel, role: 'ok' }];
            a.backdropDismiss = false;
            a.addEventListener('didDismiss', (e) => { try { a.remove(); } catch {} resolve(e?.detail?.role === 'ok'); });
            document.body.appendChild(a);
            a.isOpen = true;
        });
    }

    /* ---------- storage ---------- */
    const store = {
        async get(k) { try { if (P.Preferences) return (await P.Preferences.get({ key: k })).value; } catch {} try { return localStorage.getItem(k); } catch { return null; } },
        async set(k, v) { try { if (P.Preferences) return void (await P.Preferences.set({ key: k, value: v })); } catch {} try { localStorage.setItem(k, v); } catch {} },
        async del(k) { try { if (P.Preferences) return void (await P.Preferences.remove({ key: k })); } catch {} try { localStorage.removeItem(k); } catch {} },
    };

    /* ---------- API ---------- */
    let token = null;
    let me = null;

    /** fetch that gives up after `ms`: a half-dead connection must not leave a button locked forever */
    async function fetchT(url, init, ms) {
        const ctl = new AbortController();
        const timer = setTimeout(() => ctl.abort(), ms);
        try { return await fetch(url, { ...init, signal: ctl.signal }); }
        catch (e) {
            if (ctl.signal.aborted) throw Object.assign(new Error('Der Server antwortet gerade nicht. Prüf dein Internet und versuch es nochmal.'), { offline: true, timeout: true });
            throw Object.assign(new Error('Keine Verbindung. Prüfe dein Internet.'), { offline: true });
        } finally { clearTimeout(timer); }
    }

    async function api(path, opts = {}) {
        const headers = { Accept: 'application/json', 'X-YH-App': `${platform === 'ios' ? 'ios' : platform === 'android' ? 'android' : 'web'}/${VERSION}` };
        if (token) headers.Authorization = 'Bearer ' + token;
        if (opts.body !== undefined) headers['Content-Type'] = 'application/json';
        const res = await fetchT(API + path, { method: opts.method || 'GET', headers, body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined }, opts.timeout || 20000);
        let data = {};
        try { data = await res.json(); } catch {}
        if (res.status === 401 && token) { await signOut(true); throw new Error('Bitte melde dich neu an.'); }
        if (!res.ok && res.status !== 202) {
            const first = data.errors ? Object.values(data.errors)[0]?.[0] : null;
            throw Object.assign(new Error(first || data.message || 'Etwas ist schiefgelaufen.'), { status: res.status, data });
        }
        return Object.assign(data, { _status: res.status });
    }

    async function apiForm(path, formData) {
        const res = await fetchT(API + path, { method: 'POST', headers: { Accept: 'application/json', Authorization: 'Bearer ' + token }, body: formData }, 90000);
        let data = {};
        try { data = await res.json(); } catch {}
        if (!res.ok) throw new Error((data.errors && Object.values(data.errors)[0]?.[0]) || data.message || 'Etwas ist schiefgelaufen.');
        return data;
    }

    /** Runs fn once at a time for this control: locked until the answer is there (no double charges, no double sends). */
    async function busy(ctl, fn) {
        if (!ctl || ctl.dataset.busy) return;
        ctl.dataset.busy = '1';
        const was = ctl.disabled;
        try { ctl.disabled = true; } catch {}
        try { return await fn(); }
        finally { delete ctl.dataset.busy; try { ctl.disabled = was; } catch {} }
    }

    /** submit handler that runs once at a time: the form's button stays locked until the answer is there */
    const once = (fn) => async (e) => {
        e.preventDefault();
        const f = e.currentTarget;
        if (!f || f.dataset.busy) return;
        f.dataset.busy = '1';
        const btn = f.querySelector('[type=submit]');
        try { if (btn) btn.disabled = true; } catch {}
        try { return await fn(e); }
        finally { delete f.dataset.busy; try { if (btn) btn.disabled = false; } catch {} }
    };

    const SSO_ICON = {
        google: '<svg class="ic sso" viewBox="0 0 24 24" aria-hidden="true"><path fill="#EA4335" d="M12 10.2v3.9h5.5c-.2 1.3-1.6 3.8-5.5 3.8-3.3 0-6-2.7-6-6.1s2.7-6.1 6-6.1c1.9 0 3.1.8 3.8 1.5l2.6-2.5C16.8 3.2 14.6 2.2 12 2.2 6.6 2.2 2.2 6.6 2.2 12s4.4 9.8 9.8 9.8c5.7 0 9.4-4 9.4-9.6 0-.6-.1-1.1-.2-1.6H12z"/></svg>',
        discord: '<svg class="ic sso" viewBox="0 0 24 24" fill="#5865F2" aria-hidden="true"><path d="M20.3 4.4A19.8 19.8 0 0 0 15.4 3l-.6 1.3a18.3 18.3 0 0 0-5.6 0L8.6 3a19.7 19.7 0 0 0-4.9 1.5C.6 9.1-.3 13.6.1 18.1a19.9 19.9 0 0 0 6 3l1.3-2.1a12.9 12.9 0 0 1-2-1l.5-.4a14.2 14.2 0 0 0 12.2 0l.5.4c-.6.4-1.3.7-2 1l1.3 2.1a19.8 19.8 0 0 0 6-3c.5-5.2-.8-9.7-3.6-13.7ZM8 15.3c-1.2 0-2.2-1.1-2.2-2.4s1-2.4 2.2-2.4 2.2 1.1 2.2 2.4-1 2.4-2.2 2.4Zm8 0c-1.2 0-2.2-1.1-2.2-2.4s1-2.4 2.2-2.4 2.2 1.1 2.2 2.4-1 2.4-2.2 2.4Z"/></svg>',
        apple: '<svg class="ic sso" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M16.4 12.6c0-2.5 2-3.7 2.1-3.8-1.2-1.7-3-1.9-3.6-2-1.5-.2-3 .9-3.8.9-.8 0-2-.9-3.3-.9-1.7 0-3.3 1-4.2 2.5-1.8 3.1-.5 7.7 1.3 10.2.9 1.2 1.9 2.6 3.2 2.6 1.3-.1 1.8-.8 3.3-.8 1.6 0 2 .8 3.3.8 1.4 0 2.3-1.3 3.1-2.5 1-1.4 1.4-2.8 1.4-2.9-.1 0-2.8-1.1-2.8-4.1zM13.9 5.1c.7-.9 1.2-2 1-3.1-1 0-2.2.7-2.9 1.5-.6.7-1.2 1.9-1.1 3 1.1.1 2.2-.6 3-1.4z"/></svg>',
    };

    /* ---------- usage statistics: Firebase Analytics, Android only, only after the user says yes ---------- */
    const analytics = {
        on: false,
        available: () => native && platform === 'android' && !!P.FirebaseAnalytics,
        /** 'yes' | 'no' | null (not asked yet) */
        choice: () => store.get('analytics_consent'),
        async apply(yes) {
            this.on = !!yes && this.available();
            if (!this.available()) return;
            const st = yes ? 'GRANTED' : 'DENIED';
            try {
                // advertising stays off in every case, only anonymous usage counting can be switched on
                await P.FirebaseAnalytics.setConsent({ analyticsStorage: st, adStorage: 'DENIED', adUserData: 'DENIED', adPersonalization: 'DENIED' });
                await P.FirebaseAnalytics.setEnabled({ enabled: !!yes });
                if (!yes) await P.FirebaseAnalytics.resetAnalyticsData();
            } catch {}
        },
        async set(yes) { await store.set('analytics_consent', yes ? 'yes' : 'no'); await this.apply(yes); },
        async init() { if (this.available()) await this.apply((await this.choice()) === 'yes'); },
        screen(name) { if (this.on) P.FirebaseAnalytics.setCurrentScreen({ screenName: name, screenClassOverride: name }).catch(() => {}); },
        event(name, params = {}) { if (this.on) P.FirebaseAnalytics.logEvent({ name, params }).catch(() => {}); },
        /** asks once, after the first sign-in; never blocks the app */
        async askOnce() {
            if (!this.available() || (await this.choice())) return;
            sheet(`<h3>Darf die App mitzählen?</h3>
                <p>Wir würden gern anonym sehen, welche Bereiche der App benutzt werden und wo sie hängt, damit wir sie verbessern können. Dafür nutzen wir Google Firebase Analytics.</p>
                <p class="small muted">Gezählt werden nur aufgerufene Bereiche, App-Version und Gerätetyp. Keine Werbung, keine Werbe-ID, nichts aus deinen Servern oder Dateien. Du kannst das jederzeit unter Konto › Nutzungsstatistik ändern.</p>
                <div class="btn-row"><ion-button class="btn ghost" data-no>Nein danke</ion-button><ion-button class="btn" data-yes>Erlauben</ion-button></div>`, (sh, close) => {
                $('[data-yes]', sh).addEventListener('click', async () => { await this.set(true); this.event('analytics_opt_in'); close(); toast('Danke! Du kannst das unter Konto ändern.'); });
                $('[data-no]', sh).addEventListener('click', async () => { await this.set(false); close(); });
            }, async () => { if (!(await this.choice())) await store.set('analytics_consent', 'no'); });
        },
    };
    const screenName = (fn) => String(fn?.name || 'screen').replace(/Screen$/, '');

    async function openExternal(url) {
        try { if (P.Browser) return await P.Browser.open({ url, presentationStyle: 'popover' }); } catch {}
        window.open(url, '_blank', 'noopener');
    }

    /** Opens a panel page in the browser, already signed in (ordering, PayPal, settings). */
    async function openPanel(path) {
        try {
            const { url } = await api('/handoff', { method: 'POST', body: { path } });
            await openExternal(url);
        } catch (e) { toast(e.message, true); }
    }

    /* ---------- navigation ---------- */
    const app = () => $('#app');
    const TABS = [
        ['overview', 'Übersicht', 'house', overviewScreen],
        ['services', 'Dienste', 'layers', servicesScreen],
        ['support', 'Support', 'life-buoy', supportScreen],
        ['billing', 'Finanzen', 'euro', billingScreen],
        ['account', 'Konto', 'circle-user', accountScreen],
    ];
    let tab = 'overview';
    const stack = []; // sub screens on top of the tab
    const timers = new Set();

    function every(ms, fn) { const id = setInterval(fn, ms); timers.add(id); return id; }
    function clearTimers() { timers.forEach(clearInterval); timers.clear(); }

    function tabbar(show = true) {
        let bar = $('.tabbar');
        if (!bar) {
            bar = document.createElement('ion-tab-bar');
            bar.className = 'tabbar';
            bar.id = 'yh-tabbar';
            bar.innerHTML = TABS.map(([id, label, ic]) => MD3
                // M3 navigation bar: the icon sits in a pill (active indicator), filled when selected
                ? `<ion-tab-button data-tab="${id}" tab="${id}"><span class="ind">${icon(ic, 'off')}${(window.ICONS_MD_FILL || {})[ic] ? mdIcon(window.ICONS_MD_FILL[ic], 'on') : icon(ic, 'on')}</span><span class="lbl">${label}</span></ion-tab-button>`
                : `<ion-tab-button data-tab="${id}" tab="${id}">${icon(ic)}<span>${label}</span></ion-tab-button>`).join('');
            bar.addEventListener('click', (e) => { const b = e.target.closest('[data-tab]'); if (b) { haptic(); showTab(b.dataset.tab); } });
            document.body.appendChild(bar);
        }
        bar.classList.toggle('hidden', !show);
        $$('[data-tab]', bar).forEach((b) => { b.selected = b.dataset.tab === tab; });
    }

    function newScreen(sub) {
        const el = document.createElement('section');
        el.className = 'screen' + (sub ? ' sub' : '');
        app().appendChild(el);
        return el;
    }

    async function showTab(id) {
        clearTimers();
        tab = id;
        stack.length = 0;
        app().innerHTML = '';
        tabbar(true);
        const el = newScreen(false);
        analytics.screen('tab_' + id);
        await TABS.find((t) => t[0] === id)[3](el);
    }

    async function push(fn, ...args) {
        clearTimers();
        const el = newScreen(true);
        stack.push({ el, fn, args });
        analytics.screen(screenName(fn));
        await fn(el, ...args);
    }

    function pop() {
        const top = stack.pop();
        if (!top) return false;
        clearTimers();
        top.el.classList.add('leaving');
        setTimeout(() => top.el.remove(), 200);
        const under = stack[stack.length - 1];
        if (under) { under.el.innerHTML = ''; under.fn(under.el, ...under.args); } // refresh (e.g. after reply)
        else { const root = $('.screen:not(.sub)', app()); if (root) { root.innerHTML = ''; TABS.find((t) => t[0] === tab)[3](root); } }
        return true;
    }

    /** typing in a form marks its screen: coming back to the app must not wipe what was typed */
    document.addEventListener('ionInput', (e) => { const sc = e.target?.closest?.('.screen'); if (sc) sc.dataset.dirty = '1'; });
    document.addEventListener('ionChange', (e) => { const sc = e.target?.closest?.('.screen'); if (sc && e.target?.closest?.('form')) sc.dataset.dirty = '1'; });
    const topScreen = () => stack[stack.length - 1]?.el || $('.screen:not(.sub)', app());
    const hasDraft = () => !!topScreen()?.dataset.dirty || !!document.querySelector('ion-modal.yh-sheet, ion-alert');

    function refresh() {
        clearTimers();
        const sc = topScreen(); if (sc) delete sc.dataset.dirty;
        const top = stack[stack.length - 1];
        if (top) { top.el.innerHTML = ''; return top.fn(top.el, ...top.args); }
        const root = $('.screen:not(.sub)', app());
        if (root) { root.innerHTML = ''; return TABS.find((t) => t[0] === tab)[3](root); }
    }

    /* Ionic page shell: header (back/actions) + scrollable content */
    const backButton = (back) => MD3
        ? `<ion-button class="yh-back" data-back aria-label="Zurück zu ${esc(back)}">${icon('arrow-left')}</ion-button>`
        : `<ion-button class="yh-back" data-back>${icon('chevron-left')}<span>${esc(back)}</span></ion-button>`;
    const hdr = (back = '', actions = '') => `<ion-header class="yh-header"><ion-toolbar>${back ? `<ion-buttons slot="start">${backButton(back)}</ion-buttons>` : ''}${actions ? `<ion-buttons slot="end">${actions}</ion-buttons>` : ''}</ion-toolbar></ion-header>`;
    const page = (inner) => `<ion-content class="yh-content">${inner}</ion-content>`;
    const backBtn = (label = 'Zurück') => hdr(label);
    const roundBtn = (attr, ic, label) => `<ion-button class="round" type="button" ${attr} aria-label="${esc(label)}">${icon(ic)}</ion-button>`;
    const refresher = `<ion-refresher slot="fixed"><ion-refresher-content></ion-refresher-content></ion-refresher>`;
    function bindRefresher(el) {
        $('ion-refresher', el)?.addEventListener('ionrefresh', (e) => {
            try { e.target.complete(); } catch {}
            setTimeout(() => { if (el.isConnected) refresh(); }, 250);
        });
    }
    document.addEventListener('click', (e) => { if (e.target.closest('[data-back]')) { haptic(); pop(); } });

    function loading(el, n = 3) { el.insertAdjacentHTML('beforeend', '<ion-skeleton-text animated class="skeleton"></ion-skeleton-text>'.repeat(n)); }
    function failed(el, err, retry) {
        $$('.skeleton', el).forEach((s) => s.remove());
        el.insertAdjacentHTML('beforeend', `<div class="empty">${icon(err.offline ? 'wifi-off' : 'circle-alert')}<div>${esc(err.message)}</div><ion-button class="btn ghost" data-retry>Nochmal versuchen</ion-button></div>`);
        $('[data-retry]', el).addEventListener('click', retry);
    }

    /** Bottom sheet built on ion-modal. onReady receives (contentEl, close). */
    function sheet(html, onReady, onClose) {
        const modal = document.createElement('ion-modal');
        modal.className = 'yh-sheet';
        modal.innerHTML = `<div class="sheet">${html}</div>`;
        let closed = false;
        const close = () => { if (closed) return; closed = true; try { modal.isOpen = false; } catch {} };
        modal.addEventListener('didDismiss', () => { try { modal.remove(); } catch {} try { onClose?.(); } catch {} });
        document.body.appendChild(modal);
        try { modal.isOpen = true; } catch {}
        onReady?.(modal.querySelector('.sheet'), close);
        return close;
    }

    async function copy(text) {
        try { if (P.Clipboard) await P.Clipboard.write({ string: text }); else await navigator.clipboard.writeText(text); toast('Kopiert'); haptic(); }
        catch { toast('Kopieren ging nicht', true); }
    }

    /* ---------- login ---------- */
    async function signedIn(res, method) {
        token = res.token;
        me = res.user;
        await store.set('token', token);
        widgetSave();
        haptic();
        analytics.event('login', { method });
        await showTab('overview');
        setupPush();
        desktopPoll();
        setTimeout(() => analytics.askOnce(), 1500);
    }

    /* ---------- Google / Discord / Apple: sign in in the browser, come back with a one-time code (PKCE) ---------- */
    const b64url = (buf) => btoa(String.fromCharCode(...new Uint8Array(buf))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
    async function browserLogin(provider) {
        if (!crypto?.subtle) throw new Error('Dein Gerät unterstützt diese Anmeldung nicht. Melde dich mit E-Mail und Passwort an.');
        const verifier = b64url(crypto.getRandomValues(new Uint8Array(32)));
        const challenge = b64url(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verifier)));
        await store.set('pkce', JSON.stringify({ verifier, at: Date.now() }));
        await openExternal(`${WEB}/app-login?challenge=${challenge}&provider=${encodeURIComponent(provider)}`);
    }
    let finishing = false;
    async function finishBrowserLogin(url) {
        const code = new URL(url.replace(/^yourhoster:\/\//, 'https://x/')).searchParams.get('code');
        if (!code || finishing || token) return;
        finishing = true;
        try { P.Browser?.close(); } catch {}
        try {
            const saved = JSON.parse((await store.get('pkce')) || 'null');
            await store.del('pkce');
            if (!saved?.verifier || Date.now() - saved.at > 15 * 60_000) throw new Error('Die Anmeldung ist abgelaufen. Bitte versuch es nochmal.');
            const res = await api('/login/code', { method: 'POST', body: { code, verifier: saved.verifier, device: deviceName() } });
            await signedIn(res, 'browser');
        } catch (ex) {
            if (!token) loginScreen();
            toast(ex.message || 'Die Anmeldung hat nicht geklappt.', true);
        } finally { finishing = false; }
    }
    const isAuthUrl = (u) => /^yourhoster:\/\/auth\b/.test(String(u || ''));

    function loginScreen() {
        clearTimers();
        app().innerHTML = '';
        tabbar(false);
        const el = newScreen(false);
        let step = 'password';
        el.innerHTML = page(`<form class="login" autocomplete="on" novalidate>
            <img class="logo" src="logo.png" alt="">
            <h1 class="title" style="margin-top:0">Willkommen</h1>
            <p class="subtitle">Melde dich mit deinem Your-Hoster-Konto an.</p>
            <div class="field"><span>E-Mail oder Benutzername</span><ion-input class="input" name="email" type="email" inputmode="email" autocomplete="username" autocapitalize="none" maxlength="190" fill="solid" enterkeyhint="next"></ion-input></div>
            <div class="field"><span>Passwort</span><ion-input class="input" name="password" type="password" autocomplete="current-password" maxlength="200" fill="solid" enterkeyhint="go"></ion-input></div>
            <div class="field" data-code hidden><span>Code aus der Authenticator-App (oder Wiederherstellungscode)</span><ion-input class="input mono" name="code" inputmode="numeric" autocomplete="one-time-code" maxlength="20" fill="solid"></ion-input></div>
            <div class="error-text" data-err></div>
            <ion-button class="btn" type="submit" expand="block">Anmelden</ion-button>
            <div class="links"><a href="#" data-web="/forgot-password">Passwort vergessen?</a><a href="#" data-web="/register">Konto erstellen</a></div>
            <div class="or"><span>oder</span></div>
            <ion-button class="btn ghost social google" expand="block" data-sso="google" type="button">${SSO_ICON.google}Mit Google anmelden</ion-button>
            <ion-button class="btn ghost social discord" expand="block" data-sso="discord" type="button">${SSO_ICON.discord}Mit Discord anmelden</ion-button>
            ${platform === 'ios' ? `<ion-button class="btn ghost social apple" expand="block" data-sso="apple" type="button">${SSO_ICON.apple}Mit Apple anmelden</ion-button>` : ''}
            <p class="muted small center" style="margin-top:14px">Google und Discord öffnen kurz den Browser, danach geht es automatisch zurück in die App.</p>
        </form>`);
        const form = $('form', el);
        bindEnter(form);
        $$('[data-web]', el).forEach((a) => a.addEventListener('click', (e) => { e.preventDefault(); openExternal(WEB + a.dataset.web); }));
        $$('[data-sso]', el).forEach((b) => b.addEventListener('click', () => { haptic(); browserLogin(b.dataset.sso).catch((ex) => toast(ex.message || 'Das ging gerade nicht.', true)); }));
        form.addEventListener('submit', async (e) => {
            e.preventDefault();
            const btn = form.querySelector('[type=submit]');
            if (btn.disabled) return; // Enter while signing in: not twice
            const err = $('[data-err]', form);
            err.textContent = '';
            btn.disabled = true;
            try {
                const body = { email: String(fv(form, 'email')).trim(), password: fv(form, 'password'), device: deviceName() };
                if (step === 'code') body.code = String(fv(form, 'code')).trim();
                const res = await api('/login', { method: 'POST', body });
                if (res._status === 202 && res.two_factor) {
                    step = 'code';
                    $('[data-code]', form).hidden = false;
                    fel(form, 'code')?.setFocus?.();
                    err.textContent = '';
                    return;
                }
                await signedIn(res, step === 'code' ? 'password_2fa' : 'password');
            } catch (ex) {
                err.textContent = ex.message;
                if (ex.data?.two_factor) { step = 'code'; $('[data-code]', form).hidden = false; }
            } finally { btn.disabled = false; }
        });
    }

    function deviceName() {
        const ua = navigator.userAgent;
        const m = ua.match(/Android [\d.]+; ([^;)]+)/);
        if (m) return m[1].replace(/ Build.*/, '').trim().slice(0, 40);
        if (/iPhone/.test(ua)) return 'iPhone';
        if (/iPad/.test(ua)) return 'iPad';
        if (desktop) return 'PC (Windows)';
        return platform === 'android' ? 'Android' : 'Handy';
    }

    async function signOut(expired = false) {
        if (!expired && token) { try { await api('/logout', { method: 'POST', body: {} }); } catch {} }
        token = null; me = null; lastUnread = null;
        desktop?.setUnread(0);
        await store.del('token');
        try { await P.WidgetBridge?.clear(); } catch {}
        loginScreen();
        if (expired) toast('Bitte melde dich neu an.', true);
    }

    /* ---------- Übersicht ---------- */
    async function overviewScreen(el) {
        el.innerHTML = hdr('', roundBtn('data-notes', 'bell', 'Mitteilungen')) + page(`${refresher}
            <h1 class="title">Übersicht</h1><p class="subtitle" data-greet>&nbsp;</p><div data-body></div>`);
        bindRefresher(el);
        $('[data-notes]', el).addEventListener('click', () => push(notificationsScreen));
        const body = $('[data-body]', el);
        loading(body);
        let d;
        try { d = await api('/overview'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = '';
        $('[data-greet]', el).textContent = d.greeting;
        if (d.unread) $('[data-notes]', el).insertAdjacentHTML('beforeend', '<span class="dot"></span>');

        if (d.welcome) {
            const w = d.welcome;
            body.insertAdjacentHTML('beforeend', `<ion-card class="card"><div class="hint-head"><div class="hint-badge info">${icon('star')}</div><div><b>Erste Schritte</b><span>${w.done} von ${w.total} erledigt</span></div>
                <button class="pill" data-wdone style="margin-left:auto">Ausblenden</button></div><div class="wbar"><ion-progress-bar value="${(w.done / w.total).toFixed(3)}"></ion-progress-bar></div>
                <ion-list lines="full" class="plain">${w.steps.map((st, i) => `<ion-item button class="row ${st.done ? '' : 'link'}" data-ws="${i}" ${st.done ? 'disabled' : ''}><span class="ri" style="color:${st.done ? 'var(--ok)' : 'var(--muted)'}">${icon(st.done ? 'circle-check' : 'circle-alert')}</span><span class="rb"><span class="rt" style="${st.done ? 'text-decoration:line-through;color:var(--muted)' : ''}">${esc(st.label)}</span></span></ion-item>`).join('')}</ion-list></ion-card>`);
            const stepGo = { email: () => push(profileScreen), server: () => push(shopScreen), '2fa': () => push(securityScreen), page: () => showTab('services'), discord: (st) => openExternal(st.url) };
            $$('[data-ws]', body).forEach((b) => b.addEventListener('click', () => { const st = w.steps[b.dataset.ws]; stepGo[st.key]?.(st); }));
            $('[data-wdone]', body).addEventListener('click', async () => { try { await api('/welcome/done', { method: 'POST', body: {} }); refresh(); } catch (e) { toast(e.message, true); } });
        }
        const lv = { error: ['err', 'circle-x'], warning: ['warn', 'alert-triangle'], info: ['info', 'info'] };
        if (d.hints.length) {
            const bad = d.hints.some((h) => h.level === 'error');
            body.insertAdjacentHTML('beforeend', `<ion-card class="card hints"><div class="hint-head"><div class="hint-badge ${bad ? 'err' : 'info'}">${icon(bad ? 'x' : 'info')}</div>
                <div><b>${d.hints.length === 1 ? '1 Hinweis' : d.hints.length + ' Hinweise'}</b><span>Bitte prüfe die folgenden Punkte.</span></div></div>
                <ion-list lines="full" class="plain">${d.hints.map((h, i) => `<ion-item button class="row ${lv[h.level]?.[0] || 'info'}" data-hint="${i}"><span class="ri">${icon(lv[h.level]?.[1] || 'info')}</span><span class="rb"><span class="rt">${esc(h.text)}</span></span></ion-item>`).join('')}</ion-list></ion-card>`);
            $$('[data-hint]', body).forEach((b) => b.addEventListener('click', () => go(d.hints[b.dataset.hint].to)));
        } else {
            body.insertAdjacentHTML('beforeend', `<ion-card class="card"><div class="hint-head" style="border:0;margin:0;padding:0"><div class="hint-badge ok">${icon('check')}</div><div><b>Alles in Ordnung</b><span>Keine offenen Punkte.</span></div></div></ion-card>`);
        }

        body.insertAdjacentHTML('beforeend', `<ion-card class="card"><div class="card-label">Monatlich</div><div class="big">${esc(d.monthly)}</div>
            ${d.next_payment ? `<ion-item lines="none" class="row warn"><span class="ri">${icon('clock')}</span><span class="rb"><span class="rt" style="color:var(--text)">Nächste Zahlung am ${esc(d.next_payment.label)}</span><span class="rs">${esc(d.next_payment.server)} · ${esc(d.next_payment.amount)}</span></span></ion-item>` : ''}
            <ion-item button lines="none" class="row link" data-order><span class="ri">${icon('plus')}</span><span class="rb"><span class="rt">Server bestellen</span></span></ion-item></ion-card>`);
        $('[data-order]', body).addEventListener('click', () => push(shopScreen));

        body.insertAdjacentHTML('beforeend', `<h2 class="section">Deine Server <a href="#" data-all>Alle</a></h2>`);
        $('[data-all]', body).addEventListener('click', (e) => { e.preventDefault(); showTab('services'); });
        body.insertAdjacentHTML('beforeend', serverList(d.servers, 'Noch keine Server. Bestell dir deinen ersten!'));
        bindServers(body, d.servers);

        if (d.status) {
            const st = d.status;
            const look = { ok: ['circle-check', 'var(--ok)'], warn: ['alert-triangle', 'var(--warn)'], bad: ['circle-x', 'var(--err)'], maintenance: ['settings', 'var(--info)'], unknown: ['circle-alert', 'var(--muted)'] }[st.state] || ['info', 'var(--muted)'];
            const lvl = { error: ['err', 'circle-x'], warning: ['warn', 'alert-triangle'], info: ['info', 'settings'] };
            body.insertAdjacentHTML('beforeend', `<h2 class="section">Status</h2><ion-list lines="full" class="card tight">
                <ion-item button class="row" data-status><span class="ri" style="color:${look[1]}">${icon(look[0])}</span>
                <span class="rb"><span class="rt">${esc(st.title)}</span><span class="rs">${st.state === 'ok' ? `${st.components} Dienste geprüft` : st.state === 'unknown' ? 'Die Statusseite antwortet gerade nicht' : 'Antippen für Details'}</span></span>
                <span class="chev">${icon('external-link')}</span></ion-item>
                ${st.problems.map((p) => `<ion-item lines="full" class="row ${lvl[p.level]?.[0] || 'info'}"><span class="ri">${icon(lvl[p.level]?.[1] || 'info')}</span><span class="rb"><span class="rt">${esc(p.title)}</span><span class="rs">${esc(p.detail)}</span></span></ion-item>`).join('')}
                </ion-list>`);
            if (st.url) $('[data-status]', body).addEventListener('click', () => openExternal(st.url));
        }
        if (d.news) {
            body.insertAdjacentHTML('beforeend', `<h2 class="section">Neuigkeiten</h2><ion-list lines="full" class="card tight"><ion-item button class="row" data-news><span class="ri">${icon('newspaper')}</span>
                <span class="rb"><span class="rt">${esc(d.news.title)}</span><span class="rs">${d.news.version ? 'Version ' + esc(d.news.version) + ' · ' : ''}${esc(d.news.date)}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item></ion-list>`);
            $('[data-news]', body).addEventListener('click', () => push(changelogScreen));
        }
    }

    function go(to) {
        if (!to) return;
        if (to.startsWith('web:')) return openPanel(to.slice(4));
        if (to === '/sicherheit') return push(securityScreen);
        const map = { '/finanzen': 'billing', '/support': 'support', '/dienste': 'services' };
        if (map[to]) return showTab(map[to]);
    }

    /* ---------- Dienste ---------- */
    function serverList(list, emptyText) {
        if (!list.length) return `<ion-card class="card"><div class="empty" style="padding:14px">${icon('server')}<div>${esc(emptyText)}</div></div></ion-card>`;
        return `<ion-list lines="full" class="card tight">${list.map((s) => `<ion-item button class="row" data-server="${s.id}">
            <span class="srv-icon">${icon('server')}</span>
            <span class="rb"><span class="rt">${esc(s.name)}</span><span class="rs">${esc([s.game, s.plan, s.owner_name ? 'von ' + s.owner_name : null].filter(Boolean).join(' · '))}</span>
            <span class="state ${s.suspended ? 'suspended' : s.ready ? 'unknown' : 'installing'}" data-state="${s.id}"><i></i>${s.suspended ? STATES.suspended : s.ready ? STATES.unknown : STATES.installing}</span></span>
            <span class="chev">${icon('chevron-right')}</span></ion-item>`).join('')}</ion-list>`;
    }

    function bindServers(root, list) {
        $$('[data-server]', root).forEach((b) => b.addEventListener('click', () => { haptic(); push(serverScreen, b.dataset.server); }));
        list.filter((s) => s.ready && !s.suspended).forEach(async (s) => {
            try {
                const st = await api(`/servers/${s.id}/status`);
                const tag = $(`[data-state="${s.id}"]`, root);
                if (tag) { tag.className = 'state ' + st.state; tag.innerHTML = '<i></i>' + esc(STATES[st.state] || st.state); }
            } catch (e) {
                const tag = $(`[data-state="${s.id}"]`, root);
                if (tag) { tag.className = 'state offline'; tag.innerHTML = '<i></i>' + (e.offline ? 'Keine Verbindung' : 'Nicht erreichbar'); }
            }
        });
    }

    async function servicesScreen(el) {
        el.innerHTML = hdr('', roundBtn('data-order', 'plus', 'Server bestellen')) + page(`${refresher}
            <h1 class="title">Dienste</h1><p class="subtitle">Deine Gameserver</p><div data-body></div>`);
        bindRefresher(el);
        $('[data-order]', el).addEventListener('click', () => push(shopScreen));
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/servers'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = '';
        if (d.pending.length) {
            body.insertAdjacentHTML('beforeend', `<ion-list lines="full" class="card tight">${d.pending.map((p) => `<ion-item lines="full" class="row ${p.status === 'failed' ? 'err' : 'warn'}"><span class="ri">${icon(p.status === 'failed' ? 'circle-x' : 'refresh-cw', p.status === 'failed' ? '' : 'spin')}</span>
                <span class="rb"><span class="rt">${esc(p.name)}</span><span class="rs">${p.status === 'failed' ? 'Einrichtung fehlgeschlagen, unser Team kümmert sich' : 'Wird gerade eingerichtet …'}</span></span></ion-item>`).join('')}</ion-list>`);
        }
        body.insertAdjacentHTML('beforeend', serverList(d.servers, 'Du hast noch keinen Server.'));
        if (!d.servers.length) body.insertAdjacentHTML('beforeend', `<ion-button class="btn" data-order2>${icon('rocket')}Server bestellen</ion-button>`);
        $('[data-order2]', body)?.addEventListener('click', () => push(shopScreen));
        if (d.shared.length) {
            body.insertAdjacentHTML('beforeend', `<h2 class="section">Mit dir geteilt</h2>` + serverList(d.shared, ''));
        }
        bindServers(body, d.servers.concat(d.shared));
    }

    async function serverScreen(el, id) {
        el.innerHTML = backBtn('Dienste') + page('<div data-body></div>');
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api(`/servers/${id}`); } catch (e) { return failed(body, e, refresh); }
        const s = d.server, can = d.can;
        body.innerHTML = `<h1 class="title" style="margin-top:6px">${esc(s.name)}</h1>
            <p class="subtitle"><span class="state unknown" data-st><i></i>…</span> · ${esc([s.game, s.location].filter(Boolean).join(' · '))}</p>
            ${can.power ? `<div class="power">
                <button class="start" data-sig="start">${icon('play')}Start</button>
                <button class="restart" data-sig="restart">${icon('rotate-ccw')}Neustart</button>
                <button class="stop" data-sig="stop">${icon('power')}Stopp</button></div>` : ''}
            <ion-card class="card" data-addr hidden><div class="card-label">Serveradresse</div><div class="address"><span class="mono sel" data-addr-v></span>
                <ion-button class="round" style="width:40px;height:40px;min-height:40px;font-size:18px" data-copy aria-label="Kopieren">${icon('copy')}</ion-button></div>
                <div class="muted small" style="margin-top:6px">Spieler geben diese Adresse im Spiel ein.</div></ion-card>
            <div class="meters">
                <div class="meter"><div class="ml">${icon('cpu')}CPU</div><div class="mv" data-m="cpu">–</div><div class="ms" data-ms="cpu">&nbsp;</div><div class="bar"><ion-progress-bar data-b="cpu" value="0" color="primary"></ion-progress-bar></div></div>
                <div class="meter"><div class="ml">${icon('memory-stick')}RAM</div><div class="mv" data-m="mem">–</div><div class="ms" data-ms="mem">&nbsp;</div><div class="bar"><ion-progress-bar data-b="mem" value="0" color="primary"></ion-progress-bar></div></div>
                <div class="meter"><div class="ml">${icon('hard-drive')}Speicher</div><div class="mv" data-m="disk">–</div><div class="ms" data-ms="disk">&nbsp;</div><div class="bar"><ion-progress-bar data-b="disk" value="0" color="primary"></ion-progress-bar></div></div>
                <div class="meter"><div class="ml">${icon('clock')}Laufzeit</div><div class="mv" data-m="up">–</div><div class="ms" data-ms="net">&nbsp;</div></div>
            </div>
            <ion-card class="card" data-players hidden></ion-card>
            <h2 class="section">Verlauf <span class="small" data-hrs style="display:flex;gap:10px"><a href="#" data-h="6">6 h</a><a href="#" data-h="24" style="font-weight:700">24 h</a><a href="#" data-h="48">48 h</a></span></h2>
            <ion-card class="card" data-history><div class="muted small">Lädt …</div></ion-card>
            <h2 class="section">Verwalten</h2>
            <ion-list lines="full" class="card tight">
                ${can.power ? `<ion-item button class="row" data-go="console"><span class="ri">${icon('terminal')}</span><span class="rb"><span class="rt">Live-Konsole</span><span class="rs">Ausgabe live sehen, Befehle senden</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>` : ''}
                <span data-tools-rows></span>
                ${can.backups ? `<ion-item button class="row" data-go="backups"><span class="ri">${icon('archive')}</span><span class="rb"><span class="rt">Backups</span><span class="rs">bis zu ${s.backups_limit}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>` : ''}
                ${can.databases ? `<ion-item button class="row" data-go="databases"><span class="ri">${icon('database')}</span><span class="rb"><span class="rt">Datenbanken</span><span class="rs">bis zu ${s.databases_limit}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>` : ''}
                ${s.panel_url && can.panel ? `<ion-item button class="row" data-ext="${esc(s.panel_url)}"><span class="ri">${icon('terminal')}</span><span class="rb"><span class="rt">Dateien & Live-Konsole</span><span class="rs">im Game-Panel</span></span><span class="chev">${icon('external-link')}</span></ion-item>` : ''}
                ${can.settings ? `<ion-item button class="row" data-go="startup"><span class="ri">${icon('settings')}</span><span class="rb"><span class="rt">Startparameter</span><span class="rs">Version, Einstellungen des Spiels</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>
                <ion-item button class="row" data-rename><span class="ri">${icon('file-text')}</span><span class="rb"><span class="rt">Umbenennen</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>` : ''}
                ${s.owner ? `<ion-item button class="row" data-go="members"><span class="ri">${icon('user')}</span><span class="rb"><span class="rt">Mitglieder</span><span class="rs">Freunde einladen und Rechte festlegen</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>` : ''}
                <ion-item button class="row" data-ticket><span class="ri">${icon('life-buoy')}</span><span class="rb"><span class="rt">Hilfe zu diesem Server</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>
            </ion-list>
            ${s.owner ? `<ion-list lines="full" class="card tight"><ion-item button class="row danger" data-reinstall><span class="ri">${icon('refresh-cw')}</span><span class="rb"><span class="rt">Neu installieren</span><span class="rs">Spieldateien werden ersetzt</span></span></ion-item></ion-list>`
                : `<ion-list lines="full" class="card tight"><ion-item button class="row danger" data-leave><span class="ri">${icon('log-out')}</span><span class="rb"><span class="rt">Server verlassen</span><span class="rs">Gehört ${esc(s.owner_name || '')}</span></span></ion-item></ion-list>`}`;

        $$('[data-sig]', body).forEach((b) => b.addEventListener('click', async () => {
            const sig = b.dataset.sig;
            if (sig === 'stop' && !(await confirmDlg('Server wirklich stoppen?', 'Stoppen'))) return;
            haptic();
            $$('[data-sig]', body).forEach((x) => (x.disabled = true));
            try { await api(`/servers/${id}/power`, { method: 'POST', body: { signal: sig } }); toast({ start: 'Wird gestartet …', restart: 'Wird neu gestartet …', stop: 'Wird gestoppt …' }[sig]); setTimeout(poll, 1200); }
            catch (e) { toast(e.message, true); }
            finally { setTimeout(() => $$('[data-sig]', body).forEach((x) => (x.disabled = false)), 2500); }
        }));
        $('[data-cmd]', body)?.addEventListener('submit', once(async (e) => {
            e.preventDefault();
            const f = e.target, v = String(fv(f, 'command')).trim();
            if (!v) return;
            try { await api(`/servers/${id}/command`, { method: 'POST', body: { command: v } }); fel(f, 'command').value = ''; toast('Befehl gesendet'); haptic(); }
            catch (ex) { toast(ex.message, true); }
        }));
        $('[data-copy]', body).addEventListener('click', () => copy($('[data-addr-v]', body).textContent));
        $('[data-go="backups"]', body)?.addEventListener('click', () => push(backupsScreen, id, s.name));
        $('[data-go="console"]', body)?.addEventListener('click', () => push(consoleScreen, id, s.name));
        api(`/servers/${id}/tools`).then((tl) => {
            const rows = [];
            if (tl.minecraft) rows.push(`<ion-item button class="row" data-go="players"><span class="ri">${icon('user')}</span><span class="rb"><span class="rt">Spieler</span><span class="rs">Whitelist, OP, Kick, Ban</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`);
            if (tl.can.settings) rows.push(`<ion-item button class="row" data-go="schedules"><span class="ri">${icon('clock')}</span><span class="rb"><span class="rt">Zeitpläne</span><span class="rs">Auto-Neustart, Auto-Backup</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`);
            if (tl.minecraft && tl.can.settings) rows.push(`<ion-item button class="row" data-go="props"><span class="ri">${icon('settings')}</span><span class="rb"><span class="rt">Minecraft-Einstellungen</span><span class="rs">Schwierigkeit, PvP, Spielmodus, MOTD …</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`);
            if (tl.can.owner) rows.push(`<ion-item button class="row" data-go="version"><span class="ri">${icon('layers')}</span><span class="rb"><span class="rt">Version & Spiel</span><span class="rs">Version wechseln${tl.games ? ', anderes Spiel' : ''}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`);
            if (tl.mods && tl.can.settings) rows.push(`<ion-item button class="row" data-go="mods"><span class="ri">${icon('layers')}</span><span class="rb"><span class="rt">${tl.mods === 'plugin' ? 'Plugins' : 'Mods & Modpacks'}</span><span class="rs">Suchen und mit einem Tipp installieren</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`);
            if (tl.can.owner) rows.push(`<ion-item button class="row" data-go="page"><span class="ri">${icon('globe')}</span><span class="rb"><span class="rt">Öffentliche Seite</span><span class="rs">Serverseite, Serverliste, Status-Widget</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`);
            if (tl.minecraft && tl.can.owner) rows.push(`<ion-item button class="row" data-go="world"><span class="ri">${icon('globe')}</span><span class="rb"><span class="rt">Neue Welt</span><span class="rs">Welt zurücksetzen, optional mit Seed</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`);
            const slot = $('[data-tools-rows]', body);
            if (!slot) return;
            slot.outerHTML = rows.join('');
            $('[data-go="players"]', body)?.addEventListener('click', () => push(playersScreen, id, s.name));
            $('[data-go="schedules"]', body)?.addEventListener('click', () => push(schedulesScreen, id, s.name, tl.minecraft));
            $('[data-go="props"]', body)?.addEventListener('click', () => push(propertiesScreen, id, s.name));
            $('[data-go="version"]', body)?.addEventListener('click', () => push(versionScreen, id, s.name));
            $('[data-go="page"]', body)?.addEventListener('click', () => push(pageScreen, id, s.name));
            $('[data-go="mods"]', body)?.addEventListener('click', () => push(modsScreen, id, s.name));
            $('[data-go="world"]', body)?.addEventListener('click', () => ask({ title: 'Neue Welt erstellen?', text: 'Die aktuelle Welt (Overworld, Nether, End) wird gelöscht. Vorher wird ein Backup gemacht, wenn dein Paket Backups hat.', danger: true,
                fields: [['seed', 'Seed (leer = zufällig)', 'text'], ['current_password', 'Dein Passwort', 'password']], button: 'Neue Welt',
                submit: (v) => api(`/servers/${id}/world-reset`, { method: 'POST', body: { seed: v.seed || null, current_password: v.current_password, backup: true } }) }));
        }).catch(() => $('[data-tools-rows]', body)?.remove());
        const loadHistory = (h) => api(`/servers/${id}/history?hours=${h}`).then((d) => { const box = $('[data-history]', body); if (box) box.innerHTML = historyHtml(d); }).catch(() => {});
        loadHistory(24);
        $$('[data-h]', body).forEach((a) => a.addEventListener('click', (e) => { e.preventDefault(); $$('[data-h]', body).forEach((x) => (x.style.fontWeight = x === a ? '700' : '400')); loadHistory(a.dataset.h); }));
        $('[data-go="databases"]', body)?.addEventListener('click', () => push(databasesScreen, id, s.name));
        $$('[data-ext]', body).forEach((b) => b.addEventListener('click', () => openExternal(b.dataset.ext)));
        $('[data-ticket]', body).addEventListener('click', () => push(newTicketScreen, id));
        $('[data-go="startup"]', body)?.addEventListener('click', () => push(startupScreen, id, s.name));
        $('[data-go="members"]', body)?.addEventListener('click', () => push(membersScreen, id, s.name));
        $('[data-rename]', body)?.addEventListener('click', () => ask({ title: 'Server umbenennen', fields: [['name', 'Name', 'text', s.name]], button: 'Speichern',
            submit: (v) => api(`/servers/${id}/name`, { method: 'PUT', body: { name: v.name } }) }).then((r) => r && refresh()));
        $('[data-reinstall]', body)?.addEventListener('click', () => ask({ title: `„${s.name}“ neu installieren?`, text: 'Die Spieldateien werden ersetzt, eigene Dateien und Welten können verloren gehen. Mach vorher ein Backup.', danger: true,
            fields: [['current_password', 'Dein Passwort', 'password']], button: 'Neu installieren', submit: (v) => api(`/servers/${id}/reinstall`, { method: 'POST', body: v }) }));
        $('[data-leave]', body)?.addEventListener('click', () => ask({ title: 'Server verlassen?', text: 'Du hast danach keinen Zugriff mehr, bis du wieder eingeladen wirst.', danger: true, button: 'Verlassen',
            submit: () => api(`/servers/${id}/leave`, { method: 'POST', body: {} }) }).then((r) => { if (r) { stack.splice(0).forEach((x) => x.el.remove()); showTab('services'); } }));

        const set = (k, v, sub, pct) => {
            const m = $(`[data-m="${k}"]`, body); if (m) m.textContent = v;
            const ms = $(`[data-ms="${k}"]`, body); if (ms && sub !== undefined) ms.textContent = sub;
            const bar = $(`[data-b="${k}"]`, body);
            if (bar && pct !== undefined) {
                try { bar.value = Math.min(100, pct) / 100; bar.color = pct > 85 ? 'warning' : 'primary'; } catch {}
                bar.parentElement?.classList.toggle('hot', pct > 85);
            }
        };
        async function poll() {
            if (!body.isConnected) return;
            try {
                const st = await api(`/servers/${id}/status`);
                const tag = $('[data-st]', body);
                tag.className = 'state ' + st.state;
                tag.innerHTML = '<i></i>' + esc(STATES[st.state] || st.state);
                if (st.address) { $('[data-addr]', body).hidden = false; $('[data-addr-v]', body).textContent = st.address; }
                const pl = $('[data-players]', body);
                if (pl) {
                    pl.hidden = !st.players;
                    if (st.players) pl.innerHTML = `<div class="card-label">Spieler online</div><div class="mid">${st.players.online} / ${st.players.max}</div>${st.players.names?.length ? `<div class="muted small" style="margin-top:4px">${st.players.names.map(esc).join(', ')}</div>` : ''}${st.players.motd ? `<div class="muted small" style="margin-top:4px">${esc(st.players.motd)}</div>` : ''}`;
                }
                if (st.cpu) {
                    set('cpu', String(st.cpu.used).replace('.', ',') + ' %', st.cpu.limit ? `von ${st.cpu.limit / 100} vCores` : 'ohne Limit', st.cpu.limit ? st.cpu.used / st.cpu.limit * 100 : 0);
                    set('mem', bytes(st.memory.used), st.memory.limit ? 'von ' + bytes(st.memory.limit) : '', st.memory.limit ? st.memory.used / st.memory.limit * 100 : 0);
                    set('disk', bytes(st.disk.used), st.disk.limit ? 'von ' + bytes(st.disk.limit) : '', st.disk.limit ? st.disk.used / st.disk.limit * 100 : 0);
                    set('up', st.state === 'running' ? uptime(st.uptime) : '–');
                    set('net', undefined, `↓ ${bytes(st.net.rx)}  ↑ ${bytes(st.net.tx)}`);
                }
                $('.start', body) && ($('.start', body).disabled = st.state === 'running' || st.state === 'starting');
            } catch (e) {
                const tag = $('[data-st]', body);
                if (tag && e.status === 423) { tag.className = 'state suspended'; tag.innerHTML = '<i></i>' + STATES.suspended; }
                else if (tag && tag.textContent === '…') { tag.className = 'state offline'; tag.innerHTML = '<i></i>Nicht erreichbar'; }
            }
        }
        if (s.suspended) { const tag = $('[data-st]', body); tag.className = 'state suspended'; tag.innerHTML = '<i></i>' + STATES.suspended; }
        else if (!s.ready) { const tag = $('[data-st]', body); tag.className = 'state installing'; tag.innerHTML = '<i></i>' + STATES.installing; }
        else { poll(); every(5000, poll); }
    }

    /** Small form in a bottom sheet. Resolves with the API answer, or null when closed. */
    function ask({ title, text = '', fields = [], button = 'OK', danger = false, submit }) {
        return new Promise((resolve) => {
            let done = false;
            const close = sheet(`<h3>${esc(title)}</h3>${text ? `<p>${esc(text)}</p>` : ''}<form novalidate>
                ${fields.map(([name, label, type = 'text', value = '', opts]) => type === 'select'
                    ? `<div class="field"><span>${esc(label)}</span><ion-select class="input-sel" name="${name}" interface="alert">${Object.entries(opts || {}).map(([k, v]) => `<ion-select-option value="${esc(k)}">${esc(v)}</ion-select-option>`).join('')}</ion-select></div>`
                    : type === 'checks'
                    ? `<div class="field"><span>${esc(label)}</span><ion-list lines="none" class="check-list">${Object.entries(opts || {}).map(([k, v]) => `<ion-item lines="none" class="row check"><span class="rb"><span class="rt">${esc(v)}</span></span><ion-checkbox name="${name}" value="${esc(k)}" slot="end" ${((value || []).includes(k)) ? 'checked' : ''}></ion-checkbox></ion-item>`).join('')}</ion-list></div>`
                    : `<div class="field"><span>${esc(label)}</span><ion-input class="input ${type === 'code' ? 'mono' : ''}" name="${name}" type="${type === 'code' ? 'text' : type}" value="${esc(value)}" maxlength="${type === 'code' ? 20 : type === 'password' ? 200 : type === 'email' ? 190 : 250}" fill="solid" ${type === 'password' ? 'autocomplete="current-password"' : 'autocomplete="off"'} ${type === 'code' ? 'inputmode="numeric"' : ''} ${type === 'email' ? 'inputmode="email"' : ''}></ion-input></div>`).join('')}
                <div class="error-text" data-err></div>
                <div class="btn-row"><ion-button type="button" class="btn ghost" data-x>Abbrechen</ion-button><ion-button type="submit" class="btn ${danger ? 'danger' : ''}">${esc(button)}</ion-button></div></form>`, (sh, closeFn) => {
                const f = $('form', sh);
                $('[data-x]', sh).addEventListener('click', closeFn);
                // initial values for selects: exact match, otherwise first option (native default)
                fields.forEach(([name, , type, value]) => {
                    if (type !== 'select') return;
                    const sel = fel(f, name);
                    if (!sel) return;
                    const keys = Object.keys(optsOf(fields, name));
                    const match = keys.find((k) => String(k) === String(value));
                    try { sel.value = match !== undefined ? String(match) : (keys.length ? String(keys[0]) : ''); } catch {}
                });
                bindEnter(f);
                fel(f, fields.find((x) => x[2] === 'text' || x[2] === 'password' || x[2] === 'code' || x[2] === 'email' || x[2] === 'number')?.[0])?.setFocus?.();
                f.addEventListener('submit', async (e) => {
                    e.preventDefault();
                    const v = {};
                    fields.forEach(([name, , type]) => {
                        v[name] = type === 'checks'
                            ? $$(`ion-checkbox[name="${name}"]`, f).filter((i) => i.checked).map((i) => i.value)
                            : fv(f, name);
                    });
                    const btn = f.querySelector('[type=submit]');
                    btn.disabled = true;
                    try {
                        const r = await submit(v);
                        done = true;
                        closeFn();
                        if (r?.message) toast(r.message);
                        haptic();
                        resolve(r || {});
                    } catch (ex) { $('[data-err]', f).textContent = ex.message; btn.disabled = false; }
                });
            }, () => { if (!done) resolve(null); });
            void close;
            function optsOf(list, n) { const f2 = list.find((x) => x[0] === n); return (f2 && f2[4]) || {}; }
        });
    }

    const fmtDate = (d) => d ? new Date(d).toLocaleString('de-AT', { dateStyle: 'medium', timeStyle: 'short' }) : '';

    async function backupsScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Backups</h1><p class="subtitle">${esc(name)}</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/backups`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<ion-card class="card"><div class="card-label">Belegt</div><div class="mid">${d.items.length} von ${d.limit}</div>
            <ion-button class="btn" data-new ${d.items.length >= d.limit ? 'disabled' : ''}>${icon('plus')}Backup erstellen</ion-button>
            ${d.items.length >= d.limit ? '<p class="muted small" style="margin:10px 4px 0">Alle Plätze belegt. Lösch ein altes Backup, gesperrte zuerst entsperren.</p>' : ''}</ion-card>
            ${d.items.length ? `<ion-list lines="full" class="card tight">${d.items.map((b, i) => `<ion-item button class="row" data-b="${i}"><span class="ri">${icon(b.locked ? 'lock' : 'archive')}</span>
                <span class="rb"><span class="rt">${esc(b.name)}</span><span class="rs">${b.done ? (b.ok ? bytes(b.size) : 'Fehlgeschlagen') : 'Läuft …'} · ${esc(fmtDate(b.created))}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`).join('')}</ion-list>`
                : `<div class="empty">${icon('archive')}<div>Noch keine Backups.</div></div>`}`;
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'Backup erstellen', fields: [['name', 'Name (optional)', 'text', '']], button: 'Erstellen',
            submit: (v) => api(`/servers/${id}/backups`, { method: 'POST', body: { name: v.name || null } }) }).then((r) => r && setTimeout(refresh, 1200)));
        $$('[data-b]', body).forEach((btn) => btn.addEventListener('click', () => {
            const b = d.items[btn.dataset.b];
            sheet(`<h3>${esc(b.name)}</h3><p>${b.done ? (b.ok ? bytes(b.size) : 'Fehlgeschlagen') : 'Läuft noch …'} · ${esc(fmtDate(b.created))}${b.locked ? ' · gesperrt' : ''}</p>
                <ion-list lines="full" class="card tight">
                ${b.done && b.ok ? `<ion-item button class="row" data-a="download"><span class="ri">${icon('download')}</span><span class="rb"><span class="rt">Herunterladen</span></span></ion-item>
                <ion-item button class="row warn" data-a="restore"><span class="ri">${icon('rotate-ccw')}</span><span class="rb"><span class="rt">Wiederherstellen</span><span class="rs">Der Server wird dafür gestoppt</span></span></ion-item>` : ''}
                <ion-item button class="row" data-a="lock"><span class="ri">${icon(b.locked ? 'unlock' : 'lock')}</span><span class="rb"><span class="rt">${b.locked ? 'Entsperren' : 'Sperren'}</span><span class="rs">Gesperrte Backups können nicht gelöscht werden</span></span></ion-item>
                ${b.locked ? '' : `<ion-item button class="row danger" data-a="delete"><span class="ri">${icon('circle-x')}</span><span class="rb"><span class="rt">Löschen</span></span></ion-item>`}
                </ion-list>`, (sh, close) => {
                $$('[data-a]', sh).forEach((a) => a.addEventListener('click', async () => {
                    const act = a.dataset.a;
                    close();
                    try {
                        if (act === 'download') { const r = await api(`/servers/${id}/backups/${b.uuid}/download`); openExternal(r.url); return; }
                        if (act === 'lock') { await api(`/servers/${id}/backups/${b.uuid}/lock`, { method: 'POST', body: {} }); return refresh(); }
                        if (act === 'restore') {
                            const r = await ask({ title: 'Backup wiederherstellen?', text: 'Der Server wird gestoppt und auf den Stand des Backups zurückgesetzt.', danger: true,
                                fields: [['truncate', 'Vorher alle Dateien löschen?', 'select', '0', { 0: 'Nein, nur überschreiben', 1: 'Ja, Server vorher leeren' }]], button: 'Wiederherstellen',
                                submit: (v) => api(`/servers/${id}/backups/${b.uuid}/restore`, { method: 'POST', body: { truncate: v.truncate === '1' } }) });
                            return r && refresh();
                        }
                        if (act === 'delete') {
                            const r = await ask({ title: 'Backup löschen?', text: `„${b.name}“ ist danach weg.`, danger: true, button: 'Löschen',
                                submit: () => api(`/servers/${id}/backups/${b.uuid}`, { method: 'DELETE' }) });
                            return r && refresh();
                        }
                    } catch (ex) { toast(ex.message, true); }
                }));
            });
        }));
    }

    async function databasesScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Datenbanken</h1><p class="subtitle">${esc(name)}</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/databases`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<ion-card class="card"><div class="card-label">Belegt</div><div class="mid">${d.items.length} von ${d.limit}</div>
            <ion-button class="btn" data-new ${d.items.length >= d.limit ? 'disabled' : ''}>${icon('plus')}Datenbank anlegen</ion-button></ion-card>`
            + (d.items.length ? d.items.map((db, n) => `<ion-card class="card">
            <ion-item lines="none" class="row"><span class="ri">${icon('database')}</span><span class="rb"><span class="rt">${esc(db.name)}</span><span class="rs">Zugriff von ${esc(db.remote === '%' ? 'überall' : db.remote)}</span></span></ion-item>
            ${[['Host', db.host], ['Datenbank', db.name], ['Benutzer', db.user], ['Passwort', db.password]].map(([k, v], i) => `<ion-item button lines="full" class="row" data-copy="${esc(v)}"><span class="ri">${icon(['globe', 'database', 'user', 'key-round'][i])}</span>
                <span class="rb"><span class="rs" style="margin:0 0 2px">${k}</span><span class="rt mono" style="font-size:15px">${k === 'Passwort' ? '••••••••••' : esc(v)}</span></span><span class="chev">${icon('copy')}</span></ion-item>`).join('')}
            <ion-item button lines="none" class="row" data-rotate="${n}"><span class="ri">${icon('refresh-cw')}</span><span class="rb"><span class="rt">Neues Passwort</span></span></ion-item>
            <ion-item button lines="none" class="row danger" data-del="${n}"><span class="ri">${icon('circle-x')}</span><span class="rb"><span class="rt">Löschen</span></span></ion-item>
            </ion-card>`).join('') + `<p class="muted small center">Antippen zum Kopieren.</p>` : `<div class="empty">${icon('database')}<div>Noch keine Datenbanken.</div></div>`);
        $$('[data-copy]', body).forEach((b) => b.addEventListener('click', () => copy(b.dataset.copy)));
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'Datenbank anlegen', fields: [['name', 'Name (Buchstaben, Zahlen, _)', 'text', ''], ['remote', 'Zugriff erlauben von', 'text', '%']], button: 'Anlegen',
            submit: (v) => api(`/servers/${id}/databases`, { method: 'POST', body: v }) }).then((r) => r && refresh()));
        $$('[data-rotate]', body).forEach((b) => b.addEventListener('click', () => { const db = d.items[b.dataset.rotate];
            ask({ title: 'Neues Passwort setzen?', text: 'Das alte Passwort funktioniert danach nicht mehr. Trag das neue in deiner Server-Konfiguration ein.', button: 'Neues Passwort',
                submit: () => api(`/servers/${id}/databases/${db.id}/rotate`, { method: 'POST', body: {} }) }).then((r) => r && refresh()); }));
        $$('[data-del]', body).forEach((b) => b.addEventListener('click', () => { const db = d.items[b.dataset.del];
            ask({ title: `„${db.name}“ löschen?`, text: 'Alle Daten in dieser Datenbank sind danach weg.', danger: true, button: 'Löschen',
                submit: () => api(`/servers/${id}/databases/${db.id}`, { method: 'DELETE' }) }).then((r) => r && refresh()); }));
    }

    async function startupScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Startparameter</h1><p class="subtitle">Änderungen gelten nach einem Neustart.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api(`/servers/${id}/startup`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<ion-card class="card"><div class="card-label">Startbefehl</div><div class="mono sel" style="font-size:13px;color:var(--muted)">${esc(d.command)}</div></ion-card>
            <ion-list lines="full" class="card tight">${d.variables.map((v, i) => `<ion-item button class="row" data-v="${i}" ${v.editable ? '' : 'disabled'}>
                <span class="rb"><span class="rt">${esc(v.name)}</span><span class="rs mono">${esc(v.value || '–')}</span>${v.description ? `<span class="rs" style="white-space:normal">${esc(v.description)}</span>` : ''}</span>
                <span class="chev">${icon(v.editable ? 'chevron-right' : 'lock')}</span></ion-item>`).join('')}</ion-list>`;
        $$('[data-v]', body).forEach((b) => b.addEventListener('click', () => {
            const v = d.variables[b.dataset.v];
            const yesNo = /boolean|in:0,1|in:true,false/.test(v.rules);
            ask({ title: v.name, text: v.description, button: 'Speichern',
                fields: [['value', 'Wert', yesNo ? 'select' : 'text', v.value, yesNo ? (/true/.test(v.rules) ? { true: 'Ja (true)', false: 'Nein (false)' } : { 1: 'Ja (1)', 0: 'Nein (0)' }) : null]],
                submit: (x) => api(`/servers/${id}/startup`, { method: 'PUT', body: { key: v.env, value: x.value } }) }).then((r) => r && refresh());
        }));
    }

    const PERMS = { power: 'Starten und stoppen', backups: 'Backups', databases: 'Datenbanken', settings: 'Einstellungen', panel: 'Zugang zum Game-Panel (Dateien, Konsole)' };

    async function membersScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Mitglieder</h1><p class="subtitle">Bis zu 10 Personen können mitverwalten.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/members`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<ion-button class="btn" data-new style="margin:0 0 14px">${icon('plus')}Jemanden einladen</ion-button>`
            + (d.items.length ? `<ion-list lines="full" class="card tight">${d.items.map((m, i) => `<ion-item button class="row" data-m="${i}"><span class="ri">${icon('user')}</span>
                <span class="rb"><span class="rt">${esc(m.name || m.email)}</span><span class="rs">${m.accepted ? esc(m.email) : 'Einladung offen · ' + esc(m.email)}</span>
                <span class="rs">${esc((m.permissions || []).map((p) => PERMS[p]?.split(' (')[0] || p).join(', ') || 'Nur ansehen')}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`).join('')}</ion-list>`
            : `<div class="empty">${icon('user')}<div>Noch niemand eingeladen.</div></div>`);
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'Einladen', text: 'Die Person bekommt eine E-Mail und braucht ein Your-Hoster-Konto mit dieser Adresse.',
            fields: [['email', 'E-Mail-Adresse', 'email', ''], ['permissions', 'Darf', 'checks', ['power'], PERMS]], button: 'Einladung senden',
            submit: (v) => api(`/servers/${id}/members`, { method: 'POST', body: v }) }).then((r) => r && refresh()));
        $$('[data-m]', body).forEach((b) => b.addEventListener('click', () => {
            const m = d.items[b.dataset.m];
            sheet(`<h3>${esc(m.name || m.email)}</h3><p>${esc(m.email)}</p><ion-button class="btn" data-edit>Rechte ändern</ion-button><ion-button class="btn danger" data-rm>Zugriff entfernen</ion-button>`, (sh, close) => {
                $('[data-edit]', sh).addEventListener('click', () => { close(); ask({ title: 'Rechte', fields: [['permissions', 'Darf', 'checks', m.permissions || [], PERMS]], button: 'Speichern',
                    submit: (v) => api(`/servers/${id}/members/${m.id}`, { method: 'PUT', body: v }) }).then((r) => r && refresh()); });
                $('[data-rm]', sh).addEventListener('click', async () => { close();
                    try { const r = await api(`/servers/${id}/members/${m.id}`, { method: 'DELETE' }); toast(r.message || 'Entfernt'); refresh(); } catch (ex) { toast(ex.message, true); } });
            });
        }));
    }

    /* ---------- server extras ---------- */
    function historyHtml(d) {
        if (!d.points || d.points.length < 2) return '<div class="muted small">Der Verlauf füllt sich in den nächsten Minuten.</div>';
        const line = (key, color, max, label, fmt) => {
            const pts = d.points.filter((p) => p[key] !== null && p[key] !== undefined);
            if (pts.length < 2) return '';
            const W = 300, H = 70, t0 = d.points[0].t, t1 = d.points[d.points.length - 1].t || t0 + 1;
            const top = Math.max(max || 0, ...pts.map((p) => p[key]), 1);
            const xy = pts.map((p) => [(p.t - t0) / (t1 - t0) * W, H - 3 - p[key] / top * (H - 6)]);
            const path = xy.map(([x, y], i) => (i ? 'L' : 'M') + x.toFixed(1) + ' ' + y.toFixed(1)).join(' ');
            const last = pts[pts.length - 1][key], peak = Math.max(...pts.map((p) => p[key]));
            return `<div style="margin-bottom:12px"><div style="display:flex;justify-content:space-between" class="small"><b>${label}</b><span class="muted">${fmt(last)} · Spitze ${fmt(peak)}</span></div>
                <svg viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" style="width:100%;height:64px;display:block;background:var(--card-2);border-radius:10px;margin-top:4px">
                <path d="${path} L${W} ${H} L0 ${H} Z" fill="${color}" opacity=".15"/><path d="${path}" fill="none" stroke="${color}" stroke-width="2" vector-effect="non-scaling-stroke"/></svg></div>`;
        };
        const mb = (v) => v >= 1024 ? (v / 1024).toLocaleString('de-AT', { maximumFractionDigits: 1 }) + ' GB' : Math.round(v) + ' MB';
        return line('cpu', '#3d6bff', d.cpu_limit, 'CPU', (v) => v.toLocaleString('de-AT') + ' %') + line('mem', '#2fd98e', d.memory_limit, 'RAM', mb) + line('players', '#f5b83d', 0, 'Spieler', String);
    }

    async function consoleScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Konsole</h1><p class="subtitle" data-cs>Verbinde …</p>
            <pre class="card mono" data-out style="height:55vh;overflow:auto;white-space:pre-wrap;overflow-wrap:anywhere;font-size:12px;line-height:1.5;margin:0 0 12px;background:#070b16"></pre>
            <form class="composer" data-cmd><ion-input class="input mono" name="command" placeholder="Befehl, z. B. say Hallo" autocapitalize="none" autocomplete="off" maxlength="500" fill="solid" enterkeyhint="send"></ion-input><ion-button class="round" type="submit" aria-label="Senden">${icon('send')}</ion-button></form>`);
        const out = $('[data-out]', el), status = $('[data-cs]', el);
        bindEnter($('[data-cmd]', el));
        const add = (txt, muted) => {
            const bottom = out.scrollHeight - out.scrollTop - out.clientHeight < 40;
            out.insertAdjacentHTML('beforeend', `<span${muted ? ' style="color:var(--muted)"' : ''}>${esc(String(txt).replace(/\x1b\[[0-9;]*m/g, '').replace(/\r/g, ''))}</span>\n`);
            while (out.childNodes.length > 1000) out.removeChild(out.firstChild);
            if (bottom) out.scrollTop = out.scrollHeight;
        };
        let ws = null, tries = 0;
        async function connect() {
            if (!el.isConnected) return;
            let c;
            try { c = await api(`/servers/${id}/console`); } catch (e) { status.textContent = e.message; return; }
            ws = new WebSocket(c.socket);
            ws.onopen = () => ws.send(JSON.stringify({ event: 'auth', args: [c.token] }));
            ws.onmessage = async (m) => {
                let d; try { d = JSON.parse(m.data); } catch { return; }
                if (d.event === 'auth success') { tries = 0; status.textContent = 'Live verbunden'; out.innerHTML = ''; ws.send(JSON.stringify({ event: 'send logs', args: [null] })); }
                else if (d.event === 'console output' || d.event === 'install output') add(d.args?.[0] ?? '');
                else if (d.event === 'status') add('[' + (STATES[d.args?.[0]] || d.args?.[0]) + ']', true);
                else if (d.event === 'daemon message') add('[' + (d.args?.[0] ?? '') + ']', true);
                else if (d.event === 'token expiring' || d.event === 'token expired') { try { const n = await api(`/servers/${id}/console`); ws.send(JSON.stringify({ event: 'auth', args: [n.token] })); } catch {} }
            };
            ws.onclose = () => {
                if (!el.isConnected) return;
                if (++tries > 3) { status.textContent = 'Verbindung verloren. Zurück und nochmal öffnen.'; return; }
                status.textContent = 'Verbinde neu …';
                setTimeout(connect, 2000 * tries);
            };
        }
        connect();
        const stop = setInterval(() => { if (!el.isConnected) { clearInterval(stop); try { ws?.close(); } catch {} } }, 1000);
        $('[data-cmd]', el).addEventListener('submit', once(async (e) => {
            e.preventDefault();
            const f = e.target;
            const v = String(fv(f, 'command')).trim();
            if (!v) return;
            if (ws && ws.readyState === 1) ws.send(JSON.stringify({ event: 'send command', args: [v] }));
            else { try { await api(`/servers/${id}/command`, { method: 'POST', body: { command: v } }); } catch (ex) { return toast(ex.message, true); } }
            add('> ' + v, true);
            fel(f, 'command').value = '';
            haptic();
        }));
    }

    async function playersScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Spieler</h1><p class="subtitle">Funktioniert, solange der Server läuft.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d, st = {};
        try { [d, st] = await Promise.all([api(`/servers/${id}/players`), api(`/servers/${id}/status`).catch(() => ({}))]); } catch (e) { return failed(body, e, refresh); }
        const act = (action, n, extra = {}) => api(`/servers/${id}/players`, { method: 'POST', body: { action, name: n, ...extra } }).then((r) => { toast(r.message); haptic(); setTimeout(refresh, 1500); }).catch((e) => toast(e.message, true));
        const group = (title, names, action, label) => `<h2 class="section">${title} <span class="muted small">${names.length}</span></h2><ion-list lines="full" class="card tight">${names.length
            ? names.map((n) => `<ion-item class="row"><span class="ri">${icon('user')}</span><span class="rb"><span class="rt">${esc(n)}</span></span>${d.can && action ? `<button class="pill" data-a="${action}" data-n="${esc(n)}">${label}</button>` : ''}</ion-item>`).join('')
            : '<ion-item class="row"><span class="rb"><span class="rs">Niemand</span></span></ion-item>'}</ion-list>`;
        const online = st.players?.names || [];
        body.innerHTML = (st.players ? `<ion-card class="card"><div class="card-label">Online</div><div class="mid">${st.players.online} / ${st.players.max}</div></ion-card>` : '')
            + (d.can ? `<ion-button class="btn" data-new style="margin:0 0 6px">${icon('plus')}Spieler verwalten</ion-button>
                <ion-item lines="none" class="row check" style="margin-bottom:10px"><span class="rb"><span class="rt">Whitelist an</span><span class="rs">Nur eingetragene Spieler können joinen</span></span><ion-checkbox data-wl slot="end" ${d.whitelist_on ? 'checked' : ''}></ion-checkbox></ion-item>` : '')
            + (online.length ? group('Gerade online', online, 'kick', 'Kicken') : '')
            + group('Whitelist', d.whitelist, 'whitelist_remove', 'Entfernen') + group('Operatoren', d.ops, 'deop', 'Entfernen') + group('Gebannt', d.banned, 'pardon', 'Entbannen');
        $$('[data-a]', body).forEach((b) => b.addEventListener('click', () => act(b.dataset.a, b.dataset.n)));
        $('[data-wl]', body)?.addEventListener('ionChange', (e) => act(e.target.checked ? 'whitelist_on' : 'whitelist_off', null));
        $('[data-new]', body)?.addEventListener('click', () => ask({ title: 'Spieler verwalten',
            fields: [['name', 'Minecraft-Name', 'text'], ['action', 'Aktion', 'select', 'whitelist_add', { whitelist_add: 'Auf die Whitelist', op: 'Zum Operator machen', kick: 'Kicken', ban: 'Bannen', pardon: 'Entbannen' }]], button: 'Ausführen',
            submit: (v) => api(`/servers/${id}/players`, { method: 'POST', body: { action: v.action, name: String(v.name).trim() } }) }).then((r) => r && setTimeout(refresh, 1500)));
    }

    async function schedulesScreen(el, id, name, minecraft) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Zeitpläne</h1><p class="subtitle">Was der Server automatisch macht.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/schedules`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<ion-button class="btn" data-new style="margin:0 0 14px">${icon('plus')}Zeitplan hinzufügen</ion-button>` + (d.items.length ? `<ion-list lines="full" class="card tight">${d.items.map((x, i) => `<ion-item button class="row" data-s="${i}">
            <span class="ri" style="${x.active ? '' : 'color:var(--muted)'}">${icon('clock')}</span><span class="rb"><span class="rt">${esc(x.name)}</span><span class="rs">${esc(x.when)}${x.next ? ' · nächste: ' + esc(x.next) : ''}${x.active ? '' : ' · pausiert'}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`).join('')}</ion-list>`
            : `<div class="empty">${icon('clock')}<div>Noch keine Zeitpläne. Ein nächtlicher Neustart hält die meisten Server schnell.</div></div>`);
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'Neuer Zeitplan',
            fields: [['type', 'Was', 'select', 'restart', { restart: 'Neustart', backup: 'Backup', start: 'Starten', stop: 'Stoppen', command: 'Befehl ausführen' }], ['command', 'Befehl (nur bei „Befehl ausführen“)', 'text'],
                ['time', 'Uhrzeit (HH:MM)', 'text', '04:00'], ['day', 'Wann', 'select', '*', { '*': 'Jeden Tag', 1: 'Montags', 2: 'Dienstags', 3: 'Mittwochs', 4: 'Donnerstags', 5: 'Freitags', 6: 'Samstags', 0: 'Sonntags' }]]
                .concat(minecraft ? [['warn', 'Spieler 1 Minute vorher im Chat warnen', 'select', '1', { 1: 'Ja', 0: 'Nein' }]] : []), button: 'Speichern',
            submit: (v) => api(`/servers/${id}/schedules`, { method: 'POST', body: { type: v.type, command: v.command || null, time: v.time, day: v.day, warn: v.warn === '1' } }) }).then((r) => r && refresh()));
        $$('[data-s]', body).forEach((b) => b.addEventListener('click', () => {
            const x = d.items[b.dataset.s];
            sheet(`<h3>${esc(x.name)}</h3><p>${esc(x.when)}<br>${x.tasks.map(esc).join(' → ')}</p><ion-button class="btn ghost" data-t>${x.active ? 'Pausieren' : 'Wieder aktivieren'}</ion-button><ion-button class="btn danger" data-d>Löschen</ion-button>`, (sh, close) => {
                $('[data-t]', sh).addEventListener('click', async () => { close(); try { toast((await api(`/servers/${id}/schedules/${x.id}/toggle`, { method: 'POST', body: {} })).message); refresh(); } catch (e) { toast(e.message, true); } });
                $('[data-d]', sh).addEventListener('click', async () => { close(); try { toast((await api(`/servers/${id}/schedules/${x.id}`, { method: 'DELETE' })).message); refresh(); } catch (e) { toast(e.message, true); } });
            });
        }));
    }

    async function propertiesScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Minecraft-Einstellungen</h1><p class="subtitle">Gelten nach einem Neustart.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api(`/servers/${id}/properties`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<form data-f class="card">${d.fields.map((f) => f.type === 'bool'
            ? `<ion-item lines="none" class="row check"><span class="rb"><span class="rt">${esc(f.label)}</span>${f.help ? `<span class="rs" style="white-space:normal">${esc(f.help)}</span>` : ''}</span><ion-checkbox data-key="${esc(f.key)}" slot="end" ${f.value === 'true' ? 'checked' : ''}></ion-checkbox></ion-item>`
            : f.type === 'select'
            ? `<div class="field"><span>${esc(f.label)}</span><ion-select class="input-sel" data-key="${esc(f.key)}" value="${esc(f.value)}">${Object.entries(f.options).map(([k, v]) => `<ion-select-option value="${esc(k)}">${esc(v)}</ion-select-option>`).join('')}</ion-select></div>`
            : `<div class="field"><span>${esc(f.label)}${f.help ? ' · ' + esc(f.help) : ''}</span><ion-input maxlength="200" class="input" data-key="${esc(f.key)}" ${f.type === 'number' ? 'inputmode="numeric"' : ''} value="${esc(f.value)}" fill="solid"></ion-input></div>`).join('')}
            <ion-button class="btn" type="submit" expand="block">Speichern</ion-button></form>`;
        bindEnter($('[data-f]', body));
        $('[data-f]', body).addEventListener('submit', once(async (e) => {
            e.preventDefault();
            const values = {};
            $$('[data-key]', e.target).forEach((i) => (values[i.dataset.key] = i.tagName === 'ION-CHECKBOX' ? (i.checked ? 'true' : 'false') : i.value));
            try { toast((await api(`/servers/${id}/properties`, { method: 'PUT', body: { values } })).message); haptic(); } catch (ex) { toast(ex.message, true); }
        }));
    }

    async function pageScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Öffentliche Seite</h1><p class="subtitle">Live-Status, Adresse und Vote-Button für deine Spieler.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api(`/servers/${id}/page`); } catch (e) { return failed(body, e, refresh); }
        const p = d.page;
        const chk = (k, label, sub) => `<ion-item lines="none" class="row check"><span class="rb"><span class="rt">${label}</span>${sub ? `<span class="rs">${sub}</span>` : ''}</span><ion-checkbox name="${k}" slot="end" ${p[k] ? 'checked' : ''}></ion-checkbox></ion-item>`;
        const sub = d.subdomain;
        const addrCard = sub ? `<ion-card class="card"><div class="card-label">Einfache Adresse</div><form data-addr class="composer"><ion-input class="input" name="subdomain" value="${esc(sub.value || '')}" placeholder="meinserver" autocapitalize="off" autocomplete="off" maxlength="30" fill="solid"></ion-input><span class="muted" style="align-self:center;white-space:nowrap">.${esc(sub.domain)}</span><ion-button class="round" type="submit" aria-label="Speichern">${icon('check')}</ion-button></form>
            <div class="muted small" style="margin-top:8px">${sub.minecraft ? 'Spieler joinen ohne Port. Leer = Adresse entfernen.' : 'Bei diesem Spiel hängen Spieler noch den Port an.'}</div></ion-card>` : '';
        body.innerHTML = addrCard + (d.public ? `<ion-card class="card"><div class="card-label">Deine Seite</div><div class="mid" style="font-size:17px;word-break:break-all">${esc(d.url.replace(/^https?:\/\//, ''))}</div>
                <div style="display:flex;gap:18px;margin:10px 0 12px"><div><div class="mid">${d.views}</div><div class="muted small">Besuche</div></div><div><div class="mid">${d.votes}</div><div class="muted small">Stimmen (30 Tage)</div></div></div>
                <ion-button class="btn" data-open>${icon('external-link')}Seite öffnen</ion-button><ion-button class="btn ghost" data-share>${icon('copy')}Link kopieren</ion-button><ion-button class="btn ghost" data-widget>Status-Widget-Link kopieren</ion-button></ion-card>` : '')
            + `<form data-f class="card">
                ${chk('enabled', 'Seite ist online')}
                ${d.list_enabled ? chk('listed', 'In der Serverliste zeigen', 'Spieler finden dich dort und können voten') : ''}
                <div class="field"><span>Adresse · ${esc(d.base.replace(/^https?:\/\//, ''))}…</span><ion-input class="input" name="slug" value="${esc(p.slug)}" autocapitalize="off" autocomplete="off" maxlength="40" fill="solid"></ion-input></div>
                <div class="field"><span>Kurzbeschreibung</span><ion-input class="input" name="tagline" value="${esc(p.tagline || '')}" maxlength="120" fill="solid"></ion-input></div>
                <div class="field"><span>Über den Server</span><ion-textarea class="input" name="description" rows="5" maxlength="3000">${esc(p.description || '')}</ion-textarea></div>
                <div class="field"><span>Tags (bis zu 6)</span><div class="chips">${d.all_tags.map((t) => `<label class="chip"><input type="checkbox" name="tags" value="${esc(t)}" ${p.tags.includes(t) ? 'checked' : ''}><span>${esc(t)}</span></label>`).join('')}</div></div>
                <div class="field"><span>Discord-Einladung</span><ion-input maxlength="200" class="input" name="discord_url" type="url" value="${esc(p.discord_url || '')}" placeholder="https://discord.gg/…" fill="solid"></ion-input></div>
                <div class="field"><span>Website</span><ion-input maxlength="200" class="input" name="website_url" type="url" value="${esc(p.website_url || '')}" placeholder="https://" fill="solid"></ion-input></div>
                <div class="field"><span>Farbe</span><input type="color" name="color" value="${esc(p.color)}" style="width:80px;height:48px;padding:4px;background:var(--card);border:0;border-radius:12px"></div>
                <ion-button class="btn" type="submit" expand="block">Speichern</ion-button></form>`;
        bindEnter($('[data-addr]', body));
        $('[data-addr]', body)?.addEventListener('submit', once(async (e) => {
            e.preventDefault();
            try { toast((await api(`/servers/${id}/address`, { method: 'PUT', body: { subdomain: String(fv(e.target, 'subdomain')).trim().toLowerCase() || null } })).message); haptic(); } catch (ex) { toast(ex.message, true); }
        }));
        $('[data-open]', body)?.addEventListener('click', () => openExternal(d.url));
        $('[data-share]', body)?.addEventListener('click', () => copy(d.url));
        $('[data-widget]', body)?.addEventListener('click', () => copy(d.widget));
        $('[data-f]', body).addEventListener('submit', once(async (e) => {
            e.preventDefault();
            const f = e.target;
            const v = { enabled: fc(f, 'enabled'), listed: fc(f, 'listed'), slug: String(fv(f, 'slug')).trim().toLowerCase(), tagline: fv(f, 'tagline') || null, description: fv(f, 'description') || null,
                tags: $$('input[name="tags"]:checked', f).map((i) => i.value), discord_url: fv(f, 'discord_url') || null, website_url: fv(f, 'website_url') || null, color: fv(f, 'color') };
            try { toast((await api(`/servers/${id}/page`, { method: 'PUT', body: v })).message); haptic(); refresh(); } catch (ex) { toast(ex.message, true); }
        }));
    }

    async function modsScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Plugins & Mods</h1><p class="subtitle">Danach den Server neu starten.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api(`/servers/${id}/mods`); } catch (e) { return failed(body, e, refresh); }
        let source = 'modrinth';
        body.innerHTML = `${d.modpacks ? `<ion-segment class="yh-seg" value="modrinth" data-src><ion-segment-button value="modrinth"><ion-label>Mods</ion-label></ion-segment-button><ion-segment-button value="curseforge"><ion-label>Modpacks</ion-label></ion-segment-button></ion-segment>` : ''}
            <form data-s class="composer" style="margin-bottom:12px"><ion-input maxlength="60" class="input" name="q" placeholder="z. B. LuckPerms, WorldEdit" autocomplete="off" fill="solid" enterkeyhint="search"></ion-input><ion-button class="round" type="submit" aria-label="Suchen">${icon('search')}</ion-button></form>
            <div data-res></div>
            ${d.installed.length ? `<h2 class="section">Hier installiert</h2><ion-list lines="full" class="card tight">${d.installed.map((m) => `<ion-item class="row"><span class="rb"><span class="rt">${esc(m.name)}</span><span class="rs">${esc(m.version || '')}${m.status === 'pending' ? ' · wird installiert …' : m.status === 'failed' ? ' · fehlgeschlagen' : ''}</span></span>${m.removable ? `<button class="pill" data-del="${m.id}">Entfernen</button>` : ''}</ion-item>`).join('')}</ion-list>` : ''}`;
        bindEnter($('[data-s]', body));
        const res = $('[data-res]', body);
        const search = async () => {
            res.innerHTML = '<ion-skeleton-text animated class="skeleton"></ion-skeleton-text>';
            try {
                const r = await api(`/servers/${id}/mods/search?source=${source}&q=${encodeURIComponent(String(fv($('[data-s]', body), 'q')).trim())}`);
                res.innerHTML = r.items.length ? `<ion-list lines="full" class="card tight">${r.items.map((m) => `<ion-item class="row"><span class="rb"><span class="rt">${esc(m.title)}</span><span class="rs">${esc(m.description)}</span></span><button class="pill" data-add="${esc(m.id)}">Installieren</button></ion-item>`).join('')}</ion-list>` : `<div class="empty">${icon('search')}<div>Nichts gefunden.</div></div>`;
                $$('[data-add]', res).forEach((b) => b.addEventListener('click', async () => {
                    if (source === 'curseforge' && !(await ask({ title: 'Modpack installieren?', text: 'Das Pack wird in den Serverordner entpackt und kann Dateien überschreiben. Mach vorher ein Backup und stopp den Server.', button: 'Installieren', danger: true, submit: async () => ({}) }))) return;
                    b.disabled = true;
                    try { toast((await api(`/servers/${id}/mods`, { method: 'POST', body: { source, id: b.dataset.add } })).message); haptic(); b.textContent = '✓'; } catch (e) { toast(e.message, true); b.disabled = false; }
                }));
            } catch (e) { res.innerHTML = `<div class="empty">${esc(e.message)}</div>`; }
        };
        $('[data-s]', body).addEventListener('submit', (e) => { e.preventDefault(); search(); });
        $('[data-src]', body)?.addEventListener('ionChange', (e) => { source = e.detail.value || e.target.value; search(); });
        $$('[data-del]', body).forEach((b) => b.addEventListener('click', async () => { try { toast((await api(`/servers/${id}/mods/${b.dataset.del}`, { method: 'DELETE' })).message); refresh(); } catch (e) { toast(e.message, true); } }));
        search();
    }

    async function ideasScreen(el) {
        el.innerHTML = backBtn('Konto') + page(`<h1 class="title" style="margin-top:6px">Ideen & Wünsche</h1><p class="subtitle">Was sollen wir als Nächstes bauen?</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/ideas'); } catch (e) { return failed(body, e, refresh); }
        const tone = { open: 'var(--muted)', planned: 'var(--info)', doing: 'var(--warn)', done: 'var(--ok)', declined: 'var(--err)' };
        body.innerHTML = `<ion-button class="btn" data-new style="margin:0 0 14px">${icon('plus')}Idee vorschlagen</ion-button>`
            + (d.items.length ? `<ion-list lines="full" class="card tight">${d.items.map((x) => `<ion-item class="row">
                <button class="vote ${x.voted ? 'on' : ''}" data-v="${x.id}" ${x.closed ? 'disabled' : ''} aria-pressed="${x.voted}" aria-label="Voten">${icon('chevron-up')}<b>${x.votes}</b></button>
                <span class="rb"><span class="rt">${esc(x.title)}</span><span class="rs" style="color:${tone[x.status]};font-weight:600">${esc(x.status_label)}</span>
                ${x.body ? `<span class="rs">${esc(x.body)}</span>` : ''}${x.team_note ? `<span class="rs" style="color:var(--accent)">Team: ${esc(x.team_note)}</span>` : ''}</span></ion-item>`).join('')}</ion-list>`
            : `<div class="empty">${icon('star')}<div>Noch keine Ideen. Sei der oder die Erste!</div></div>`);
        $$('[data-v]', body).forEach((b) => b.addEventListener('click', async () => {
            haptic();
            try { const r = await api(`/ideas/${b.dataset.v}/vote`, { method: 'POST', body: {} }); b.classList.toggle('on', r.voted); b.setAttribute('aria-pressed', r.voted); $('b', b).textContent = r.votes; } catch (e) { toast(e.message, true); }
        }));
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'Neue Idee', text: 'Andere können dafür stimmen. Wir sagen dir Bescheid, wenn es geplant oder fertig ist.',
            fields: [['title', 'Was wünschst du dir?', 'text'], ['body', 'Details (optional)', 'text']], button: 'Vorschlagen',
            submit: (v) => api('/ideas', { method: 'POST', body: { title: v.title, body: v.body || null } }) }).then((r) => r && refresh()));
    }

    async function versionScreen(el, id, name) {
        el.innerHTML = backBtn(name) + page(`<h1 class="title" style="margin-top:6px">Version & Spiel</h1><p class="subtitle">${esc(name)}</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/versions`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = (d.variable ? `<ion-card class="card"><div class="card-label">${esc(d.variable.name)}</div><div class="mid">${esc(d.variable.value || '–')}</div><ion-button class="btn" data-ver>Version wechseln</ion-button>
                <div class="muted small" style="margin-top:8px">Der Server installiert die Version und startet neu, Welten bleiben. Sicherheitshalber vorher ein Backup machen.</div></ion-card>` : '')
            + (d.games.length > 1 ? `<ion-card class="card"><div class="card-label">Spiel</div><div class="mid">${esc(d.game || '–')}</div><ion-button class="btn ghost" data-game>Anderes Spiel</ion-button>
                <div class="muted small" style="margin-top:8px">Das neue Spiel wird frisch installiert. Dateien vom alten Spiel bleiben, also vorher Backup machen und aufräumen.</div></ion-card>` : '')
            || `<div class="empty">${icon('layers')}<div>Für dieses Spiel gibt es nichts umzustellen.</div></div>`;
        const opts = Object.fromEntries((d.versions.includes(d.variable?.value) ? d.versions : [d.variable?.value, ...d.versions]).filter(Boolean).map((v) => [v, v]));
        $('[data-ver]', body)?.addEventListener('click', () => ask({ title: 'Version wechseln', fields: [['version', 'Version', 'select', d.variable.value, opts], ['current_password', 'Dein Passwort', 'password']], button: 'Wechseln',
            submit: (v) => api(`/servers/${id}/version`, { method: 'POST', body: v }) }).then((r) => r && refresh()));
        $('[data-game]', body)?.addEventListener('click', () => ask({ title: 'Anderes Spiel', text: `Tippe zur Bestätigung „${name}“.`, danger: true,
            fields: [['egg_id', 'Neues Spiel', 'select', '', Object.fromEntries(d.games.filter((g) => g.name !== d.game).map((g) => [g.id, g.name]))], ['confirm', 'Servername', 'text'], ['current_password', 'Dein Passwort', 'password']], button: 'Spiel wechseln',
            submit: (v) => api(`/servers/${id}/game`, { method: 'POST', body: { egg_id: Number(v.egg_id), confirm: v.confirm, current_password: v.current_password } }) }).then((r) => r && pop()));
    }

    /* ---------- Support ---------- */
    const ticketPill = (s, label) => `<ion-badge color="${s === 'answered' ? 'primary' : s === 'closed' ? 'medium' : 'warning'}">${esc(label)}</ion-badge>`;

    async function supportScreen(el) {
        el.innerHTML = hdr('', roundBtn('data-new', 'plus', 'Neues Ticket')) + page(`${refresher}
            <h1 class="title">Support</h1><p class="subtitle">Wir antworten meist innerhalb weniger Stunden.</p><div data-body></div>`);
        bindRefresher(el);
        $('[data-new]', el).addEventListener('click', () => push(newTicketScreen, null));
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/tickets'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.tickets.length ? `<ion-list lines="full" class="card tight">${d.tickets.map((t) => `<ion-item button class="row" data-t="${t.id}">
            <span class="ri">${icon('message-square')}</span><span class="rb"><span class="rt">${esc(t.subject)}</span><span class="rs">#${t.id}${t.server ? ' · ' + esc(t.server) : ''} · ${esc(t.last_reply || '')}</span></span>
            ${ticketPill(t.status, t.status_label)}</ion-item>`).join('')}</ion-list>`
            : `<ion-card class="card"><div class="empty">${icon('life-buoy')}<div>Noch keine Tickets. Wenn etwas nicht klappt, schreib uns.</div></div><ion-button class="btn" data-new2>${icon('plus')}Ticket erstellen</ion-button></ion-card>`;
        if (d.availability) body.insertAdjacentHTML('afterbegin', `<ion-card class="card"><ion-item lines="none" class="row ${d.availability.online ? 'ok' : 'warn'}"><span class="ri">${icon(d.availability.online ? 'circle-check' : 'clock')}</span><span class="rb"><span class="rt" style="color:var(--text);white-space:normal">${esc(d.availability.text)}</span></span></ion-item></ion-card>`);
        $$('[data-t]', body).forEach((b) => b.addEventListener('click', () => push(ticketScreen, Number(b.dataset.t))));
        $('[data-new2]', body)?.addEventListener('click', () => push(newTicketScreen, null));
        body.insertAdjacentHTML('beforeend', `<h2 class="section">Selbst nachlesen</h2><ion-list lines="full" class="card tight"><ion-item button class="row" data-help><span class="ri">${icon('file-text')}</span><span class="rb"><span class="rt">Hilfe-Center</span><span class="rs">Anleitungen und häufige Fragen</span></span><span class="chev">${icon('external-link')}</span></ion-item></ion-list>`);
        $('[data-help]', body).addEventListener('click', () => push(helpScreen));
    }

    async function ticketScreen(el, id) {
        el.innerHTML = backBtn('Support') + page('<div data-body></div>');
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = (await api(`/tickets/${id}`)).ticket; } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<h1 class="title" style="margin-top:6px;font-size:28px">${esc(d.subject)}</h1>
            <p class="subtitle">#${d.id}${d.server ? ' · ' + esc(d.server) : ''} · ${ticketPill(d.status, d.status_label)}</p>
            <div class="msgs">${d.messages.map((m) => `<div class="msg ${m.staff ? 'staff' : 'me'}"><div class="msg-meta">${esc(m.author)} · ${esc(m.date)}</div><div class="msg-body">${esc(m.body)}</div></div>`).join('')}</div>
            <form class="composer" data-reply><ion-textarea class="input" name="body" placeholder="${d.status === 'closed' ? 'Antworten öffnet das Ticket wieder' : 'Antwort schreiben …'}" maxlength="10000" rows="2"></ion-textarea>
            <ion-button class="round" type="submit" aria-label="Senden">${icon('send')}</ion-button></form>
            ${d.can_rate ? `<ion-card class="card" style="margin-top:14px"><div class="mid" style="font-size:19px">War die Hilfe gut?</div>
                <div class="btn-row"><ion-button class="btn ghost" data-rate="1">${icon('thumbs-up')}Ja</ion-button><ion-button class="btn ghost" data-rate="-1">${icon('thumbs-down')}Nein</ion-button></div></ion-card>`
              : d.rating ? `<p class="muted center small" style="margin-top:14px">${d.rating > 0 ? 'Danke für deine Bewertung!' : 'Danke für dein Feedback, wir schauen uns das an.'}</p>` : ''}
            <ion-button class="btn ghost" data-close style="margin-top:14px">${d.status === 'closed' ? 'Ticket wieder öffnen' : 'Ticket schließen'}</ion-button>`;
        const ic = $('ion-content', el);
        requestAnimationFrame(() => { try { ic?.scrollToBottom?.(0); } catch {} });
        $('[data-reply]', body).addEventListener('submit', async (e) => {
            e.preventDefault();
            const f = e.target, v = String(fv(f, 'body')).trim();
            if (v.length < 2) return;
            f.querySelector('[type=submit]').disabled = true;
            try { await api(`/tickets/${id}/reply`, { method: 'POST', body: { body: v } }); haptic(); refresh(); }
            catch (ex) { toast(ex.message, true); f.querySelector('[type=submit]').disabled = false; }
        });
        $$('[data-rate]', body).forEach((b) => b.addEventListener('click', () => {
            const good = b.dataset.rate === '1';
            if (good) return api(`/tickets/${id}/rate`, { method: 'POST', body: { rating: 1 } }).then((r) => { toast(r.message); haptic(); refresh(); }).catch((e) => toast(e.message, true));
            ask({ title: 'Was können wir besser machen?', fields: [['rating_comment', 'Dein Feedback (optional)', 'text']], button: 'Senden',
                submit: (v) => api(`/tickets/${id}/rate`, { method: 'POST', body: { rating: -1, rating_comment: v.rating_comment } }) }).then((r) => r && refresh());
        }));
        $('[data-close]', body).addEventListener('click', async () => {
            try { await api(`/tickets/${id}/close`, { method: 'POST', body: {} }); refresh(); } catch (ex) { toast(ex.message, true); }
        });
    }

    async function newTicketScreen(el, serverId) {
        el.innerHTML = backBtn() + page(`<h1 class="title" style="margin-top:6px">Neues Ticket</h1><p class="subtitle">Beschreib kurz, was nicht klappt.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 1);
        let d;
        try { d = await api('/tickets'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<form data-f>
            <div class="field"><span>Betreff</span><ion-input class="input" name="subject" maxlength="150" fill="solid"></ion-input></div>
            <div class="field"><span>Thema</span><ion-select class="input-sel" name="category" value="${esc(serverId ? 'technical' : 'general')}">${Object.entries(d.categories).map(([k, v]) => `<ion-select-option value="${esc(k)}">${esc(v)}</ion-select-option>`).join('')}</ion-select></div>
            ${d.servers.length ? `<div class="field"><span>Server (optional)</span><ion-select class="input-sel" name="server_id" value="${serverId ? esc(serverId) : ''}"><ion-select-option value="">Kein bestimmter Server</ion-select-option>${d.servers.map((s) => `<ion-select-option value="${s.id}">${esc(s.name)}</ion-select-option>`).join('')}</ion-select></div>` : ''}
            <div class="field"><span>Nachricht</span><ion-textarea class="input" name="body" maxlength="10000" rows="5"></ion-textarea></div>
            <div class="error-text" data-err></div>
            <ion-button class="btn" type="submit" expand="block">${icon('send')}Absenden</ion-button></form>`;
        bindEnter($('[data-f]', body));
        $('[data-f]', body).addEventListener('submit', async (e) => {
            e.preventDefault();
            const f = e.target, btn = f.querySelector('[type=submit]');
            btn.disabled = true;
            try {
                const r = await api('/tickets', { method: 'POST', body: { subject: String(fv(f, 'subject')).trim(), category: fv(f, 'category'), server_id: fv(f, 'server_id') || null, body: String(fv(f, 'body')).trim() } });
                toast(r.message);
                stack.pop()?.el.remove();
                push(ticketScreen, r.id);
            } catch (ex) { $('[data-err]', f).textContent = ex.message; btn.disabled = false; }
        });
    }

    /* ---------- Finanzen ---------- */
    async function billingScreen(el) {
        el.innerHTML = hdr('', roundBtn('data-order', 'plus', 'Server bestellen')) + page(`${refresher}
            <h1 class="title">Finanzen</h1><p class="subtitle">Abos, Guthaben und Rechnungen</p><div data-body></div>`);
        bindRefresher(el);
        $('[data-order]', el).addEventListener('click', () => push(shopScreen));
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/billing'); } catch (e) { return failed(body, e, refresh); }
        const cls = { active: 'success', suspended: 'danger', cancelled: 'warning', expired: 'medium', provisioning: 'primary', frozen: 'primary' };
        const w = await api('/wallet').catch(() => null);
        body.innerHTML = (w ? `<ion-card class="card wallet-card"><div class="card-label">Guthaben</div><div class="big">${esc(w.balance)}</div><div class="btn-row"><ion-button class="btn" data-wallet>${icon('plus')}Aufladen</ion-button><ion-button class="btn ghost" data-wallet>Gutscheine & Freunde</ion-button></div></ion-card>` : '')
            + `<h2 class="section"${w ? '' : ' style="margin-top:0"'}>Abos</h2>` + (d.subscriptions.length ? d.subscriptions.map((s) => `<ion-card class="card">
                <div style="display:flex;justify-content:space-between;gap:10px;align-items:flex-start"><div><div class="mid">${esc(s.server)}</div><div class="muted">${esc(s.plan || '')}</div></div><ion-badge color="${cls[s.status] || 'medium'}">${esc(s.status_label)}</ion-badge></div>
                <div class="split" style="margin:16px 0 0"><div><div class="card-label small">Monatlich</div><div style="font-weight:700;font-size:18px">${esc(s.monthly)}</div></div>
                <div><div class="card-label small">${s.status === 'cancelled' ? 'Läuft bis' : 'Bezahlt bis'}</div><div style="font-weight:700;font-size:18px">${esc(s.paid_until || '–')}</div></div></div>
                ${['active', 'suspended', 'frozen', 'cancelled'].includes(s.status) ? `<ion-button class="btn ghost" data-manage="${s.id}" style="margin-top:14px">${icon('settings')}${s.test ? 'Server behalten' : 'Verwalten'}</ion-button>` : ''}
                ${s.status === 'active' ? ''
                    : s.status === 'suspended' ? `<ion-button class="btn" data-pay="${s.id}">Zahlung prüfen</ion-button>`
                    : s.status === 'frozen' ? `<div class="muted small" style="margin-top:10px">Eingefroren · ${esc(s.frozen_left || '')} Restlaufzeit gespeichert</div><ion-button class="btn" data-unfreeze="${s.id}">${icon('play')}Wieder starten</ion-button>` : ''}
            </ion-card>`).join('') : `<ion-card class="card"><div class="empty">${icon('credit-card')}<div>Noch keine Abos.</div></div></ion-card>`);
        body.insertAdjacentHTML('beforeend', `<h2 class="section">Rechnungen</h2>` + (d.invoices.length ? `<ion-list lines="full" class="card tight">${d.invoices.map((i) => `<ion-item button class="row" data-inv="${i.id}">
            <span class="ri">${icon('receipt')}</span><span class="rb"><span class="rt">${esc(i.number)}</span><span class="rs">${esc(i.date)}</span></span><span class="rv">${esc(i.free ? 'Kostenlos' : i.amount)}</span></ion-item>`).join('')}</ion-list>`
            : `<ion-card class="card"><div class="empty">${icon('receipt')}<div>Noch keine Rechnungen.</div></div></ion-card>`));
        $$('[data-inv]', body).forEach((b) => b.addEventListener('click', async () => {
            try { const { url } = await api(`/invoices/${b.dataset.inv}/link`); openExternal(url); } catch (e) { toast(e.message, true); }
        }));
        $$('[data-freeze]', body).forEach((b) => b.addEventListener('click', () => ask({ title: 'Server einfrieren?', text: 'Der Server wird ausgeschaltet und PayPal bucht nichts ab. Deine Dateien bleiben, die bezahlte Restzeit wird gespeichert. Nach spätestens 60 Tagen läuft er automatisch weiter.',
            fields: [['password', 'Dein Passwort', 'password']], button: 'Einfrieren', submit: (v) => api(`/billing/${b.dataset.freeze}/freeze`, { method: 'POST', body: v }) }).then((r) => r && refresh())));
        $$('[data-unfreeze]', body).forEach((b) => b.addEventListener('click', () => busy(b, async () => {
            try { const r = await api(`/billing/${b.dataset.unfreeze}/unfreeze`, { method: 'POST', body: {} }); toast(r.message); haptic(); refresh(); } catch (e) { toast(e.message, true); }
        })));
        $$('[data-change]', body).forEach((b) => b.addEventListener('click', () => push(changePlanScreen, b.dataset.change)));
        $$('[data-manage]', body).forEach((b) => b.addEventListener('click', () => push(manageScreen, b.dataset.manage)));
        $$('[data-wallet]', body).forEach((b) => b.addEventListener('click', () => push(walletScreen)));
        $$('[data-pay]', body).forEach((b) => b.addEventListener('click', () => sheet(`<h3>Zahlung fehlt</h3><p>PayPal konnte die letzte Monatszahlung nicht abbuchen. Prüf in PayPal unter „Automatische Zahlungen“, ob das Zahlungsmittel noch stimmt. Sobald PayPal zahlt, läuft dein Server wieder von selbst.</p><ion-button class="btn" data-pp>PayPal öffnen</ion-button>`, (sh, close) => $('[data-pp]', sh).addEventListener('click', () => { close(); openExternal('https://www.paypal.com/myaccount/autopay/'); }))));
        $$('[data-cancel]', body).forEach((b) => b.addEventListener('click', () => push(manageScreen, b.dataset.cancel)));
        $$('[data-cancel-old]', body).forEach((b) => b.addEventListener('click', () => {
            const sub = d.subscriptions.find((s) => String(s.id) === b.dataset.cancel);
            sheet(`<h3>„${esc(sub.server)}“ kündigen?</h3><p>Der Server läuft bis ${esc(sub.paid_until || 'zum Ende des Zeitraums')} weiter und wird danach abgeschaltet. Bestätige mit deinem Passwort.</p>
                <form novalidate><div class="field"><span>Passwort</span><ion-input maxlength="200" class="input" name="password" type="password" autocomplete="current-password" fill="solid"></ion-input></div>
                <div class="field"><span>Grund (optional)</span><ion-input class="input" name="reason" maxlength="200" fill="solid"></ion-input></div><div class="error-text" data-err></div>
                <div class="btn-row"><ion-button type="button" class="btn ghost" data-x>Abbrechen</ion-button><ion-button class="btn danger" type="submit">Kündigen</ion-button></div></form>`, (sh, close) => {
                $('[data-x]', sh).addEventListener('click', close);
                const cf = $('form', sh);
                bindEnter(cf);
                cf.addEventListener('submit', once(async (e) => {
                    e.preventDefault();
                    try { const r = await api(`/billing/${sub.id}/cancel`, { method: 'POST', body: { password: fv(cf, 'password'), reason: fv(cf, 'reason') } }); close(); toast(r.message); refresh(); }
                    catch (ex) { $('[data-err]', sh).textContent = ex.message; }
                }));
            });
        }));
    }

    /* ---------- Guthaben ---------- */
    async function walletScreen(el) {
        el.innerHTML = backBtn('Finanzen') + page(`<h1 class="title" style="margin-top:6px">Guthaben</h1><p class="subtitle">Abos mit Guthaben zahlen, Gutscheine, Freunde einladen.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/wallet'); } catch (e) { return failed(body, e, refresh); }
        const via = () => new Promise((resolve) => {
            if (!(d.paypal && d.stripe)) return resolve(d.stripe ? 'stripe' : 'paypal');
            let picked = null;
            sheet(`<h3>Wie möchtest du zahlen?</h3><ion-button class="btn" data-v="paypal">PayPal</ion-button><ion-button class="btn ghost" data-v="stripe">${icon('credit-card')}Karte, Apple Pay, EPS …</ion-button>`, (sh, close) => {
                $$('[data-v]', sh).forEach((b) => b.addEventListener('click', () => { picked = b.dataset.v; close(); resolve(picked); }));
            }, () => { if (!picked) resolve(null); });
        });
        const start = async (kind, v) => {
            const how = await via();
            if (!how) return null;
            const r = await api('/wallet/' + kind, { method: 'POST', body: { ...v, via: how } });
            await openExternal(r.url);
            sheet(`<h3>Bezahlung im Browser</h3><p>Schließ die Zahlung im Browser ab und komm dann zurück. Das Guthaben ist danach sofort da.</p><ion-button class="btn" data-ok>Fertig, aktualisieren</ion-button>`, (sh, close) => {
                $('[data-ok]', sh).addEventListener('click', () => { close(); refresh(); });
            });
            return {};
        };
        body.innerHTML = `<ion-card class="card wallet-card"><div class="card-label">Dein Guthaben</div><div class="big">${esc(d.balance)}</div>
                ${d.paypal || d.stripe ? `<div class="chips" style="margin:12px 0 4px">${d.amounts.map((a) => `<button class="chip-btn" data-amt="${a}">${a} €</button>`).join('')}<button class="chip-btn" data-amt="">Anderer Betrag</button></div>` : '<div class="muted small">Aufladen ist gerade nicht möglich.</div>'}</ion-card>
            <ion-list lines="full" class="card tight">
                <ion-item button class="row" data-redeem><span class="ri">${icon('star')}</span><span class="rb"><span class="rt">Gutschein einlösen</span><span class="rs">Code von einer Gutscheinkarte</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>
                ${d.paypal || d.stripe ? `<ion-item button class="row" data-gift><span class="ri">${icon('send')}</span><span class="rb"><span class="rt">Gutschein verschenken</span><span class="rs">Guthaben für den Server eines Freundes</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>` : ''}
            </ion-list>
            <h2 class="section">Freunde einladen</h2>
            <ion-card class="card"><div class="muted" style="margin-bottom:10px">${d.ref.has_bonus ? `Dein Freund bekommt ${esc(d.ref.welcome)}, du ${esc(d.ref.bonus)}, sobald er einen Server bezahlt.` : 'Teile deinen Link.'}${d.ref.partner ? ` Als Partner bekommst du zusätzlich ${d.ref.partner} % jeder Zahlung.` : ''}</div>
                <div class="mono small" style="word-break:break-all;margin-bottom:10px">${esc(d.ref.link)}</div>
                <div class="btn-row"><ion-button class="btn" data-share>${icon('send')}Teilen</ion-button><ion-button class="btn ghost" data-copylink>${icon('copy')}Kopieren</ion-button></div>
                <div class="split" style="margin-top:14px"><div><div class="card-label small">Registriert</div><div style="font-weight:700;font-size:18px">${d.ref.count}</div></div><div><div class="card-label small">Verdient</div><div style="font-weight:700;font-size:18px">${esc(d.ref.earned)}</div></div></div></ion-card>
            ${d.cards.length ? `<h2 class="section">Deine Gutscheine</h2><ion-list lines="full" class="card tight">${d.cards.map((c) => `<ion-item button class="row" data-code="${esc(c.code)}" ${c.open ? '' : 'disabled'}><span class="ri">${icon('star')}</span><span class="rb"><span class="rt mono">${esc(c.code)}</span><span class="rs">${esc(c.amount)} · ${c.open ? 'gültig bis ' + esc(c.until || '') : 'eingelöst'}</span></span>${c.open ? `<span class="chev">${icon('copy')}</span>` : ''}</ion-item>`).join('')}</ion-list>` : ''}
            <h2 class="section">Verlauf</h2>
            ${d.history.length ? `<ion-list lines="full" class="card tight">${d.history.map((t) => `<ion-item class="row"><span class="rb"><span class="rt">${esc(t.label)}</span><span class="rs">${esc(t.note || '')}</span><span class="rs">${esc(t.date)}</span></span><span class="rv" style="color:${t.plus ? 'var(--ok)' : 'var(--text)'}">${esc(t.amount)}</span></ion-item>`).join('')}</ion-list>`
                : `<div class="empty">${icon('credit-card')}<div>Noch keine Bewegungen. Lade auf, lös einen Gutschein ein oder lad Freunde ein.</div></div>`}`;
        $$('[data-amt]', body).forEach((b) => b.addEventListener('click', () => {
            if (b.dataset.amt) return busy(body, () => start('topup', { amount: Number(b.dataset.amt) }).catch((e) => toast(e.message, true)));
            ask({ title: 'Guthaben aufladen', text: `Mindestens ${d.min} €.`, fields: [['amount', 'Betrag in €', 'number', '10']], button: 'Weiter',
                submit: (v) => start('topup', { amount: Number(String(v.amount).replace(',', '.')) }) });
        }));
        $('[data-redeem]', body).addEventListener('click', () => ask({ title: 'Gutschein einlösen', fields: [['code', 'Code', 'code']], button: 'Einlösen',
            submit: (v) => api('/wallet-redeem', { method: 'POST', body: { code: v.code } }) }).then((r) => r && refresh()));
        $('[data-gift]', body)?.addEventListener('click', () => ask({ title: 'Gutschein verschenken', text: 'Du bekommst den Code per E-Mail, auf Wunsch geht er auch direkt an deinen Freund.',
            fields: [['amount', 'Wert in €', 'number', '25'], ['recipient', 'E-Mail des Freundes (optional)', 'email'], ['message', 'Nachricht (optional)', 'text']], button: 'Weiter',
            submit: (v) => start('giftcard', { amount: Number(String(v.amount).replace(',', '.')), recipient: v.recipient || null, message: v.message || null }) }));
        $('[data-copylink]', body).addEventListener('click', () => copy(d.ref.link));
        $('[data-share]', body).addEventListener('click', async () => {
            try { if (navigator.share) await navigator.share({ title: 'Your Hoster', text: 'Hol dir deinen Gameserver bei Your Hoster:', url: d.ref.link }); else copy(d.ref.link); } catch {}
        });
        $$('[data-code]', body).forEach((b) => b.addEventListener('click', () => copy(b.dataset.code)));
    }

    /* ---------- ein Abo verwalten ---------- */
    async function manageScreen(el, id) {
        el.innerHTML = backBtn('Finanzen') + page('<div data-body></div>');
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/plans/' + id); } catch (e) { return failed(body, e, refresh); }
        const payLabel = { paypal: 'PayPal', credit: 'Guthaben', free: 'Kostenlos', test: 'Testserver' }[d.payment];
        const done = (r) => { if (r) { haptic(); refresh(); } };
        const call = (path, method, payload, ctl) => busy(ctl || body, async () => { try { const r = await api(`/plans/${id}/${path}`, { method, body: payload || {} }); toast(r.message); haptic(); refresh(); } catch (e) { toast(e.message, true); } });
        body.innerHTML = `<h1 class="title" style="margin-top:6px">${esc(d.name)}</h1><p class="subtitle">${esc(d.plan)} · ${esc(payLabel)}</p>
            <ion-card class="card"><div class="split"><div><div class="card-label small">${d.cancelled ? 'Läuft bis' : 'Bezahlt bis'}</div><div style="font-weight:700;font-size:18px">${esc(d.paid_until || '–')}</div></div>
                <div><div class="card-label small">${d.yearly ? 'Pro Jahr' : 'Pro Monat'}</div><div style="font-weight:700;font-size:18px">${esc(d.price)}</div></div></div>
                ${d.wallet ? `<div class="muted small" style="margin-top:12px">Dein Guthaben: ${esc(d.balance)}</div>` : ''}</ion-card>
            ${d.payment === 'test' ? `<h2 class="section">Server behalten</h2><ion-card class="card"><div class="muted" style="margin-bottom:12px">Wähl ein Paket. Bezahlt wird mit Guthaben; Dateien und Einstellungen bleiben.</div><ion-button class="btn" data-keep>${icon('check')}Server behalten</ion-button><ion-button class="btn ghost" data-topup>Guthaben aufladen</ion-button></ion-card>` : ''}
            ${d.payment === 'credit' && !d.cancelled ? `<h2 class="section">Zahlung mit Guthaben</h2><ion-list lines="full" class="card tight">
                <ion-item lines="none" class="row check"><span class="rb"><span class="rt">Automatisch verlängern</span><span class="rs">Einen Tag vor Ablauf aus dem Guthaben</span></span><ion-checkbox data-auto slot="end" ${d.auto_renew ? 'checked' : ''}></ion-checkbox></ion-item>
                ${d.price_year ? `<ion-item button class="row" data-period><span class="ri">${icon('clock')}</span><span class="rb"><span class="rt">Nächster Zeitraum: ${d.period_months >= 12 ? '12 Monate' : '1 Monat'}</span><span class="rs">1 Monat ${esc(d.price_month)} · 12 Monate ${esc(d.price_year)} (−${d.yearly_discount} %)</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>` : ''}
                ${d.can_pay_now ? `<ion-item button lines="none" class="row link" data-paynow><span class="ri">${icon('credit-card')}</span><span class="rb"><span class="rt">Jetzt ${esc(d.price)} zahlen</span></span></ion-item>` : ''}</ion-list>` : ''}
            ${d.can_to_credit ? `<h2 class="section">Lieber mit Guthaben zahlen</h2><ion-card class="card"><div class="muted" style="margin-bottom:12px">PayPal bucht nichts mehr ab. Deine bezahlte Zeit bleibt, danach verlängert sich das Abo aus deinem Guthaben.</div><ion-button class="btn ghost" data-tocredit>Auf Guthaben umstellen</ion-button></ion-card>` : ''}
            ${d.addons.length ? `<h2 class="section">Extras</h2><ion-list lines="full" class="card tight">${d.addons.map((a) => `<ion-item button class="row" data-addon="${a.id}"><span class="ri">${icon('plus')}</span><span class="rb"><span class="rt">${esc(a.label)}</span><span class="rs">${esc(a.price)} / Monat${a.qty ? ' · gebucht: ' + a.qty + '×' : ''}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`).join('')}</ion-list>` : ''}
            ${d.can_cancel ? `<h2 class="section">Kündigen</h2><ion-list lines="full" class="card tight">
                ${d.can_freeze ? `<ion-item button class="row" data-freeze><span class="ri">${icon('clock')}</span><span class="rb"><span class="rt">Pause gefällig?</span><span class="rs">Einfrieren: nichts wird abgebucht, Dateien bleiben</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>` : ''}
                ${d.offer ? `<ion-item button class="row" data-offer><span class="ri" style="color:var(--ok)">${icon('star')}</span><span class="rb"><span class="rt">${esc(d.offer)} Guthaben als Dankeschön</span><span class="rs">Bleib bei uns und wir schreiben es dir sofort gut</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>` : ''}
                <ion-item button class="row danger" data-cancel><span class="ri">${icon('x')}</span><span class="rb"><span class="rt">Abo kündigen</span></span></ion-item></ion-list>` : ''}`;
        $('[data-topup]', body)?.addEventListener('click', () => push(walletScreen));
        $('[data-keep]', body)?.addEventListener('click', () => ask({ title: 'Server behalten', fields: [['plan_id', 'Paket', 'select', d.keep_plans[0]?.id, Object.fromEntries(d.keep_plans.map((p) => [p.id, p.label]))], ['months', 'Zahlen für', 'select', '1', { 1: '1 Monat', 12: `12 Monate (−${d.yearly_discount} %)` }]], button: 'Behalten',
            submit: (v) => api(`/plans/${id}/keep`, { method: 'POST', body: { plan_id: Number(v.plan_id), months: Number(v.months) } }) }).then(done));
        $('[data-auto]', body)?.addEventListener('ionChange', (e) => call('settings', 'PUT', { auto_renew: e.target.checked }));
        $('[data-period]', body)?.addEventListener('click', () => ask({ title: 'Nächster Zeitraum', fields: [['period_months', 'Zahlen für', 'select', String(d.period_months), { 1: '1 Monat – ' + d.price_month, 12: '12 Monate – ' + d.price_year }]], button: 'Speichern',
            submit: (v) => api(`/plans/${id}/settings`, { method: 'PUT', body: { period_months: Number(v.period_months) } }) }).then(done));
        $('[data-paynow]', body)?.addEventListener('click', (e) => call('pay-now', 'POST', null, e.currentTarget));
        $('[data-tocredit]', body)?.addEventListener('click', () => ask({ title: 'Auf Guthaben umstellen?', text: `PayPal bucht dieses Abo nicht mehr ab. Sorg dafür, dass du bis ${d.paid_until} genug Guthaben hast.`,
            fields: [['months', 'Zahlen für', 'select', '1', Object.assign({ 1: '1 Monat' }, d.price_year ? { 12: `12 Monate (−${d.yearly_discount} %)` } : {})]], button: 'Umstellen',
            submit: (v) => api(`/plans/${id}/to-credit`, { method: 'POST', body: { months: Number(v.months) } }) }).then(done));
        $$('[data-addon]', body).forEach((b) => b.addEventListener('click', () => {
            const a = d.addons.find((x) => String(x.id) === b.dataset.addon);
            ask({ title: a.label, text: 'Der Rest des aktuellen Zeitraums wird jetzt vom Guthaben abgezogen.', fields: [['qty', 'Anzahl', 'select', String(a.qty), Object.fromEntries([...Array(a.max + 1).keys()].map((i) => [i, i + '×']))]], button: 'Übernehmen',
                submit: (v) => api(`/plans/${id}/addon`, { method: 'PUT', body: { addon_id: a.id, qty: Number(v.qty) } }) }).then(done);
        }));
        $('[data-freeze]', body)?.addEventListener('click', () => ask({ title: 'Server einfrieren?', text: 'Der Server wird ausgeschaltet und es wird nichts abgebucht. Deine Dateien bleiben, die bezahlte Restzeit wird gespeichert.',
            fields: [['password', 'Dein Passwort', 'password']], button: 'Einfrieren', submit: (v) => api(`/billing/${id}/freeze`, { method: 'POST', body: v }) }).then(done));
        $('[data-offer]', body)?.addEventListener('click', (e) => call('offer', 'POST', null, e.currentTarget));
        $('[data-cancel]', body)?.addEventListener('click', () => ask({ title: `„${d.name}“ kündigen?`, text: `Der Server läuft bis ${d.paid_until || 'zum Ende des Zeitraums'} weiter und wird danach abgeschaltet.`, danger: true,
            fields: [['reason_key', 'Warum kündigst du?', 'select', 'other', d.reasons], ['reason', 'Sonst noch etwas? (optional)', 'text'], ['password', 'Dein Passwort', 'password']], button: 'Kündigen',
            submit: (v) => api(`/billing/${id}/cancel`, { method: 'POST', body: v }) }).then((r) => { if (r) { pop(); refresh(); } }));
    }

    /* ---------- Team-Modus ---------- */
    async function teamScreen(el) {
        el.innerHTML = backBtn('Konto') + page(`<h1 class="title" style="margin-top:6px">Team</h1><p class="subtitle">Tickets, Nodes und Server auf einen Blick.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/team'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<div class="meters">
                <div class="meter"><div class="ml">Offene Tickets</div><div class="mv">${d.tickets_open}</div><div class="ms">${d.tickets_mine} für dich</div></div>
                <div class="meter"><div class="ml">Neue Abos heute</div><div class="mv">${d.new_subs_today}</div><div class="ms">${d.today ? 'Einnahmen ' + esc(d.today) : '&nbsp;'}</div></div></div>
            ${d.mrr ? `<ion-card class="card"><div class="card-label">Monatlich wiederkehrend</div><div class="big">${esc(d.mrr)}</div></ion-card>` : ''}
            <ion-list lines="full" class="card tight">
                <ion-item button class="row" data-tk><span class="ri">${icon('message-square')}</span><span class="rb"><span class="rt">Tickets</span><span class="rs">${d.on_duty.length ? 'Im Dienst: ' + esc(d.on_duty.join(', ')) : 'Gerade niemand im Dienst'}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>
                <ion-item button class="row" data-sv><span class="ri">${icon('server')}</span><span class="rb"><span class="rt">Server suchen</span><span class="rs">Name, Kunde oder E-Mail · Start/Stopp</span></span><span class="chev">${icon('chevron-right')}</span></ion-item></ion-list>
            ${d.nodes.length ? `<h2 class="section">Nodes</h2><ion-list lines="full" class="card tight">${d.nodes.map((n) => `<ion-item lines="full" class="row ${n.up ? '' : 'err'}"><span class="ri">${icon(n.up ? 'circle-check' : 'circle-x')}</span><span class="rb"><span class="rt">${esc(n.name)}</span><span class="rs">${n.up ? `RAM ${n.memory ?? '–'} % · Speicher ${n.disk ?? '–'} %` : 'nicht erreichbar'}</span></span></ion-item>`).join('')}</ion-list>` : ''}`;
        $('[data-tk]', body).addEventListener('click', () => push(teamTicketsScreen));
        $('[data-sv]', body).addEventListener('click', () => push(teamServersScreen));
    }

    async function teamTicketsScreen(el, status = 'open') {
        el.innerHTML = backBtn('Team') + page(`<h1 class="title" style="margin-top:6px">Tickets</h1><ion-segment class="yh-seg" value="${esc(status)}" style="margin-top:8px">${[['open', 'Offen'], ['answered', 'Beantwortet'], ['closed', 'Zu']].map(([k, v]) => `<ion-segment-button value="${k}"><ion-label>${v}</ion-label></ion-segment-button>`).join('')}</ion-segment><div data-body></div>`);
        $('ion-segment', el)?.addEventListener('ionChange', (e) => { const v = e.detail.value || e.target.value; if (v && v !== status) { pop(); push(teamTicketsScreen, v); } });
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/team/tickets?status=' + status); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.items.length ? `<ion-list lines="full" class="card tight">${d.items.map((t) => `<ion-item button class="row" data-t="${t.id}"><span class="ri" style="${t.priority === 'high' ? 'color:var(--err)' : ''}">${icon('message-square')}</span><span class="rb"><span class="rt">${esc(t.subject)}</span><span class="rs">#${t.id} · ${esc(t.user || '')} · ${esc(t.last)}${t.mine ? ' · dir zugewiesen' : ''}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`).join('')}</ion-list>`
            : `<div class="empty">${icon('check')}<div>Nichts offen.</div></div>`;
        $$('[data-t]', body).forEach((b) => b.addEventListener('click', () => push(teamTicketScreen, Number(b.dataset.t))));
    }

    async function teamTicketScreen(el, id) {
        el.innerHTML = backBtn('Tickets') + page('<div data-body></div>');
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/team/tickets/' + id); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<h1 class="title" style="margin-top:6px;font-size:26px">${esc(d.subject)}</h1><p class="subtitle">#${d.id} · ${esc(d.user.name)}${d.server ? ' · ' + esc(d.server) : ''}</p>
            ${d.user.notes || d.user.tags.length ? `<ion-card class="card"><div class="card-label">Notizen</div>${d.user.tags.length ? `<div class="muted small">${esc(d.user.tags.join(', '))}</div>` : ''}<div style="white-space:pre-wrap">${esc(d.user.notes || '')}</div></ion-card>` : ''}
            <div class="msgs">${d.messages.map((m) => `<div class="msg ${m.staff ? 'me' : ''}" ${m.internal ? 'style="opacity:.7;border:1px dashed var(--warn)"' : ''}><div class="small muted">${esc(m.name || '')} · ${esc(m.at)}${m.internal ? ' · intern' : ''}</div><div style="white-space:pre-wrap">${esc(m.body)}</div></div>`).join('')}</div>
            <form data-f style="margin-top:14px">
                ${d.templates.length || d.ai ? `<div class="chips" style="margin-bottom:8px">${d.ai ? '<button type="button" class="chip-btn" data-ai>KI-Vorschlag</button>' : ''}${d.templates.map((t, i) => `<button type="button" class="chip-btn" data-tpl="${i}">${esc(t.title)}</button>`).join('')}</div>` : ''}
                <div class="field"><span>Antwort</span><ion-textarea class="input" name="body" rows="6" maxlength="10000"></ion-textarea></div>
                <ion-item lines="none" class="row check"><span class="rb"><span class="rt">Interne Notiz</span></span><ion-checkbox name="internal" slot="end"></ion-checkbox></ion-item>
                <ion-item lines="none" class="row check"><span class="rb"><span class="rt">Danach schließen</span></span><ion-checkbox name="close" slot="end"></ion-checkbox></ion-item>
                <ion-button class="btn" type="submit" expand="block" style="margin-top:12px">${icon('send')}Senden</ion-button></form>`;
        const f = $('[data-f]', body);
        bindEnter(f);
        $$('[data-tpl]', f).forEach((b) => b.addEventListener('click', () => { fel(f, 'body').value = d.templates[b.dataset.tpl].body; }));
        $('[data-ai]', f)?.addEventListener('click', async (e) => {
            e.target.disabled = true; e.target.textContent = 'Schreibe …';
            try { fel(f, 'body').value = (await api(`/team/tickets/${id}/draft`, { method: 'POST', body: {} })).draft; } catch (ex) { toast(ex.message, true); }
            e.target.disabled = false; e.target.textContent = 'KI-Vorschlag';
        });
        f.addEventListener('submit', once(async (e) => {
            e.preventDefault();
            if (String(fv(f, 'body')).trim().length < 2) return;
            try { toast((await api(`/team/tickets/${id}/reply`, { method: 'POST', body: { body: fv(f, 'body'), internal: fc(f, 'internal'), close: fc(f, 'close') } })).message); haptic(); refresh(); } catch (ex) { toast(ex.message, true); }
        }));
    }

    async function teamServersScreen(el) {
        el.innerHTML = backBtn('Team') + page(`<h1 class="title" style="margin-top:6px">Server</h1><form data-s class="composer" style="margin:8px 0 14px"><ion-input maxlength="60" class="input" name="q" placeholder="Name, Kunde oder E-Mail" autocomplete="off" fill="solid" enterkeyhint="search"></ion-input><ion-button class="round" type="submit" aria-label="Suchen">${icon('search')}</ion-button></form><div data-body></div>`);
        bindEnter($('[data-s]', el));
        const body = $('[data-body]', el);
        const load = async () => {
            loading(body, 2);
            try {
                const d = await api('/team/servers?q=' + encodeURIComponent(String(fv($('[data-s]', el), 'q')).trim()));
                body.innerHTML = d.items.length ? `<ion-list lines="full" class="card tight">${d.items.map((s) => `<ion-item button class="row" data-sv="${s.id}"><span class="ri" style="color:${s.paused ? 'var(--err)' : s.state === 'running' ? 'var(--ok)' : 'var(--muted)'}">${icon('server')}</span><span class="rb"><span class="rt">${esc(s.name)}</span><span class="rs">${esc(s.user || '?')} · ${esc(s.game || '')} · ${esc(s.node || '')}${s.paused ? ' · pausiert' : ''}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item>`).join('')}</ion-list>` : `<div class="empty">${icon('search')}<div>Nichts gefunden.</div></div>`;
                $$('[data-sv]', body).forEach((b) => b.addEventListener('click', () => {
                    const s = d.items.find((x) => x.id === b.dataset.sv);
                    sheet(`<h3>${esc(s.name)}</h3><p>${esc(s.user || '')}</p>${['start', 'restart', 'stop', 'kill'].map((g) => `<ion-button class="btn ${g === 'kill' ? 'danger' : g === 'start' ? '' : 'ghost'}" data-g="${g}">${{ start: 'Starten', restart: 'Neustarten', stop: 'Stoppen', kill: 'Hart stoppen' }[g]}</ion-button>`).join('')}`, (sh, close) => {
                        $$('[data-g]', sh).forEach((x) => x.addEventListener('click', async () => { close(); try { toast((await api(`/team/servers/${s.id}/power`, { method: 'POST', body: { signal: x.dataset.g } })).message); haptic(); } catch (e) { toast(e.message, true); } }));
                    });
                }));
            } catch (e) { failed(body, e, load); }
        };
        $('[data-s]', el).addEventListener('submit', (e) => { e.preventDefault(); load(); });
        load();
    }

    /* ---------- Konto ---------- */
    const avatarHtml = (u, size = 44) => `<span class="srv-icon" style="width:${size}px;height:${size}px;border-radius:50%;font:700 ${Math.round(size / 2.6)}px/1 Archivo,sans-serif;overflow:hidden">${u.avatar ? `<img src="${esc(u.avatar)}" alt="" style="width:100%;height:100%;object-fit:cover">` : esc(u.initials || '?')}</span>`;
    const navRow = (attr, ic, title, sub, cls = '') => `<ion-item button class="row ${cls}" ${attr}><span class="ri">${icon(ic)}</span><span class="rb"><span class="rt">${title}</span>${sub ? `<span class="rs">${sub}</span>` : ''}</span><span class="chev">${icon('chevron-right')}</span></ion-item>`;

    async function accountScreen(el) {
        el.innerHTML = hdr() + page(`${refresher}<h1 class="title">Konto</h1><p class="subtitle">&nbsp;</p><div data-body></div>`);
        bindRefresher(el);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/me'); me = d.user; } catch (e) { return failed(body, e, refresh); }
        const u = d.user;
        $('.subtitle', el).textContent = u.email;
        body.innerHTML = `<ion-list lines="full" class="card tight"><ion-item button class="row" data-go="profile">${avatarHtml(u)}
                <span class="rb"><span class="rt">${esc(u.name)}</span><span class="rs">Kunde seit ${new Date(u.created_at).toLocaleDateString('de-AT', { month: 'long', year: 'numeric' })}</span></span><span class="chev">${icon('chevron-right')}</span></ion-item></ion-list>
            ${['admin', 'support'].includes(u.role) ? `<ion-list lines="full" class="card tight">${navRow('data-go="team"', 'shield-check', 'Team-Modus', 'Tickets, Nodes, Server')}</ion-list>` : ''}
            <ion-list lines="full" class="card tight">
                ${navRow('data-go="notes"', 'bell', 'Mitteilungen', d.unread ? `${d.unread} ungelesen` : 'Alles gelesen')}
                ${navRow('data-push', 'send', desktop ? 'Windows-Benachrichtigungen' : 'Push-Mitteilungen', pushState())}
                ${navRow('data-alerts', 'alert-triangle', 'Server-Warnungen', d.server_alerts ? 'An: bei Absturz, vollem Speicher, Backup-Fehler' : 'Aus')}
                ${analytics.available() ? navRow('data-stats', 'bar-chart', 'Nutzungsstatistik', analytics.on ? 'An: anonym, ohne Werbung' : 'Aus') : ''}
            </ion-list>
            <ion-list lines="full" class="card tight">
                ${navRow('data-go="profile"', 'user', 'Profil', 'Name, E-Mail, Bild')}
                ${navRow('data-go="address"', 'receipt', 'Rechnungsadresse', 'Steht auf deinen Rechnungen')}
                ${navRow('data-go="wallet"', 'credit-card', 'Guthaben', 'Aufladen, Gutscheine, Freunde einladen')}
                ${navRow('data-go="security"', u.two_factor ? 'shield-check' : 'shield', 'Sicherheit', u.two_factor ? 'Zwei-Faktor aktiv' : 'Zwei-Faktor ist aus')}
                ${navRow('data-go="tokens"', 'code', 'API-Zugänge & Geräte', 'Wer auf dein Konto zugreift')}
            </ion-list>
            <ion-list lines="full" class="card tight">
                ${navRow('data-go="help"', 'file-text', 'Hilfe-Center', 'Anleitungen und häufige Fragen')}
                ${navRow('data-go="news"', 'newspaper', 'Neuigkeiten', 'Was sich zuletzt geändert hat')}
                ${navRow('data-go="ideas"', 'star', 'Ideen & Wünsche', 'Funktionen vorschlagen und voten')}
                ${navRow('data-web="/server-liste"', 'globe', 'Serverliste', 'Server unserer Kunden')}
                ${navRow('data-web="/legal/terms"', 'file-text', 'AGB')}
                ${navRow('data-web="/legal/privacy"', 'lock', 'Datenschutz')}
                ${navRow('data-web="/legal/imprint"', 'info', 'Impressum')}
            </ion-list>
            <ion-list lines="full" class="card tight"><ion-item button class="row danger" data-out><span class="ri">${icon('log-out')}</span><span class="rb"><span class="rt">Abmelden</span></span></ion-item></ion-list>
            <p class="muted small center">Your Hoster App ${VERSION}</p>`;
        const screens = { notes: notificationsScreen, profile: profileScreen, address: addressScreen, security: securityScreen, tokens: tokensScreen, help: helpScreen, news: changelogScreen, ideas: ideasScreen, wallet: walletScreen, team: teamScreen };
        $$('[data-go]', body).forEach((b) => b.addEventListener('click', () => push(screens[b.dataset.go])));
        $('[data-push]', body).addEventListener('click', () => (desktop ? setupPush(true).then(refresh) : push(pushScreen)));
        $('[data-alerts]', body).addEventListener('click', async () => {
            try { const r = await api('/alerts', { method: 'PUT', body: { server_alerts: !d.server_alerts } }); toast(r.message); haptic(); refresh(); } catch (e) { toast(e.message, true); }
        });
        $('[data-stats]', body)?.addEventListener('click', () => sheet(`<h3>Nutzungsstatistik</h3>
            <p>Mit deiner Zustimmung zählt die App anonym über Google Firebase Analytics, welche Bereiche benutzt werden, dazu App-Version und Gerätetyp. Das hilft uns, die App zu verbessern.</p>
            <p class="small muted">Keine Werbung, keine Werbe-ID, keine Inhalte deiner Server. Beim Ausschalten werden die gesammelten Daten auf diesem Gerät zurückgesetzt. Mehr in der Datenschutzerklärung.</p>
            <ion-list lines="none" class="card tight"><ion-item class="row check"><span class="rb"><span class="rt">Anonym mitzählen</span><span class="rs">${analytics.on ? 'Ist an' : 'Ist aus'}</span></span><ion-toggle slot="end" data-tg ${analytics.on ? 'checked' : ''} aria-label="Nutzungsstatistik"></ion-toggle></ion-item></ion-list>
            <div class="btn-row"><ion-button class="btn ghost" data-privacy>Datenschutz</ion-button><ion-button class="btn" data-x>Fertig</ion-button></div>`, (sh, close) => {
            $('[data-tg]', sh).addEventListener('ionChange', async (e) => { await analytics.set(!!e.detail.checked); haptic(); toast(e.detail.checked ? 'Nutzungsstatistik an' : 'Nutzungsstatistik aus, Daten zurückgesetzt'); $('.rs', sh).textContent = e.detail.checked ? 'Ist an' : 'Ist aus'; });
            $('[data-privacy]', sh).addEventListener('click', () => openExternal(WEB + '/legal/privacy'));
            $('[data-x]', sh).addEventListener('click', close);
        }, refresh));
        $$('[data-web]', body).forEach((b) => b.addEventListener('click', () => openExternal(WEB + b.dataset.web)));
        $('[data-out]', body).addEventListener('click', () => ask({ title: 'Abmelden?', text: 'Du kannst dich jederzeit wieder anmelden.', button: 'Abmelden', submit: async () => ({}) }).then((r) => r && signOut()));
    }

    async function profileScreen(el) {
        el.innerHTML = backBtn('Konto') + page(`<h1 class="title" style="margin-top:6px">Profil</h1><p class="subtitle">&nbsp;</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/account'); } catch (e) { return failed(body, e, refresh); }
        $('.subtitle', el).textContent = d.verified ? 'E-Mail bestätigt' : 'E-Mail noch nicht bestätigt';
        body.innerHTML = `<ion-card class="card" style="display:flex;gap:16px;align-items:center">${avatarHtml({ avatar: d.avatar, initials: (d.name || '?').slice(0, 2).toUpperCase() }, 72)}
                <div style="flex:1"><ion-button class="btn ghost" data-pick style="margin:0 0 8px">${icon('plus')}Bild wählen</ion-button><input type="file" accept="image/png,image/jpeg,image/webp" hidden data-file>
                ${d.avatar && !String(d.avatar).startsWith('http') ? `<ion-button class="btn ghost" style="margin:0;color:var(--err)" data-rmpic>Bild entfernen</ion-button>` : ''}</div></ion-card>
            ${d.verified ? '' : `<ion-card class="card"><ion-item lines="none" class="row warn"><span class="ri">${icon('mail')}</span><span class="rb"><span class="rt" style="color:var(--text)">Bitte bestätige deine E-Mail-Adresse</span><span class="rs">Ohne Bestätigung kannst du nichts bestellen.</span></span></ion-item><ion-button class="btn ghost" data-verify>Link nochmal senden</ion-button></ion-card>`}
            <form data-f novalidate class="card">
                <div class="field"><span>Benutzername</span><ion-input class="input" name="name" value="${esc(d.name)}" autocapitalize="none" maxlength="32" fill="solid"></ion-input></div>
                <div class="field"><span>E-Mail</span><ion-input maxlength="190" class="input" name="email" type="email" value="${esc(d.email)}" autocapitalize="none" fill="solid"></ion-input></div>
                <ion-item lines="none" class="row check"><span class="rb"><span class="rt">Neuigkeiten per E-Mail</span><span class="rs">Wenn es neue Funktionen gibt</span></span><ion-checkbox name="changelog_mails" slot="end" ${d.changelog_mails ? 'checked' : ''}></ion-checkbox></ion-item>
                <ion-item lines="none" class="row check"><span class="rb"><span class="rt">Newsletter</span><span class="rs">Angebote und News, höchstens ein paar Mal im Jahr</span></span><ion-checkbox name="newsletter" slot="end" ${d.newsletter ? 'checked' : ''}></ion-checkbox></ion-item>
                <div class="error-text" data-err></div><ion-button class="btn" type="submit" expand="block">Speichern</ion-button></form>
            ${d.discord ? `<ion-list lines="none" class="card tight" style="margin-top:14px"><ion-item class="row"><span class="ri">${icon('message-square')}</span><span class="rb"><span class="rt">Discord verknüpft</span><span class="rs">${esc(d.discord)}</span></span></ion-item></ion-list>` : ''}
            ${d.can_delete ? `<ion-list lines="none" class="card tight" style="margin-top:14px"><ion-item button class="row danger" data-del><span class="ri">${icon('circle-x')}</span><span class="rb"><span class="rt">Konto löschen</span><span class="rs">Geht erst, wenn alle Abos beendet sind</span></span></ion-item></ion-list>` : ''}`;
        bindEnter($('[data-f]', body));
        $('[data-pick]', body)?.addEventListener('click', () => $('[data-file]', body)?.click());
        $('[data-f]', body).addEventListener('submit', once(async (e) => {
            e.preventDefault();
            const f = e.target, v = { name: String(fv(f, 'name')).trim(), email: String(fv(f, 'email')).trim(), changelog_mails: fc(f, 'changelog_mails'), newsletter: fc(f, 'newsletter') };
            const err = $('[data-err]', f);
            err.textContent = '';
            const send = async (extra = {}) => api('/account', { method: 'PUT', body: { ...v, ...extra } });
            try {
                if (v.email.toLowerCase() !== d.email.toLowerCase()) {
                    const r = await ask({ title: 'E-Mail ändern', text: 'Bestätige mit deinem Passwort. Danach schicken wir dir einen Bestätigungslink.', fields: [['current_password', 'Passwort', 'password']], button: 'Ändern',
                        submit: (x) => send(x) });
                    if (r) refresh();
                } else { const r = await send(); toast(r.message); refresh(); }
            } catch (ex) { err.textContent = ex.message; }
        }));
        $('[data-file]', body).addEventListener('change', async (e) => {
            const file = e.target.files[0];
            if (!file) return;
            const fd = new FormData();
            fd.append('avatar', file);
            try { const r = await apiForm('/account/avatar', fd); toast(r.message); refresh(); } catch (ex) { toast(ex.message, true); }
        });
        $('[data-rmpic]', body)?.addEventListener('click', async () => { try { const r = await api('/account/avatar', { method: 'POST', body: { remove: true } }); toast(r.message); refresh(); } catch (ex) { toast(ex.message, true); } });
        $('[data-verify]', body)?.addEventListener('click', (e) => busy(e.currentTarget, async () => { try { toast((await api('/account/verify', { method: 'POST', body: {} })).message); } catch (ex) { toast(ex.message, true); } }));
        $('[data-del]', body)?.addEventListener('click', () => ask({ title: 'Konto endgültig löschen?', text: `Dein Konto und alle Daten werden gelöscht. Rechnungen bleiben für die Buchhaltung. Tippe zur Bestätigung deinen Benutzernamen „${d.name}“.`, danger: true,
            fields: [['confirm', 'Benutzername', 'text'], ['current_password', 'Passwort', 'password']], button: 'Konto löschen',
            submit: (v) => api('/account/delete', { method: 'POST', body: v }) }).then(async (r) => { if (r) { token = null; me = null; await store.del('token'); try { await P.WidgetBridge?.clear(); } catch {} loginScreen(); toast(r.message || 'Konto gelöscht'); } }));
    }

    async function addressScreen(el) {
        el.innerHTML = backBtn('Konto') + page(`<h1 class="title" style="margin-top:6px">Rechnungsadresse</h1><p class="subtitle">Steht auf deinen Rechnungen.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/account'); } catch (e) { return failed(body, e, refresh); }
        const b = d.billing;
        const MAX = { billing_name: 120, billing_company: 120, billing_street: 160, billing_zip: 16, billing_city: 120, vat_id: 32 };
        const f = (n, l, extra = '') => `<div class="field"><span>${l}</span><ion-input class="input" name="${n}" value="${esc(b[n] || '')}" maxlength="${MAX[n] || 120}" fill="solid" ${extra}></ion-input></div>`;
        body.innerHTML = `<form novalidate class="card">${f('billing_name', 'Name')}${f('billing_company', 'Firma (optional)')}${f('billing_street', 'Straße und Hausnummer')}
            <div class="split" style="margin:0">${f('billing_zip', 'PLZ', 'inputmode="numeric"')}${f('billing_city', 'Ort')}</div>
            <div class="field"><span>Land</span><ion-select class="input-sel" name="billing_country" value="${esc(b.billing_country || '')}">${Object.entries(d.countries).map(([k, v]) => `<ion-select-option value="${k}">${esc(v)}</ion-select-option>`).join('')}</ion-select></div>
            ${f('vat_id', 'UID-Nummer (optional, z. B. ATU12345678)', 'autocapitalize="characters"')}
            <div class="error-text" data-err></div><ion-button class="btn" type="submit" expand="block">Speichern</ion-button></form>`;
        const fm = $('form', body);
        bindEnter(fm);
        fm.addEventListener('submit', once(async (e) => {
            e.preventDefault();
            const v = {};
            ['billing_name', 'billing_company', 'billing_street', 'billing_zip', 'billing_city', 'billing_country', 'vat_id'].forEach((k) => (v[k] = String(fv(fm, k)).trim() || null));
            try { const r = await api('/account/billing', { method: 'PUT', body: v }); toast(r.message); pop(); } catch (ex) { $('[data-err]', fm).textContent = ex.message; }
        }));
    }

    function showCodes(codes) {
        sheet(`<h3>Wiederherstellungscodes</h3><p>Damit kommst du rein, wenn dein Handy weg ist. Jeder Code geht einmal. Speicher sie sicher, sie werden nur jetzt angezeigt.</p>
            <div class="card mono sel" style="columns:2;font-size:15px;line-height:1.9">${codes.map(esc).join('<br>')}</div><ion-button class="btn" data-c>Alle kopieren</ion-button>`, (sh) => {
            $('[data-c]', sh).addEventListener('click', () => copy(codes.join('\n')));
        });
    }

    async function securityScreen(el) {
        el.innerHTML = backBtn('Konto') + page(`<h1 class="title" style="margin-top:6px">Sicherheit</h1><p class="subtitle">Anmeldung und Geräte</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/security'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<ion-list lines="full" class="card tight">
                ${navRow('data-pw', 'key-round', 'Passwort ändern', 'Gilt auch fürs Game-Panel')}
                ${d.two_factor ? navRow('data-codes', 'file-text', 'Neue Wiederherstellungscodes', `${d.recovery_left} übrig`) + navRow('data-2off', 'shield', 'Zwei-Faktor ausschalten', '', 'danger')
                    : navRow('data-2on', 'shield-check', 'Zwei-Faktor einschalten', 'Mit einer Authenticator-App', 'link')}
                ${navRow('data-others', 'log-out', 'Alle anderen Geräte abmelden', 'Browser und andere Handys')}
            </ion-list>
            ${d.passkeys.length ? `<h2 class="section">Passkeys</h2><ion-list lines="full" class="card tight">${d.passkeys.map((p, i) => navRow(`data-pk="${i}"`, 'key-round', esc(p.name), `seit ${esc(p.created)}${p.last_used ? ' · zuletzt ' + esc(p.last_used) : ''}`)).join('')}</ion-list>
                <p class="muted small" style="margin:0 4px 14px">Neue Passkeys legst du im Browser an.</p>` : ''}
            <h2 class="section">Letzte Anmeldungen</h2><ion-list lines="full" class="card tight">${d.events.map((e) => `<ion-item lines="full" class="row ${e.ok ? '' : 'err'}"><span class="ri">${icon(e.ok ? 'circle-check' : 'circle-x')}</span>
                <span class="rb"><span class="rt">${esc(e.device)}</span><span class="rs">${esc(e.date)} · ${esc(e.ip || '')}${e.ok ? '' : ' · fehlgeschlagen'}</span></span></ion-item>`).join('') || '<div class="empty">Noch keine.</div>'}</ion-list>`;
        $('[data-pw]', body).addEventListener('click', () => ask({ title: 'Passwort ändern', text: 'Mindestens 10 Zeichen mit Buchstaben und Zahlen. Andere Geräte werden danach abgemeldet.',
            fields: [['current_password', 'Aktuelles Passwort', 'password'], ['password', 'Neues Passwort', 'password'], ['password_confirmation', 'Neues Passwort wiederholen', 'password']], button: 'Speichern',
            submit: (v) => api('/security/password', { method: 'PUT', body: v }) }));
        $('[data-others]', body).addEventListener('click', () => ask({ title: 'Andere Geräte abmelden?', text: 'Alle Browser und anderen App-Geräte müssen sich neu anmelden. Dieses Gerät bleibt angemeldet.', button: 'Abmelden',
            submit: () => api('/security/logout-others', { method: 'POST', body: {} }) }));
        $('[data-2off]', body)?.addEventListener('click', () => ask({ title: 'Zwei-Faktor ausschalten?', text: 'Dein Konto ist dann nur noch mit dem Passwort geschützt.', danger: true,
            fields: [['current_password', 'Passwort', 'password']], button: 'Ausschalten', submit: (v) => api('/security/two-factor/disable', { method: 'POST', body: v }) }).then((r) => r && refresh()));
        $('[data-codes]', body)?.addEventListener('click', () => ask({ title: 'Neue Wiederherstellungscodes', text: 'Die alten Codes funktionieren danach nicht mehr.',
            fields: [['current_password', 'Passwort', 'password']], button: 'Erstellen', submit: (v) => api('/security/recovery-codes', { method: 'POST', body: v }) }).then((r) => { if (r) { showCodes(r.recovery_codes); refresh(); } }));
        $('[data-2on]', body)?.addEventListener('click', async () => {
            const r = await ask({ title: 'Zwei-Faktor einschalten', text: 'Bestätige zuerst mit deinem Passwort.', fields: [['current_password', 'Passwort', 'password']], button: 'Weiter',
                submit: (v) => api('/security/two-factor', { method: 'POST', body: v }) });
            if (!r) return;
            let qr = '';
            try { const q = qrcode(0, 'M'); q.addData(r.uri); q.make(); qr = q.createSvgTag({ cellSize: 5, margin: 3, scalable: true }); } catch {}
            sheet(`<h3>Mit der Authenticator-App verbinden</h3><p>Scanne den Code (z. B. mit Google Authenticator, Microsoft Authenticator oder 2FAS) oder gib den Schlüssel ein.</p>
                ${qr && desktop ? `<div style="background:#fff;border-radius:16px;padding:10px;width:220px;margin:0 auto 14px">${qr}</div>` : ''}
                ${!desktop ? `<ion-button class="btn ghost" data-open style="margin-top:0">${icon('external-link')}In Authenticator-App öffnen</ion-button>` : ''}
                <ion-button class="btn ghost" data-copy>${icon('copy')}Schlüssel kopieren</ion-button><div class="mono sel center small" style="margin:8px 0 14px;color:var(--muted)">${esc(r.secret.replace(/(.{4})/g, '$1 '))}</div>
                <form novalidate><div class="field"><span>6-stelliger Code aus der App</span><ion-input class="input mono" name="code" inputmode="numeric" maxlength="8" autocomplete="one-time-code" fill="solid"></ion-input></div><div class="error-text" data-err></div>
                <ion-button class="btn" type="submit" expand="block">Einschalten</ion-button></form>`, (sh, close) => {
                $('[data-open]', sh)?.addEventListener('click', () => { location.href = r.uri; });
                $('[data-copy]', sh).addEventListener('click', () => copy(r.secret));
                const sf = $('form', sh);
                bindEnter(sf);
                sf.addEventListener('submit', once(async (e) => {
                    e.preventDefault();
                    try { const x = await api('/security/two-factor/confirm', { method: 'POST', body: { code: fv(sf, 'code') } }); close(); toast(x.message); showCodes(x.recovery_codes); refresh(); }
                    catch (ex) { $('[data-err]', sh).textContent = ex.message; }
                }));
            });
        });
        $$('[data-pk]', body).forEach((b) => b.addEventListener('click', () => {
            const p = d.passkeys[b.dataset.pk];
            sheet(`<h3>${esc(p.name)}</h3><p>Passkey seit ${esc(p.created)}</p><ion-button class="btn ghost" data-rn>Umbenennen</ion-button><ion-button class="btn danger" data-rm>Entfernen</ion-button>`, (sh, close) => {
                $('[data-rn]', sh).addEventListener('click', () => { close(); ask({ title: 'Passkey umbenennen', fields: [['name', 'Name', 'text', p.name]], button: 'Speichern',
                    submit: (v) => api(`/security/passkeys/${p.id}`, { method: 'PATCH', body: v }) }).then((r) => r && refresh()); });
                $('[data-rm]', sh).addEventListener('click', () => { close(); ask({ title: 'Passkey entfernen?', danger: true, fields: [['current_password', 'Passwort', 'password']], button: 'Entfernen',
                    submit: (v) => api(`/security/passkeys/${p.id}/delete`, { method: 'POST', body: v }) }).then((r) => r && refresh()); });
            });
        }));
    }

    async function tokensScreen(el) {
        el.innerHTML = backBtn('Konto') + page(`<h1 class="title" style="margin-top:6px">API & Geräte</h1><p class="subtitle">Apps und Skripte mit Zugriff auf dein Konto</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/tokens'); } catch (e) { return failed(body, e, refresh); }
        const abil = { read: 'lesen', power: 'starten/stoppen', backups: 'Backups', app: 'App' };
        body.innerHTML = `<ion-button class="btn" data-new style="margin:0 0 14px">${icon('plus')}API-Token erstellen</ion-button>`
            + (d.tokens.length ? `<ion-list lines="full" class="card tight">${d.tokens.map((t, i) => `<ion-item button class="row" data-t="${i}"><span class="ri">${icon(t.app ? 'server' : 'code')}</span>
                <span class="rb"><span class="rt">${esc(t.name)}${t.current ? ' · dieses Gerät' : ''}</span><span class="rs">…${esc(t.hint)} · ${esc((t.abilities || []).map((a) => abil[a] || a).join(', '))}</span>
                <span class="rs">${t.last_used ? 'zuletzt ' + esc(t.last_used) : 'noch nie benutzt'}${t.expires ? ' · läuft ab ' + esc(t.expires) : ''}</span></span>${t.current ? '' : `<span class="chev">${icon('circle-x')}</span>`}</ion-item>`).join('')}</ion-list>`
            : `<div class="empty">${icon('code')}<div>Keine Zugänge.</div></div>`)
            + `<p class="muted small" style="margin:0 4px">Mit API-Tokens steuerst du deine Server aus eigenen Skripten: <span class="mono">${esc(WEB)}/api/v1</span></p>`;
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'API-Token erstellen',
            fields: [['name', 'Name, z. B. „Discord-Bot“', 'text'], ['abilities', 'Darf zusätzlich zum Lesen', 'checks', [], { power: 'Server starten, stoppen, neu starten', backups: 'Backups erstellen' }],
                ['expires', 'Gültig', 'select', '90', { 30: '30 Tage', 90: '90 Tage', 365: '1 Jahr', never: 'Unbegrenzt' }], ['current_password', 'Dein Passwort', 'password']], button: 'Erstellen',
            submit: (v) => api('/tokens', { method: 'POST', body: v }) }).then((r) => {
            if (!r) return;
            refresh();
            sheet(`<h3>Dein neuer Token</h3><p>Kopier ihn jetzt, er wird nicht noch einmal angezeigt.</p><div class="card mono sel" style="overflow-wrap:anywhere;font-size:14px">${esc(r.token)}</div><ion-button class="btn" data-c>${icon('copy')}Kopieren</ion-button>`,
                (sh) => $('[data-c]', sh).addEventListener('click', () => copy(r.token)));
        }));
        $$('[data-t]', body).forEach((b) => b.addEventListener('click', () => {
            const t = d.tokens[b.dataset.t];
            if (t.current) return toast('Das ist dieses Gerät. Zum Abmelden: Konto → Abmelden.');
            ask({ title: `„${t.name}“ entfernen?`, text: t.app ? 'Das Gerät wird abgemeldet.' : 'Skripte mit diesem Token funktionieren sofort nicht mehr.', danger: true, button: 'Entfernen',
                submit: () => api(`/tokens/${t.id}`, { method: 'DELETE' }) }).then((r) => r && refresh());
        }));
    }

    async function helpScreen(el, q = '') {
        el.innerHTML = backBtn() + page(`<h1 class="title" style="margin-top:6px">Hilfe-Center</h1><p class="subtitle">Anleitungen und häufige Fragen</p>
            <form class="composer" data-s style="margin-bottom:14px"><ion-input maxlength="60" class="input" name="q" placeholder="Wobei brauchst du Hilfe?" value="${esc(q)}" fill="solid" enterkeyhint="search"></ion-input><ion-button class="round" type="submit" aria-label="Suchen">${icon('chevron-right')}</ion-button></form><div data-body></div>`);
        bindEnter($('[data-s]', el));
        $('[data-s]', el).addEventListener('submit', (e) => { e.preventDefault(); const top = stack[stack.length - 1]; top.args = [String(fv(e.target, 'q')).trim()]; refresh(); });
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/help' + (q ? '?q=' + encodeURIComponent(q) : '')); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.groups.length ? d.groups.map((g) => `<h2 class="section">${esc(g.category)}</h2><ion-list lines="full" class="card tight">${g.articles.map((a) => navRow(`data-a="${a.id}"`, 'file-text', esc(a.title), esc(a.excerpt || ''))).join('')}</ion-list>`).join('')
            : `<div class="empty">${icon('file-text')}<div>Nichts gefunden. Schreib uns einfach ein Ticket.</div><ion-button class="btn ghost" data-ticket>Ticket erstellen</ion-button></div>`;
        $$('[data-a]', body).forEach((b) => b.addEventListener('click', () => push(articleScreen, Number(b.dataset.a))));
        $('[data-ticket]', body)?.addEventListener('click', () => push(newTicketScreen, null));
    }

    async function articleScreen(el, id) {
        el.innerHTML = backBtn('Hilfe') + page('<div data-body></div>');
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/help/' + id); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<h1 class="title" style="margin-top:6px;font-size:28px">${esc(d.title)}</h1>${d.excerpt ? `<p class="subtitle">${esc(d.excerpt)}</p>` : ''}<ion-card class="card prose sel">${d.html}</ion-card>
            <p class="muted center">Noch Fragen?</p><ion-button class="btn ghost" data-ticket>Ticket erstellen</ion-button>`;
        $$('.prose a', body).forEach((a) => a.addEventListener('click', (e) => { e.preventDefault(); openLink(a.href); }));
        $('[data-ticket]', body).addEventListener('click', () => push(newTicketScreen, null));
    }

    async function changelogScreen(el) {
        el.innerHTML = backBtn() + page(`<h1 class="title" style="margin-top:6px">Neuigkeiten</h1><p class="subtitle">Was sich bei Your Hoster geändert hat</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/changelog'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.entries.map((e) => `<ion-card class="card"><div class="muted small">${e.version ? 'Version ' + esc(e.version) + ' · ' : ''}${esc(e.date)}</div><div class="mid" style="margin:4px 0 8px">${esc(e.title)}</div><div class="prose sel">${e.html}</div></ion-card>`).join('')
            || `<div class="empty">${icon('newspaper')}<div>Noch keine Einträge.</div></div>`;
        $$('.prose a', body).forEach((a) => a.addEventListener('click', (e) => { e.preventDefault(); openExternal(a.href); }));
    }

    /* ---------- Bestellen ---------- */
    const specs = (p) => [p.memory ? `${(p.memory / 1024).toLocaleString('de-AT', { maximumFractionDigits: 1 })} GB RAM` : null, p.cpu ? `${p.cpu / 100} vCores` : null,
        p.disk ? `${Math.round(p.disk / 1024)} GB Speicher` : null, `${p.backups} Backups`, `${p.databases} Datenbanken`].filter(Boolean);

    async function shopScreen(el) {
        el.innerHTML = backBtn() + page(`<h1 class="title" style="margin-top:6px">Server bestellen</h1><p class="subtitle">Monatlich, jederzeit kündbar. Mit PayPal oder Guthaben.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/shop'); } catch (e) { return failed(body, e, refresh); }
        const block = d.blockers.length ? `<ion-card class="card"><ion-item lines="none" class="row warn"><span class="ri">${icon('alert-triangle')}</span><span class="rb"><span class="rt" style="color:var(--text)">Vor der ersten Bestellung</span>
            <span class="rs" style="white-space:normal">${d.blockers.includes('verify') ? 'Bestätige deine E-Mail-Adresse. ' : ''}${d.blockers.includes('billing') ? 'Trag deine Rechnungsadresse ein.' : ''}</span></span></ion-item>
            ${d.blockers.includes('billing') ? `<ion-button class="btn ghost" data-addr>Rechnungsadresse eintragen</ion-button>` : ''}${d.blockers.includes('verify') ? `<ion-button class="btn ghost" data-verify>Bestätigungslink senden</ion-button>` : ''}</ion-card>` : '';
        const testCard = d.test && !d.blockers.length ? `<ion-card class="card" style="box-shadow:inset 0 0 0 2px var(--ok)"><div class="mid">Erst testen: ${d.test.hours} Stunden gratis</div>
            <div class="muted" style="margin:6px 0 12px">Ein ${esc(d.test.name)}-Server ohne Bezahlung. Danach mit Guthaben behalten oder einfach auslaufen lassen.</div><ion-button class="btn" data-test>${icon('rocket')}Testserver starten</ion-button></ion-card>` : '';
        body.innerHTML = block + testCard + (d.plans.length ? d.plans.map((p) => `<ion-card class="card" ${p.featured ? 'style="box-shadow:inset 0 0 0 2px var(--accent)"' : ''}>
                <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:10px"><div><div class="mid">${esc(p.name)}</div>${p.description ? `<div class="muted">${esc(p.description)}</div>` : ''}</div>${p.featured ? '<ion-badge color="primary">Beliebt</ion-badge>' : ''}</div>
                <div style="margin:12px 0 6px"><span class="big" style="font-size:34px">${esc(p.price)}</span>${p.free ? '' : '<span class="muted"> / Monat</span>'}</div>
                ${p.offer ? `<ion-badge color="success" style="margin-bottom:8px">${esc(p.offer)}${p.first ? ' · erster Monat ' + esc(p.first) : ''}</ion-badge>` : ''}
                <div class="muted" style="line-height:1.8">${specs(p).map(esc).join(' · ')}</div>
                ${p.yearly ? `<div class="muted small" style="margin-top:6px">oder ${esc(p.yearly)} im Jahr mit Guthaben (−${d.yearly_discount} %)</div>` : ''}
                <ion-button class="btn" data-p="${p.id}" ${d.blockers.length || (p.free && d.free_left < 1) || (!p.free && !p.paypal && !p.credit) ? 'disabled' : ''}>${p.free && d.free_left < 1 ? 'Gratis-Server schon vergeben' : 'Auswählen'}</ion-button></ion-card>`).join('')
            : `<div class="empty">${icon('rocket')}<div>Gerade gibt es keine Pakete. Schau später nochmal vorbei.</div></div>`);
        $$('[data-p]', body).forEach((b) => b.addEventListener('click', () => push(planScreen, Number(b.dataset.p))));
        $('[data-test]', body)?.addEventListener('click', () => push(planScreen, d.test.plan, true));
        $('[data-addr]', body)?.addEventListener('click', () => push(addressScreen));
        $('[data-verify]', body)?.addEventListener('click', async () => { try { toast((await api('/account/verify', { method: 'POST', body: {} })).message); } catch (ex) { toast(ex.message, true); } });
    }

    async function planScreen(el, planId, test = false) {
        el.innerHTML = backBtn('Pakete') + page('<div data-body></div>');
        const body = $('[data-body]', el);
        loading(body, 3);
        let d, shop;
        try { [d, shop] = await Promise.all([api('/shop/' + planId + (test ? '?test=1' : '')), api('/shop')]); } catch (e) { return failed(body, e, refresh); }
        const p = d.plan;
        if (!d.locations.length) {
            body.innerHTML = `<h1 class="title" style="margin-top:6px">${esc(p.name)}</h1><div class="empty">${icon('server')}<div>Gerade ist an keinem Standort Platz für dieses Paket. Bitte melde dich beim Support.</div></div>`;
            return;
        }
        body.innerHTML = `<h1 class="title" style="margin-top:6px">${esc(p.name)}</h1><p class="subtitle">${esc(p.price)}${p.free ? '' : ' pro Monat'} · ${specs(p).slice(0, 3).map(esc).join(' · ')}</p>
            <form novalidate data-f class="card">
            <div class="field"><span>Name deines Servers</span><ion-input class="input" name="server_name" maxlength="60" placeholder="z. B. Survival mit Freunden" fill="solid"></ion-input></div>
            <div class="field"><span>Spiel</span><ion-select class="input-sel" name="egg_id" value="${esc(String(d.games[0]?.id ?? ''))}">${d.games.map((g) => `<ion-select-option value="${g.id}">${esc(g.name)}</ion-select-option>`).join('')}</ion-select></div>
            <div data-vars></div>
            ${d.locations.length > 1 ? `<div class="field"><span>Standort</span><ion-select class="input-sel" name="node_id" value="${esc(String(d.locations[0].id))}">${d.locations.map((l) => `<ion-select-option value="${l.id}">${esc(l.name)}</ion-select-option>`).join('')}</ion-select></div>` : `<input type="hidden" name="node_id" value="${d.locations[0].id}">`}
            ${!p.free && !test && p.credit ? `<div class="field"><span>Bezahlen mit · dein Guthaben: ${esc(shop.balance)}</span><ion-select class="input-sel" name="pay">
                ${p.paypal ? '<ion-select-option value="paypal">PayPal, monatlich</ion-select-option>' : ''}<ion-select-option value="credit_month">Guthaben, monatlich (${esc(p.price)})</ion-select-option>${p.yearly ? `<ion-select-option value="credit_year">Guthaben, jährlich (${esc(p.yearly)}, −${shop.yearly_discount} %)</ion-select-option>` : ''}</ion-select></div>` : ''}
            ${p.free || test ? '' : `<div class="field" data-coupon-f><span>Gutscheincode (optional)</span><div class="composer"><ion-input maxlength="40" class="input" name="coupon" autocapitalize="characters" autocomplete="off" fill="solid"></ion-input><ion-button class="round" type="button" data-check aria-label="Prüfen">${icon('check')}</ion-button></div></div><div class="muted small" data-cmsg style="margin:-4px 4px 12px"></div>`}
            <ion-card class="card" style="margin-top:4px"><div class="card-label">Erster Monat</div><div class="mid" data-first>${esc(p.first || p.price)}</div><div class="muted small" data-monthly>${p.free ? 'Kostenlos' : 'danach ' + esc(p.price) + ' pro Monat'}</div></ion-card>
            ${shop.terms ? `<ion-item lines="none" class="row check"><span class="rb"><span class="rt" style="font-size:15px">Ich akzeptiere die <a href="#" data-terms>AGB</a></span></span><ion-checkbox name="terms" slot="end"></ion-checkbox></ion-item>` : ''}
            <div class="error-text" data-err></div>
            <ion-button class="btn" type="submit" expand="block" data-go-btn>${test ? 'Testserver starten' : p.free ? 'Gratis-Server erstellen' : 'Weiter zu PayPal'}</ion-button></form>`;
        if (test) { $('[data-first]', body).textContent = 'Gratis'; $('[data-monthly]', body).textContent = 'Endet nach der Testzeit von selbst'; }
        const f = $('[data-f]', body);
        bindEnter(f);
        const eggSel = fel(f, 'egg_id');
        const renderVars = () => {
            const g = d.games.find((x) => String(x.id) === String(fv(f, 'egg_id')));
            $('[data-vars]', f).innerHTML = (g?.variables || []).map((v) => {
                const m = (v.rules || []).join('|').match(/in:([^|]+)/);
                const input = m ? `<ion-select class="input-sel" name="env.${esc(v.env)}" value="${esc(v.default)}">${m[1].split(',').map((o) => `<ion-select-option value="${esc(o)}">${esc(o)}</ion-select-option>`).join('')}</ion-select>`
                    : `<ion-input maxlength="500" class="input" name="env.${esc(v.env)}" value="${esc(v.default)}" fill="solid"></ion-input>`;
                return `<div class="field"><span>${esc(v.name)}${v.description ? ` <span class="small">· ${esc(v.description)}</span>` : ''}</span>${input}</div>`;
            }).join('');
        };
        renderVars();
        eggSel?.addEventListener('ionChange', renderVars);
        const payEl = fel(f, 'pay');
        const syncPay = () => {
            if (!payEl) return;
            const credit = payEl.value !== 'paypal';
            $('[data-go-btn]', f).textContent = credit ? 'Mit Guthaben zahlen' : 'Weiter zu PayPal';
            const cf = $('[data-coupon-f]', f); if (cf) cf.hidden = credit;
            $('[data-first]', f).textContent = payEl.value === 'credit_year' ? p.yearly : (p.first && !credit ? p.first : p.price);
            $('[data-monthly]', f).textContent = payEl.value === 'credit_year' ? 'für 12 Monate, danach automatisch aus dem Guthaben' : credit ? 'pro Monat, automatisch aus dem Guthaben' : 'danach ' + p.price + ' pro Monat';
        };
        payEl?.addEventListener('ionChange', syncPay);
        syncPay();
        $('[data-terms]', f)?.addEventListener('click', (e) => { e.preventDefault(); openExternal(shop.terms); });
        $('[data-check]', f)?.addEventListener('click', async () => {
            const code = String(fv(f, 'coupon')).trim();
            if (!code) return;
            try {
                const r = await api(`/shop/${planId}/coupon?code=${encodeURIComponent(code)}`);
                $('[data-cmsg]', f).textContent = r.message || '';
                $('[data-cmsg]', f).style.color = r.ok ? 'var(--ok)' : 'var(--err)';
                if (r.ok) { $('[data-first]', f).textContent = r.first; $('[data-monthly]', f).textContent = 'danach ' + r.monthly + ' pro Monat'; }
            } catch (ex) { toast(ex.message, true); }
        });
        f.addEventListener('submit', async (e) => {
            e.preventDefault();
            const v = { server_name: String(fv(f, 'server_name')).trim(), egg_id: Number(fv(f, 'egg_id')), node_id: Number(fv(f, 'node_id')) || null, coupon: payEl && payEl.value !== 'paypal' ? null : (String(fv(f, 'coupon')).trim() || null), terms: fc(f, 'terms') || !fel(f, 'terms'), env: {} };
            if (payEl) v.pay = payEl.value;
            if (test) v.test = 1;
            $$('[name^="env."]', f).forEach((i) => (v.env[i.name.slice(4)] = i.value));
            const btn = f.querySelector('[type=submit]');
            btn.disabled = true;
            $('[data-err]', f).textContent = '';
            try {
                const r = await api('/shop/' + planId, { method: 'POST', body: v });
                if (r.pay) {
                    await openExternal(r.url);
                    stack.splice(0).forEach((x) => x.el.remove());
                    await showTab('billing');
                    sheet(`<h3>Bezahlung bei PayPal</h3><p>Schließ die Zahlung im Browser ab. Danach wird dein Server automatisch eingerichtet, das dauert etwa eine Minute.</p><ion-button class="btn" data-ok>Fertig, Status prüfen</ion-button><ion-button class="btn ghost" data-again>PayPal nochmal öffnen</ion-button>`, (sh, close) => {
                        $('[data-ok]', sh).addEventListener('click', () => { close(); showTab('services'); });
                        $('[data-again]', sh).addEventListener('click', () => openExternal(r.url));
                    });
                } else {
                    toast(r.message);
                    stack.splice(0).forEach((x) => x.el.remove());
                    showTab('services');
                }
            } catch (ex) { $('[data-err]', f).textContent = ex.message; btn.disabled = false; }
        });
    }

    async function changePlanScreen(el, subId) {
        el.innerHTML = backBtn('Finanzen') + page(`<h1 class="title" style="margin-top:6px">Paket wechseln</h1><p class="subtitle">&nbsp;</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/billing/${subId}/change`); } catch (e) { return failed(body, e, refresh); }
        $('.subtitle', el).textContent = 'Aktuell: ' + (d.current || '');
        body.innerHTML = d.plans.length ? d.plans.map((p) => `<ion-card class="card"><div class="mid">${esc(p.name)}</div><div style="margin:6px 0"><b>${esc(p.price)}</b>${p.free ? '' : ' / Monat'}</div>
            <div class="muted">${specs(p).map(esc).join(' · ')}</div><ion-button class="btn" data-p="${p.id}">Wechseln</ion-button></ion-card>`).join('')
            : `<div class="empty">${icon('layers')}<div>Für dieses Spiel gibt es gerade kein anderes Paket.</div></div>`;
        $$('[data-p]', body).forEach((b) => b.addEventListener('click', () => {
            const p = d.plans.find((x) => String(x.id) === b.dataset.p);
            ask({ title: `Zu „${p.name}“ wechseln?`, text: p.free ? 'Die neuen Werte gelten sofort.' : 'PayPal fragt dich nach der Bestätigung des neuen Betrags. Die neuen Werte gelten, sobald PayPal bestätigt.', button: 'Wechseln',
                submit: () => api(`/billing/${subId}/change`, { method: 'POST', body: { plan_id: p.id } }) }).then(async (r) => {
                if (!r) return;
                if (r.url) { await openExternal(r.url); toast('Bestätige den Wechsel bei PayPal.'); }
                pop();
            });
        }));
    }


    /** Push settings: switch on, see what works, send a test */
    async function pushScreen(el) {
        el.innerHTML = backBtn('Konto') + page(`<h1 class="title" style="margin-top:6px">Push-Mitteilungen</h1><p class="subtitle">Bei Server-Absturz, neuen Ticket-Antworten, Zahlungen und mehr.</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 2);
        await setupPush(false);
        let st = { android: false, ios: false, web: false, devices: 0 };
        try { st = await api('/push/status'); } catch {}
        const serverReady = platform === 'android' ? st.android : platform === 'ios' ? st.ios : false;
        const appReady = native && (platform !== 'android' || window.YH_FCM);
        const line = (ok, title, sub) => `<ion-item class="row"><span class="ri" style="color:${ok ? 'var(--ok)' : 'var(--muted)'}">${icon(ok ? 'check' : 'x')}</span><span class="rb"><span class="rt">${title}</span>${sub ? `<span class="rs">${sub}</span>` : ''}</span></ion-item>`;
        const iosHint = platform === 'ios' && !serverReady
            ? `<div class="card note">Auf dem iPhone funktionieren Push-Mitteilungen am einfachsten über die Web-App: yourhoster.at in Safari öffnen → Teilen → „Zum Home-Bildschirm“, dort anmelden und unter Konto → Push-Mitteilungen einschalten.</div>` : '';
        body.innerHTML = `
            <ion-list lines="full" class="card tight">
                <ion-item class="row"><span class="ri">${icon('bell')}</span><span class="rb"><span class="rt">Push-Mitteilungen</span><span class="rs">${esc(pushState())}</span></span>
                    <ion-toggle slot="end" data-toggle ${pushStatus === 'on' ? 'checked' : ''} ${appReady ? '' : 'disabled'} aria-label="Push-Mitteilungen"></ion-toggle></ion-item>
            </ion-list>
            <ion-list lines="full" class="card tight">
                ${line(appReady, 'Diese App kann Push empfangen', appReady ? '' : (platform === 'android' ? 'Diese App-Version wurde ohne Firebase gebaut.' : 'Nur in der installierten App.'))}
                ${line(pushStatus !== 'denied' && pushStatus !== 'unavailable', 'Mitteilungen erlaubt', pushStatus === 'denied' ? 'In den Handy-Einstellungen blockiert' : '')}
                ${line(serverReady, 'Panel ist eingerichtet', serverReady ? '' : 'Muss vom Your-Hoster-Team noch aktiviert werden')}
                ${line(st.devices > 0, 'Geräte mit Push', st.devices === 1 ? '1 Gerät' : `${st.devices || 0} Geräte`)}
            </ion-list>
            ${pushStatus === 'denied' && P.WidgetBridge?.openSettings ? `<ion-button expand="block" class="btn ghost" data-settings>${icon('settings')}&nbsp;Handy-Einstellungen öffnen</ion-button>` : ''}
            ${iosHint}
            <ion-button expand="block" class="btn" data-test>${icon('send')}&nbsp;Test-Mitteilung senden</ion-button>
            <p class="muted small center">Die Test-Mitteilung geht an alle deine Geräte mit Push.</p>`;
        $('[data-toggle]', body)?.addEventListener('ionChange', async (e) => {
            if (e.detail.checked) { await setupPush(true); }
            else { toast('Ausschalten kannst du Mitteilungen in den Handy-Einstellungen → Apps → Your Hoster.'); }
            setTimeout(refresh, 1200);
        });
        $('[data-settings]', body)?.addEventListener('click', async () => { try { await P.WidgetBridge.openSettings(); } catch { toast('Öffne die Einstellungen → Apps → Your Hoster → Mitteilungen.', true); } });
        $('[data-test]', body).addEventListener('click', async (e) => {
            const b = e.currentTarget; b.disabled = true;
            try {
                const r = await api('/push/test', { method: 'POST', body: {} });
                haptic();
                if (r.sent > 0) toast(r.message || 'Gesendet. Kommt in ein paar Sekunden.');
                else { await localNote('Test von Your Hoster', 'So sieht eine Mitteilung aus. Für echte Push-Mitteilungen fehlt noch etwas (siehe oben).'); toast(r.message || 'Kein Gerät mit Push gefunden.', true); }
            } catch (err) { toast(err.message, true); }
            finally { b.disabled = false; }
        });
    }

    /** Shows a notification on this phone right away (foreground pushes, test without push) */
    async function localNote(title, body, url) {
        const LN = P.LocalNotifications;
        if (!native || !LN) { toast(title + (body ? ' · ' + body : '')); return false; }
        try {
            let perm = (await LN.checkPermissions()).display;
            if (perm !== 'granted') perm = (await LN.requestPermissions()).display;
            if (perm !== 'granted') { toast(title); return false; }
            await LN.schedule({ notifications: [{ id: Math.floor(Date.now() % 2147483000), title, body: body || '', channelId: 'panel', extra: url ? { url } : undefined, smallIcon: 'ic_notification' }] });
            return true;
        } catch { toast(title); return false; }
    }

    async function notificationsScreen(el) {
        el.innerHTML = backBtn() + page(`<h1 class="title" style="margin-top:6px">Mitteilungen</h1><p class="subtitle">&nbsp;</p><div data-body></div>`);
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/notifications'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.notifications.length ? `<ion-list lines="full" class="card tight">${d.notifications.map((n, i) => `<ion-item button class="row" data-n="${i}">
            <span class="ri" style="${n.read ? 'color:var(--muted)' : ''}">${icon(window.ICONS[n.icon] ? n.icon : 'bell')}</span>
            <span class="rb"><span class="rt" style="${n.read ? '' : 'font-weight:600'}">${esc(n.title)}</span><span class="rs">${esc(n.body)}</span><span class="rs">${esc(n.date)}</span></span></ion-item>`).join('')}</ion-list>`
            : `<div class="empty">${icon('bell')}<div>Keine Mitteilungen.</div></div>`;
        $$('[data-n]', body).forEach((b) => b.addEventListener('click', () => openLink(d.notifications[b.dataset.n].url)));
        if (d.notifications.some((n) => !n.read)) api('/notifications/read', { method: 'POST', body: {} }).catch(() => {});
    }

    /** Panel links from notifications open the matching app screen. */
    function openLink(url) {
        if (!url) return;
        let path;
        try { const u = new URL(url, WEB); if (u.origin !== new URL(WEB).origin) return openExternal(url); path = u.pathname; } catch { return; }
        let m;
        if ((m = path.match(/^\/tickets\/(\d+)/))) return push(ticketScreen, Number(m[1]));
        if ((m = path.match(/^\/servers\/([0-9a-z]{26})/i))) return push(serverScreen, m[1]);
        if (path.startsWith('/tickets')) return showTab('support');
        if (path.startsWith('/servers')) return showTab('services');
        if (path.startsWith('/billing') || path.startsWith('/checkout')) return showTab('billing');
        if (path.startsWith('/dashboard')) return showTab('overview');
        if (path.startsWith('/security')) return push(securityScreen);
        if (path.startsWith('/account/api')) return push(tokensScreen);
        if (path.startsWith('/account')) return push(profileScreen);
        if (path.startsWith('/order')) return push(shopScreen);
        if (path.startsWith('/changelog')) return push(changelogScreen);
        if (path.startsWith('/ideen')) return push(ideasScreen);
        if (path.startsWith('/guthaben')) return push(walletScreen);
        if (path.startsWith('/hilfe')) return push(helpScreen);
        if (path.startsWith('/admin')) return openPanel(path);
        return openPanel(path);
    }

    /* ---------- push ---------- */
    let pushStatus = 'unknown';
    function pushState() {
        return { on: 'Eingeschaltet', off: 'Antippen zum Einschalten', denied: 'In den Handy-Einstellungen blockiert', unavailable: 'Noch nicht verfügbar', unknown: 'Antippen zum Einschalten' }[pushStatus];
    }

    let pushListeners = false;
    async function setupPush(ask = false) {
        const PN = P.PushNotifications;
        // Android needs Firebase in the build; without it register() would crash the app
        if (desktop) { pushStatus = 'on'; if (ask) toast('Windows-Benachrichtigungen sind an, solange die App läuft (auch im Infobereich).'); return; }
        if (!native || !PN || (platform === 'android' && !window.YH_FCM)) { pushStatus = 'unavailable'; if (ask) toast('Push-Mitteilungen kommen mit dem nächsten App-Update.'); return; }
        try {
            let perm = (await PN.checkPermissions()).receive;
            if (perm !== 'granted' && ask) perm = (await PN.requestPermissions()).receive;
            if (perm === 'denied') { pushStatus = 'denied'; if (ask) toast('Bitte erlaube Mitteilungen in den Handy-Einstellungen.', true); return; }
            if (perm !== 'granted') { pushStatus = 'off'; return; }
            if (!pushListeners) {
                pushListeners = true;
                await PN.addListener('registration', async (t) => {
                    try { await api('/push', { method: 'POST', body: { platform, token: t.value } }); pushStatus = 'on'; if (ask) toast('Push-Mitteilungen sind an'); }
                    catch (e) { pushStatus = 'unavailable'; if (ask) toast(e.message, true); }
                });
                await PN.addListener('registrationError', () => { pushStatus = 'unavailable'; });
                await PN.addListener('pushNotificationActionPerformed', (a) => openLink(a?.notification?.data?.url));
                await PN.addListener('pushNotificationReceived', (n) => { localNote(n.title || 'Neue Mitteilung', n.body || '', n.data?.url); widgetRefresh(); });
                try { await P.LocalNotifications?.addListener('localNotificationActionPerformed', (a) => openLink(a?.notification?.extra?.url)); } catch {}
            }
            if (platform === 'android') {
                try { await PN.createChannel({ id: 'panel', name: 'Panel', description: 'Server, Tickets und Zahlungen', importance: 4, visibility: 1 }); } catch {}
                try { await P.LocalNotifications?.createChannel({ id: 'panel', name: 'Panel', description: 'Server, Tickets und Zahlungen', importance: 4, visibility: 1 }); } catch {}
            }
            await PN.register();
        } catch { pushStatus = 'unavailable'; }
    }

    /* ---------- Windows: badge + notifications while the app runs ---------- */
    let lastUnread = null;
    async function desktopPoll() {
        if (!desktop || !token) return;
        try {
            const d = await api('/me');
            desktop.setUnread(d.unread);
            if (lastUnread !== null && d.unread > lastUnread && 'Notification' in window) {
                const list = (await api('/notifications')).notifications.filter((n) => !n.read).slice(0, d.unread - lastUnread);
                list.reverse().forEach((n) => {
                    const note = new Notification(n.title || 'Your Hoster', { body: n.body || '', silent: false });
                    note.onclick = () => { desktop.focus(); openLink(n.url); };
                });
            }
            lastUnread = d.unread;
        } catch {}
    }
    if (desktop) {
        document.documentElement.classList.add('desktop');
        desktop.onTab((t) => { if (token && TABS.some((x) => x[0] === t)) showTab(t); });
        desktop.onBack(() => pop());
        desktop.onRefresh(() => token && refresh());
        setInterval(desktopPoll, 60000);
        window.addEventListener('focus', () => { if (token) desktopPoll(); });
    }

    /* ---------- start ---------- */
    async function start() {
        await ionReady();
        try { P.SystemBars?.setStyle({ style: 'DARK' }); } catch {}
        try {
            P.App?.addListener('backButton', () => {
                const ov = document.querySelector('ion-modal, ion-alert, ion-toast');
                if (ov) { try { ov.isOpen = false; ov.dismiss?.(); } catch {} return; }
                if (pop()) return;
                if (tab !== 'overview' && token) return showTab('overview');
                P.App.minimizeApp ? P.App.minimizeApp() : P.App.exitApp();
            });
            P.App?.addListener('resume', () => { if (!token) return; widgetRefresh(); if (!hasDraft()) refresh(); });
            // links from the home screen widget: yourhoster://open/servers/<id>
            P.App?.addListener('appUrlOpen', (e) => { if (isAuthUrl(e?.url)) return finishBrowserLogin(e.url); if (token) openWidgetUrl(e?.url); });
        } catch {}
        window.addEventListener('offline', () => toast('Keine Internetverbindung', true));
        await analytics.init();
        token = await store.get('token');
        try { P.SplashScreen?.hide(); } catch {}
        if (!token) {
            loginScreen();
            // the app may have been closed while the browser was open: the sign-in link then starts it
            try { const l = await P.App?.getLaunchUrl?.(); if (isAuthUrl(l?.url)) finishBrowserLogin(l.url); } catch {}
            return;
        }
        await showTab('overview');
        setupPush();
        desktopPoll();
        widgetSave();
        setTimeout(() => analytics.askOnce(), 1500);
        try { const l = await P.App?.getLaunchUrl?.(); if (l?.url) openWidgetUrl(l.url); } catch {}
    }

    /* ---------- home screen widget (Android & iPhone) ---------- */
    function widgetSave() {
        if (!native || !token) return;
        try { P.WidgetBridge?.save({ token, api: API }); } catch {}
    }
    function widgetRefresh() {
        if (!native || !token) return;
        try { P.WidgetBridge?.refresh(); } catch {}
    }
    function openWidgetUrl(url) {
        const m = String(url || '').match(/^yourhoster:\/\/open(\/[^?#]*)?/);
        if (!m) return;
        const path = m[1] || '/';
        if (path === '/' || path === '/dashboard') return showTab('overview');
        openLink(WEB + path);
    }

    start();
})();
