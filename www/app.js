/* Your Hoster – App (Android, iPhone). Talks to the panel's app API, no website inside. */
(() => {
    'use strict';

    const VERSION = '1.0';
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
    const icon = (n, cls = '') => `<svg class="ic ${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${(window.ICONS || {})[n] || ''}</svg>`;
    const bytes = (b) => { b = Number(b) || 0; if (b < 1024 ** 2) return (b / 1024).toFixed(0) + ' KB'; if (b < 1024 ** 3) return (b / 1024 ** 2).toFixed(0) + ' MB'; return (b / 1024 ** 3).toFixed(1).replace('.', ',') + ' GB'; };
    const uptime = (s) => { s = Number(s) || 0; const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60); return d ? `${d} T ${h} Std` : h ? `${h} Std ${m} Min` : `${m} Min`; };
    const haptic = () => { try { P.Haptics?.impact({ style: 'LIGHT' }); } catch {} };
    const STATES = { running: 'Online', starting: 'Startet …', stopping: 'Stoppt …', offline: 'Offline', installing: 'Wird installiert …', suspended: 'Pausiert', unknown: '…' };

    let toastTimer;
    function toast(text, err = false) {
        $('.toast')?.remove();
        const t = document.createElement('div');
        t.className = 'toast' + (err ? ' err' : '');
        t.textContent = text;
        document.body.appendChild(t);
        clearTimeout(toastTimer);
        toastTimer = setTimeout(() => t.remove(), 3200);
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

    async function api(path, opts = {}) {
        const headers = { Accept: 'application/json' };
        if (token) headers.Authorization = 'Bearer ' + token;
        if (opts.body !== undefined) headers['Content-Type'] = 'application/json';
        let res;
        try {
            res = await fetch(API + path, { method: opts.method || 'GET', headers, body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined });
        } catch {
            throw Object.assign(new Error('Keine Verbindung. Prüfe dein Internet.'), { offline: true });
        }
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
        let res;
        try { res = await fetch(API + path, { method: 'POST', headers: { Accept: 'application/json', Authorization: 'Bearer ' + token }, body: formData }); }
        catch { throw new Error('Keine Verbindung. Prüf dein Internet.'); }
        let data = {};
        try { data = await res.json(); } catch {}
        if (!res.ok) throw new Error((data.errors && Object.values(data.errors)[0]?.[0]) || data.message || 'Etwas ist schiefgelaufen.');
        return data;
    }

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
            bar = document.createElement('nav');
            bar.className = 'tabbar';
            bar.innerHTML = TABS.map(([id, label, ic]) => `<button type="button" data-tab="${id}">${icon(ic)}<span>${label}</span></button>`).join('');
            bar.addEventListener('click', (e) => { const b = e.target.closest('[data-tab]'); if (b) { haptic(); showTab(b.dataset.tab); } });
            document.body.appendChild(bar);
        }
        bar.classList.toggle('hidden', !show);
        $$('[data-tab]', bar).forEach((b) => b.classList.toggle('on', b.dataset.tab === tab));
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
        await TABS.find((t) => t[0] === id)[3](el);
    }

    async function push(fn, ...args) {
        clearTimers();
        const el = newScreen(true);
        stack.push({ el, fn, args });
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

    function refresh() {
        clearTimers();
        const top = stack[stack.length - 1];
        if (top) { top.el.innerHTML = ''; return top.fn(top.el, ...top.args); }
        const root = $('.screen:not(.sub)', app());
        if (root) { root.innerHTML = ''; return TABS.find((t) => t[0] === tab)[3](root); }
    }

    const backBtn = (label = 'Zurück') => `<div class="topbar"><button type="button" class="back" data-back>${icon('chevron-left')}${esc(label)}</button></div>`;
    document.addEventListener('click', (e) => { if (e.target.closest('[data-back]')) { haptic(); pop(); } });

    function loading(el, n = 3) { el.insertAdjacentHTML('beforeend', '<div class="skeleton"></div>'.repeat(n)); }
    function failed(el, err, retry) {
        $$('.skeleton', el).forEach((s) => s.remove());
        el.insertAdjacentHTML('beforeend', `<div class="empty">${icon(err.offline ? 'wifi-off' : 'circle-alert')}<div>${esc(err.message)}</div><button class="btn ghost" data-retry>Nochmal versuchen</button></div>`);
        $('[data-retry]', el).addEventListener('click', retry);
    }

    function sheet(html, onReady, onClose) {
        const bg = document.createElement('div'); bg.className = 'sheet-bg';
        const sh = document.createElement('div'); sh.className = 'sheet'; sh.innerHTML = html;
        const close = () => { bg.remove(); sh.remove(); onClose?.(); };
        bg.addEventListener('click', close);
        document.body.append(bg, sh);
        onReady?.(sh, close);
        return close;
    }

    async function copy(text) {
        try { if (P.Clipboard) await P.Clipboard.write({ string: text }); else await navigator.clipboard.writeText(text); toast('Kopiert'); haptic(); }
        catch { toast('Kopieren ging nicht', true); }
    }

    /* ---------- login ---------- */
    function loginScreen() {
        clearTimers();
        app().innerHTML = '';
        tabbar(false);
        const el = newScreen(false);
        let step = 'password';
        el.innerHTML = `<form class="login" autocomplete="on" novalidate>
            <img class="logo" src="logo.png" alt="">
            <h1 class="title" style="margin-top:0">Willkommen</h1>
            <p class="subtitle">Melde dich mit deinem Your-Hoster-Konto an.</p>
            <label class="field"><span>E-Mail oder Benutzername</span><input class="input" name="email" type="email" inputmode="email" autocomplete="username" autocapitalize="none" required></label>
            <label class="field"><span>Passwort</span><input class="input" name="password" type="password" autocomplete="current-password" required></label>
            <label class="field" data-code hidden><span>Code aus der Authenticator-App (oder Wiederherstellungscode)</span><input class="input mono" name="code" inputmode="numeric" autocomplete="one-time-code" maxlength="20"></label>
            <div class="error-text" data-err></div>
            <button class="btn" type="submit">Anmelden</button>
            <div class="links"><a href="#" data-web="/forgot-password">Passwort vergessen?</a><a href="#" data-web="/register">Konto erstellen</a></div>
        </form>`;
        const form = $('form', el);
        $$('[data-web]', el).forEach((a) => a.addEventListener('click', (e) => { e.preventDefault(); openExternal(WEB + a.dataset.web); }));
        form.addEventListener('submit', async (e) => {
            e.preventDefault();
            const btn = $('button[type=submit]', form);
            const err = $('[data-err]', form);
            err.textContent = '';
            btn.disabled = true;
            try {
                const body = { email: form.email.value.trim(), password: form.password.value, device: deviceName() };
                if (step === 'code') body.code = form.code.value.trim();
                const res = await api('/login', { method: 'POST', body });
                if (res._status === 202 && res.two_factor) {
                    step = 'code';
                    $('[data-code]', form).hidden = false;
                    form.code.focus();
                    err.textContent = '';
                    return;
                }
                token = res.token;
                me = res.user;
                await store.set('token', token);
                haptic();
                await showTab('overview');
                setupPush();
                desktopPoll();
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
        loginScreen();
        if (expired) toast('Bitte melde dich neu an.', true);
    }

    /* ---------- Übersicht ---------- */
    async function overviewScreen(el) {
        el.innerHTML = `<div class="topbar"><span></span><button class="round" type="button" data-notes aria-label="Mitteilungen">${icon('bell')}</button></div>
            <h1 class="title">Übersicht</h1><p class="subtitle" data-greet>&nbsp;</p><div data-body></div>`;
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
            body.insertAdjacentHTML('beforeend', `<div class="card"><div class="hint-head"><div class="hint-badge info">${icon('star')}</div><div><b>Erste Schritte</b><span>${w.done} von ${w.total} erledigt</span></div>
                <button class="pill" data-wdone style="margin-left:auto">Ausblenden</button></div><div class="wbar"><span style="width:${Math.round(w.done / w.total * 100)}%"></span></div>
                ${w.steps.map((st, i) => `<button class="row ${st.done ? '' : 'link'}" data-ws="${i}" ${st.done ? 'disabled' : ''}><span class="ri" style="color:${st.done ? 'var(--ok)' : 'var(--muted)'}">${icon(st.done ? 'circle-check' : 'circle-alert')}</span><span class="rb"><span class="rt" style="${st.done ? 'text-decoration:line-through;color:var(--muted)' : ''}">${esc(st.label)}</span></span></button>`).join('')}</div>`);
            const stepGo = { email: () => push(profileScreen), server: () => push(shopScreen), '2fa': () => push(securityScreen), page: () => showTab('services'), discord: (st) => openExternal(st.url) };
            $$('[data-ws]', body).forEach((b) => b.addEventListener('click', () => { const st = w.steps[b.dataset.ws]; stepGo[st.key]?.(st); }));
            $('[data-wdone]', body).addEventListener('click', async () => { try { await api('/welcome/done', { method: 'POST', body: {} }); refresh(); } catch (e) { toast(e.message, true); } });
        }
        const lv = { error: ['err', 'circle-x'], warning: ['warn', 'alert-triangle'], info: ['info', 'info'] };
        if (d.hints.length) {
            const bad = d.hints.some((h) => h.level === 'error');
            body.insertAdjacentHTML('beforeend', `<div class="card hints"><div class="hint-head"><div class="hint-badge ${bad ? 'err' : 'info'}">${icon(bad ? 'x' : 'info')}</div>
                <div><b>${d.hints.length === 1 ? '1 Hinweis' : d.hints.length + ' Hinweise'}</b><span>Bitte prüfe die folgenden Punkte.</span></div></div>
                ${d.hints.map((h, i) => `<button class="row ${lv[h.level]?.[0] || 'info'}" data-hint="${i}"><span class="ri">${icon(lv[h.level]?.[1] || 'info')}</span><span class="rb"><span class="rt">${esc(h.text)}</span></span></button>`).join('')}</div>`);
            $$('[data-hint]', body).forEach((b) => b.addEventListener('click', () => go(d.hints[b.dataset.hint].to)));
        } else {
            body.insertAdjacentHTML('beforeend', `<div class="card"><div class="hint-head" style="border:0;margin:0;padding:0"><div class="hint-badge ok">${icon('check')}</div><div><b>Alles in Ordnung</b><span>Keine offenen Punkte.</span></div></div></div>`);
        }

        body.insertAdjacentHTML('beforeend', `<div class="card"><div class="card-label">Monatlich</div><div class="big">${esc(d.monthly)}</div>
            ${d.next_payment ? `<div class="row warn" style="padding:14px 0 4px"><span class="ri">${icon('clock')}</span><span class="rb"><span class="rt" style="color:var(--text)">Nächste Zahlung am ${esc(d.next_payment.label)}</span><span class="rs">${esc(d.next_payment.server)} · ${esc(d.next_payment.amount)}</span></span></div>` : ''}
            <button class="row link" style="padding:14px 0 4px" data-order><span class="ri">${icon('plus')}</span><span class="rb"><span class="rt">Server bestellen</span></span></button></div>`);
        $('[data-order]', body).addEventListener('click', () => push(shopScreen));

        body.insertAdjacentHTML('beforeend', `<h2 class="section">Deine Server <a href="#" data-all>Alle</a></h2>`);
        $('[data-all]', body).addEventListener('click', (e) => { e.preventDefault(); showTab('services'); });
        body.insertAdjacentHTML('beforeend', serverList(d.servers, 'Noch keine Server. Bestell dir deinen ersten!'));
        bindServers(body, d.servers);

        if (d.status) {
            const st = d.status;
            const look = { ok: ['circle-check', 'var(--ok)'], warn: ['alert-triangle', 'var(--warn)'], bad: ['circle-x', 'var(--err)'], maintenance: ['settings', 'var(--info)'], unknown: ['circle-alert', 'var(--muted)'] }[st.state] || ['info', 'var(--muted)'];
            const lvl = { error: ['err', 'circle-x'], warning: ['warn', 'alert-triangle'], info: ['info', 'settings'] };
            body.insertAdjacentHTML('beforeend', `<h2 class="section">Status</h2><div class="card tight">
                <button class="row" data-status><span class="ri" style="color:${look[1]}">${icon(look[0])}</span>
                <span class="rb"><span class="rt">${esc(st.title)}</span><span class="rs">${st.state === 'ok' ? `${st.components} Dienste geprüft` : st.state === 'unknown' ? 'Die Statusseite antwortet gerade nicht' : 'Antippen für Details'}</span></span>
                <span class="chev">${icon('external-link')}</span></button>
                ${st.problems.map((p) => `<div class="row ${lvl[p.level]?.[0] || 'info'}"><span class="ri">${icon(lvl[p.level]?.[1] || 'info')}</span><span class="rb"><span class="rt">${esc(p.title)}</span><span class="rs">${esc(p.detail)}</span></span></div>`).join('')}
                </div>`);
            if (st.url) $('[data-status]', body).addEventListener('click', () => openExternal(st.url));
        }
        if (d.news) {
            body.insertAdjacentHTML('beforeend', `<h2 class="section">Neuigkeiten</h2><div class="card tight"><button class="row" data-news><span class="ri">${icon('newspaper')}</span>
                <span class="rb"><span class="rt">${esc(d.news.title)}</span><span class="rs">${d.news.version ? 'Version ' + esc(d.news.version) + ' · ' : ''}${esc(d.news.date)}</span></span><span class="chev">${icon('chevron-right')}</span></button></div>`);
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
        if (!list.length) return `<div class="card"><div class="empty" style="padding:14px">${icon('server')}<div>${esc(emptyText)}</div></div></div>`;
        return `<div class="card tight">${list.map((s) => `<button class="row" data-server="${s.id}">
            <span class="srv-icon">${icon('server')}</span>
            <span class="rb"><span class="rt">${esc(s.name)}</span><span class="rs">${esc([s.game, s.plan, s.owner_name ? 'von ' + s.owner_name : null].filter(Boolean).join(' · '))}</span>
            <span class="state ${s.suspended ? 'suspended' : s.ready ? 'unknown' : 'installing'}" data-state="${s.id}"><i></i>${s.suspended ? STATES.suspended : s.ready ? STATES.unknown : STATES.installing}</span></span>
            <span class="chev">${icon('chevron-right')}</span></button>`).join('')}</div>`;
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
        el.innerHTML = `<div class="topbar"><span></span><button class="round" type="button" data-order aria-label="Server bestellen">${icon('plus')}</button></div>
            <h1 class="title">Dienste</h1><p class="subtitle">Deine Gameserver</p><div data-body></div>`;
        $('[data-order]', el).addEventListener('click', () => push(shopScreen));
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/servers'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = '';
        if (d.pending.length) {
            body.insertAdjacentHTML('beforeend', `<div class="card tight">${d.pending.map((p) => `<div class="row ${p.status === 'failed' ? 'err' : 'warn'}"><span class="ri">${icon(p.status === 'failed' ? 'circle-x' : 'refresh-cw', p.status === 'failed' ? '' : 'spin')}</span>
                <span class="rb"><span class="rt">${esc(p.name)}</span><span class="rs">${p.status === 'failed' ? 'Einrichtung fehlgeschlagen, unser Team kümmert sich' : 'Wird gerade eingerichtet …'}</span></span></div>`).join('')}</div>`);
        }
        body.insertAdjacentHTML('beforeend', serverList(d.servers, 'Du hast noch keinen Server.'));
        if (!d.servers.length) body.insertAdjacentHTML('beforeend', `<button class="btn" data-order2>${icon('rocket')}Server bestellen</button>`);
        $('[data-order2]', body)?.addEventListener('click', () => push(shopScreen));
        if (d.shared.length) {
            body.insertAdjacentHTML('beforeend', `<h2 class="section">Mit dir geteilt</h2>` + serverList(d.shared, ''));
        }
        bindServers(body, d.servers.concat(d.shared));
    }

    async function serverScreen(el, id) {
        el.innerHTML = backBtn('Dienste') + '<div data-body></div>';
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
            <div class="card" data-addr hidden><div class="card-label">Serveradresse</div><div class="address"><span class="mono sel" data-addr-v></span>
                <button class="round" style="margin-left:auto;width:40px;height:40px;font-size:18px" data-copy aria-label="Kopieren">${icon('copy')}</button></div>
                <div class="muted small" style="margin-top:6px">Spieler geben diese Adresse im Spiel ein.</div></div>
            <div class="meters">
                <div class="meter"><div class="ml">${icon('cpu')}CPU</div><div class="mv" data-m="cpu">–</div><div class="ms" data-ms="cpu">&nbsp;</div><div class="bar"><i data-b="cpu"></i></div></div>
                <div class="meter"><div class="ml">${icon('memory-stick')}RAM</div><div class="mv" data-m="mem">–</div><div class="ms" data-ms="mem">&nbsp;</div><div class="bar"><i data-b="mem"></i></div></div>
                <div class="meter"><div class="ml">${icon('hard-drive')}Speicher</div><div class="mv" data-m="disk">–</div><div class="ms" data-ms="disk">&nbsp;</div><div class="bar"><i data-b="disk"></i></div></div>
                <div class="meter"><div class="ml">${icon('clock')}Laufzeit</div><div class="mv" data-m="up">–</div><div class="ms" data-ms="net">&nbsp;</div></div>
            </div>
            <div class="card" data-players hidden></div>
            <h2 class="section">Verlauf <span class="small" data-hrs style="display:flex;gap:10px"><a href="#" data-h="6">6 h</a><a href="#" data-h="24" style="font-weight:700">24 h</a><a href="#" data-h="48">48 h</a></span></h2>
            <div class="card" data-history><div class="muted small">Lädt …</div></div>
            <h2 class="section">Verwalten</h2>
            <div class="card tight">
                ${can.power ? `<button class="row" data-go="console"><span class="ri">${icon('terminal')}</span><span class="rb"><span class="rt">Live-Konsole</span><span class="rs">Ausgabe live sehen, Befehle senden</span></span><span class="chev">${icon('chevron-right')}</span></button>` : ''}
                <span data-tools-rows></span>
                ${can.backups ? `<button class="row" data-go="backups"><span class="ri">${icon('archive')}</span><span class="rb"><span class="rt">Backups</span><span class="rs">bis zu ${s.backups_limit}</span></span><span class="chev">${icon('chevron-right')}</span></button>` : ''}
                ${can.databases ? `<button class="row" data-go="databases"><span class="ri">${icon('database')}</span><span class="rb"><span class="rt">Datenbanken</span><span class="rs">bis zu ${s.databases_limit}</span></span><span class="chev">${icon('chevron-right')}</span></button>` : ''}
                ${s.panel_url && can.panel ? `<button class="row" data-ext="${esc(s.panel_url)}"><span class="ri">${icon('terminal')}</span><span class="rb"><span class="rt">Dateien & Live-Konsole</span><span class="rs">im Game-Panel</span></span><span class="chev">${icon('external-link')}</span></button>` : ''}
                ${can.settings ? `<button class="row" data-go="startup"><span class="ri">${icon('settings')}</span><span class="rb"><span class="rt">Startparameter</span><span class="rs">Version, Einstellungen des Spiels</span></span><span class="chev">${icon('chevron-right')}</span></button>
                <button class="row" data-rename><span class="ri">${icon('file-text')}</span><span class="rb"><span class="rt">Umbenennen</span></span><span class="chev">${icon('chevron-right')}</span></button>` : ''}
                ${s.owner ? `<button class="row" data-go="members"><span class="ri">${icon('user')}</span><span class="rb"><span class="rt">Mitglieder</span><span class="rs">Freunde einladen und Rechte festlegen</span></span><span class="chev">${icon('chevron-right')}</span></button>` : ''}
                <button class="row" data-ticket><span class="ri">${icon('life-buoy')}</span><span class="rb"><span class="rt">Hilfe zu diesem Server</span></span><span class="chev">${icon('chevron-right')}</span></button>
            </div>
            ${s.owner ? `<div class="card tight"><button class="row danger" data-reinstall><span class="ri">${icon('refresh-cw')}</span><span class="rb"><span class="rt">Neu installieren</span><span class="rs">Spieldateien werden ersetzt</span></span></button></div>`
                : `<div class="card tight"><button class="row danger" data-leave><span class="ri">${icon('log-out')}</span><span class="rb"><span class="rt">Server verlassen</span><span class="rs">Gehört ${esc(s.owner_name || '')}</span></span></button></div>`}`;

        $$('[data-sig]', body).forEach((b) => b.addEventListener('click', async () => {
            const sig = b.dataset.sig;
            if (sig === 'stop' && !confirm('Server wirklich stoppen?')) return;
            haptic();
            $$('[data-sig]', body).forEach((x) => (x.disabled = true));
            try { await api(`/servers/${id}/power`, { method: 'POST', body: { signal: sig } }); toast({ start: 'Wird gestartet …', restart: 'Wird neu gestartet …', stop: 'Wird gestoppt …' }[sig]); setTimeout(poll, 1200); }
            catch (e) { toast(e.message, true); }
            finally { setTimeout(() => $$('[data-sig]', body).forEach((x) => (x.disabled = false)), 2500); }
        }));
        $('[data-cmd]', body)?.addEventListener('submit', async (e) => {
            e.preventDefault();
            const f = e.target, v = f.command.value.trim();
            if (!v) return;
            try { await api(`/servers/${id}/command`, { method: 'POST', body: { command: v } }); f.command.value = ''; toast('Befehl gesendet'); haptic(); }
            catch (ex) { toast(ex.message, true); }
        });
        $('[data-copy]', body).addEventListener('click', () => copy($('[data-addr-v]', body).textContent));
        $('[data-go="backups"]', body)?.addEventListener('click', () => push(backupsScreen, id, s.name));
        $('[data-go="console"]', body)?.addEventListener('click', () => push(consoleScreen, id, s.name));
        api(`/servers/${id}/tools`).then((tl) => {
            const rows = [];
            if (tl.minecraft) rows.push(`<button class="row" data-go="players"><span class="ri">${icon('user')}</span><span class="rb"><span class="rt">Spieler</span><span class="rs">Whitelist, OP, Kick, Ban</span></span><span class="chev">${icon('chevron-right')}</span></button>`);
            if (tl.can.settings) rows.push(`<button class="row" data-go="schedules"><span class="ri">${icon('clock')}</span><span class="rb"><span class="rt">Zeitpläne</span><span class="rs">Auto-Neustart, Auto-Backup</span></span><span class="chev">${icon('chevron-right')}</span></button>`);
            if (tl.minecraft && tl.can.settings) rows.push(`<button class="row" data-go="props"><span class="ri">${icon('settings')}</span><span class="rb"><span class="rt">Minecraft-Einstellungen</span><span class="rs">Schwierigkeit, PvP, Spielmodus, MOTD …</span></span><span class="chev">${icon('chevron-right')}</span></button>`);
            if (tl.can.owner) rows.push(`<button class="row" data-go="version"><span class="ri">${icon('layers')}</span><span class="rb"><span class="rt">Version & Spiel</span><span class="rs">Version wechseln${tl.games ? ', anderes Spiel' : ''}</span></span><span class="chev">${icon('chevron-right')}</span></button>`);
            if (tl.mods && tl.can.settings) rows.push(`<button class="row" data-go="mods"><span class="ri">${icon('layers')}</span><span class="rb"><span class="rt">${tl.mods === 'plugin' ? 'Plugins' : 'Mods & Modpacks'}</span><span class="rs">Suchen und mit einem Tipp installieren</span></span><span class="chev">${icon('chevron-right')}</span></button>`);
            if (tl.can.owner) rows.push(`<button class="row" data-go="page"><span class="ri">${icon('globe')}</span><span class="rb"><span class="rt">Öffentliche Seite</span><span class="rs">Serverseite, Serverliste, Status-Widget</span></span><span class="chev">${icon('chevron-right')}</span></button>`);
            if (tl.minecraft && tl.can.owner) rows.push(`<button class="row" data-go="world"><span class="ri">${icon('globe')}</span><span class="rb"><span class="rt">Neue Welt</span><span class="rs">Welt zurücksetzen, optional mit Seed</span></span><span class="chev">${icon('chevron-right')}</span></button>`);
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
            if (bar && pct !== undefined) { bar.style.width = Math.min(100, pct) + '%'; bar.parentElement.classList.toggle('hot', pct > 85); }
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
                    ? `<label class="field"><span>${esc(label)}</span><select class="input" name="${name}">${Object.entries(opts || {}).map(([k, v]) => `<option value="${esc(k)}" ${String(k) === String(value) ? 'selected' : ''}>${esc(v)}</option>`).join('')}</select></label>`
                    : type === 'checks'
                    ? `<div class="field"><span>${esc(label)}</span>${Object.entries(opts || {}).map(([k, v]) => `<label class="row" style="padding:10px 4px"><input type="checkbox" name="${name}" value="${esc(k)}" ${(value || []).includes(k) ? 'checked' : ''} style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt">${esc(v)}</span></span></label>`).join('')}</div>`
                    : `<label class="field"><span>${esc(label)}</span><input class="input ${type === 'code' ? 'mono' : ''}" name="${name}" type="${type === 'code' ? 'text' : type}" value="${esc(value)}" ${type === 'password' ? 'autocomplete="current-password"' : 'autocomplete="off"'} ${type === 'code' ? 'inputmode="numeric"' : ''}></label>`).join('')}
                <div class="error-text" data-err></div>
                <div class="btn-row"><button type="button" class="btn ghost" data-x>Abbrechen</button><button class="btn ${danger ? 'danger' : ''}" type="submit">${esc(button)}</button></div></form>`, (sh, closeFn) => {
                const f = $('form', sh);
                $('[data-x]', sh).addEventListener('click', closeFn);
                $('input', f)?.focus();
                f.addEventListener('submit', async (e) => {
                    e.preventDefault();
                    const v = {};
                    fields.forEach(([name, , type]) => {
                        v[name] = type === 'checks' ? $$(`input[name="${name}"]:checked`, f).map((i) => i.value) : f.elements[name].value;
                    });
                    const btn = $('button[type=submit]', f);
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
            });
            // closing without saving
            const bg = $('.sheet-bg');
            bg?.addEventListener('click', () => { if (!done) resolve(null); });
            $('.sheet [data-x]')?.addEventListener('click', () => { if (!done) resolve(null); });
            void close;
        });
    }

    const fmtDate = (d) => d ? new Date(d).toLocaleString('de-AT', { dateStyle: 'medium', timeStyle: 'short' }) : '';

    async function backupsScreen(el, id, name) {
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Backups</h1><p class="subtitle">${esc(name)}</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/backups`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<div class="card"><div class="card-label">Belegt</div><div class="mid">${d.items.length} von ${d.limit}</div>
            <button class="btn" data-new ${d.items.length >= d.limit ? 'disabled' : ''}>${icon('plus')}Backup erstellen</button>
            ${d.items.length >= d.limit ? '<p class="muted small" style="margin:10px 4px 0">Alle Plätze belegt. Lösch ein altes Backup, gesperrte zuerst entsperren.</p>' : ''}</div>
            ${d.items.length ? `<div class="card tight">${d.items.map((b, i) => `<button class="row" data-b="${i}"><span class="ri">${icon(b.locked ? 'lock' : 'archive')}</span>
                <span class="rb"><span class="rt">${esc(b.name)}</span><span class="rs">${b.done ? (b.ok ? bytes(b.size) : 'Fehlgeschlagen') : 'Läuft …'} · ${esc(fmtDate(b.created))}</span></span><span class="chev">${icon('chevron-right')}</span></button>`).join('')}</div>`
                : `<div class="empty">${icon('archive')}<div>Noch keine Backups.</div></div>`}`;
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'Backup erstellen', fields: [['name', 'Name (optional)', 'text', '']], button: 'Erstellen',
            submit: (v) => api(`/servers/${id}/backups`, { method: 'POST', body: { name: v.name || null } }) }).then((r) => r && setTimeout(refresh, 1200)));
        $$('[data-b]', body).forEach((btn) => btn.addEventListener('click', () => {
            const b = d.items[btn.dataset.b];
            sheet(`<h3>${esc(b.name)}</h3><p>${b.done ? (b.ok ? bytes(b.size) : 'Fehlgeschlagen') : 'Läuft noch …'} · ${esc(fmtDate(b.created))}${b.locked ? ' · gesperrt' : ''}</p>
                <div class="card tight" style="background:var(--card)">
                ${b.done && b.ok ? `<button class="row" data-a="download"><span class="ri">${icon('download')}</span><span class="rb"><span class="rt">Herunterladen</span></span></button>
                <button class="row warn" data-a="restore"><span class="ri">${icon('rotate-ccw')}</span><span class="rb"><span class="rt">Wiederherstellen</span><span class="rs">Der Server wird dafür gestoppt</span></span></button>` : ''}
                <button class="row" data-a="lock"><span class="ri">${icon(b.locked ? 'unlock' : 'lock')}</span><span class="rb"><span class="rt">${b.locked ? 'Entsperren' : 'Sperren'}</span><span class="rs">Gesperrte Backups können nicht gelöscht werden</span></span></button>
                ${b.locked ? '' : `<button class="row danger" data-a="delete"><span class="ri">${icon('circle-x')}</span><span class="rb"><span class="rt">Löschen</span></span></button>`}
                </div>`, (sh, close) => {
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
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Datenbanken</h1><p class="subtitle">${esc(name)}</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/databases`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<div class="card"><div class="card-label">Belegt</div><div class="mid">${d.items.length} von ${d.limit}</div>
            <button class="btn" data-new ${d.items.length >= d.limit ? 'disabled' : ''}>${icon('plus')}Datenbank anlegen</button></div>`
            + (d.items.length ? d.items.map((db, n) => `<div class="card tight">
            <div class="row"><span class="ri">${icon('database')}</span><span class="rb"><span class="rt">${esc(db.name)}</span><span class="rs">Zugriff von ${esc(db.remote === '%' ? 'überall' : db.remote)}</span></span></div>
            ${[['Host', db.host], ['Datenbank', db.name], ['Benutzer', db.user], ['Passwort', db.password]].map(([k, v], i) => `<button class="row" data-copy="${esc(v)}"><span class="ri">${icon(['globe', 'database', 'user', 'key-round'][i])}</span>
                <span class="rb"><span class="rs" style="margin:0 0 2px">${k}</span><span class="rt mono" style="font-size:15px">${k === 'Passwort' ? '••••••••••' : esc(v)}</span></span><span class="chev">${icon('copy')}</span></button>`).join('')}
            <button class="row" data-rotate="${n}"><span class="ri">${icon('refresh-cw')}</span><span class="rb"><span class="rt">Neues Passwort</span></span></button>
            <button class="row danger" data-del="${n}"><span class="ri">${icon('circle-x')}</span><span class="rb"><span class="rt">Löschen</span></span></button>
            </div>`).join('') + `<p class="muted small center">Antippen zum Kopieren.</p>` : `<div class="empty">${icon('database')}<div>Noch keine Datenbanken.</div></div>`);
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
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Startparameter</h1><p class="subtitle">Änderungen gelten nach einem Neustart.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api(`/servers/${id}/startup`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<div class="card"><div class="card-label">Startbefehl</div><div class="mono sel" style="font-size:13px;color:var(--muted)">${esc(d.command)}</div></div>
            <div class="card tight">${d.variables.map((v, i) => `<button class="row" data-v="${i}" ${v.editable ? '' : 'disabled'}>
                <span class="rb"><span class="rt">${esc(v.name)}</span><span class="rs mono">${esc(v.value || '–')}</span>${v.description ? `<span class="rs" style="white-space:normal">${esc(v.description)}</span>` : ''}</span>
                <span class="chev">${icon(v.editable ? 'chevron-right' : 'lock')}</span></button>`).join('')}</div>`;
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
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Mitglieder</h1><p class="subtitle">Bis zu 10 Personen können mitverwalten.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/members`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<button class="btn" data-new style="margin:0 0 14px">${icon('plus')}Jemanden einladen</button>`
            + (d.items.length ? `<div class="card tight">${d.items.map((m, i) => `<button class="row" data-m="${i}"><span class="ri">${icon('user')}</span>
                <span class="rb"><span class="rt">${esc(m.name || m.email)}</span><span class="rs">${m.accepted ? esc(m.email) : 'Einladung offen · ' + esc(m.email)}</span>
                <span class="rs">${esc((m.permissions || []).map((p) => PERMS[p]?.split(' (')[0] || p).join(', ') || 'Nur ansehen')}</span></span><span class="chev">${icon('chevron-right')}</span></button>`).join('')}</div>`
            : `<div class="empty">${icon('user')}<div>Noch niemand eingeladen.</div></div>`);
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'Einladen', text: 'Die Person bekommt eine E-Mail und braucht ein Your-Hoster-Konto mit dieser Adresse.',
            fields: [['email', 'E-Mail-Adresse', 'email', ''], ['permissions', 'Darf', 'checks', ['power'], PERMS]], button: 'Einladung senden',
            submit: (v) => api(`/servers/${id}/members`, { method: 'POST', body: v }) }).then((r) => r && refresh()));
        $$('[data-m]', body).forEach((b) => b.addEventListener('click', () => {
            const m = d.items[b.dataset.m];
            sheet(`<h3>${esc(m.name || m.email)}</h3><p>${esc(m.email)}</p><button class="btn" data-edit>Rechte ändern</button><button class="btn danger" data-rm>Zugriff entfernen</button>`, (sh, close) => {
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
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Konsole</h1><p class="subtitle" data-cs>Verbinde …</p>
            <pre class="card mono" data-out style="height:55vh;overflow:auto;white-space:pre-wrap;overflow-wrap:anywhere;font-size:12px;line-height:1.5;margin:0 0 12px;background:#070b16"></pre>
            <form class="composer" data-cmd><input class="input mono" name="command" placeholder="Befehl, z. B. say Hallo" autocapitalize="none" autocomplete="off" maxlength="500"><button class="round" type="submit" aria-label="Senden">${icon('send')}</button></form>`;
        const out = $('[data-out]', el), status = $('[data-cs]', el);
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
        $('[data-cmd]', el).addEventListener('submit', async (e) => {
            e.preventDefault();
            const v = e.target.command.value.trim();
            if (!v) return;
            if (ws && ws.readyState === 1) ws.send(JSON.stringify({ event: 'send command', args: [v] }));
            else { try { await api(`/servers/${id}/command`, { method: 'POST', body: { command: v } }); } catch (ex) { return toast(ex.message, true); } }
            add('> ' + v, true);
            e.target.command.value = '';
            haptic();
        });
    }

    async function playersScreen(el, id, name) {
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Spieler</h1><p class="subtitle">Funktioniert, solange der Server läuft.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d, st = {};
        try { [d, st] = await Promise.all([api(`/servers/${id}/players`), api(`/servers/${id}/status`).catch(() => ({}))]); } catch (e) { return failed(body, e, refresh); }
        const act = (action, n, extra = {}) => api(`/servers/${id}/players`, { method: 'POST', body: { action, name: n, ...extra } }).then((r) => { toast(r.message); haptic(); setTimeout(refresh, 1500); }).catch((e) => toast(e.message, true));
        const group = (title, names, action, label) => `<h2 class="section">${title} <span class="muted small">${names.length}</span></h2><div class="card tight">${names.length
            ? names.map((n) => `<div class="row"><span class="ri">${icon('user')}</span><span class="rb"><span class="rt">${esc(n)}</span></span>${d.can && action ? `<button class="pill" data-a="${action}" data-n="${esc(n)}">${label}</button>` : ''}</div>`).join('')
            : '<div class="row"><span class="rb"><span class="rs">Niemand</span></span></div>'}</div>`;
        const online = st.players?.names || [];
        body.innerHTML = (st.players ? `<div class="card"><div class="card-label">Online</div><div class="mid">${st.players.online} / ${st.players.max}</div></div>` : '')
            + (d.can ? `<button class="btn" data-new style="margin:0 0 6px">${icon('plus')}Spieler verwalten</button>
                <label class="row" style="padding:10px 4px"><input type="checkbox" data-wl ${d.whitelist_on ? 'checked' : ''} style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt">Whitelist an</span><span class="rs">Nur eingetragene Spieler können joinen</span></span></label>` : '')
            + (online.length ? group('Gerade online', online, 'kick', 'Kicken') : '')
            + group('Whitelist', d.whitelist, 'whitelist_remove', 'Entfernen') + group('Operatoren', d.ops, 'deop', 'Entfernen') + group('Gebannt', d.banned, 'pardon', 'Entbannen');
        $$('[data-a]', body).forEach((b) => b.addEventListener('click', () => act(b.dataset.a, b.dataset.n)));
        $('[data-wl]', body)?.addEventListener('change', (e) => act(e.target.checked ? 'whitelist_on' : 'whitelist_off', null));
        $('[data-new]', body)?.addEventListener('click', () => ask({ title: 'Spieler verwalten',
            fields: [['name', 'Minecraft-Name', 'text'], ['action', 'Aktion', 'select', 'whitelist_add', { whitelist_add: 'Auf die Whitelist', op: 'Zum Operator machen', kick: 'Kicken', ban: 'Bannen', pardon: 'Entbannen' }]], button: 'Ausführen',
            submit: (v) => api(`/servers/${id}/players`, { method: 'POST', body: { action: v.action, name: v.name.trim() } }) }).then((r) => r && setTimeout(refresh, 1500)));
    }

    async function schedulesScreen(el, id, name, minecraft) {
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Zeitpläne</h1><p class="subtitle">Was der Server automatisch macht.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/schedules`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<button class="btn" data-new style="margin:0 0 14px">${icon('plus')}Zeitplan hinzufügen</button>` + (d.items.length ? `<div class="card tight">${d.items.map((x, i) => `<button class="row" data-s="${i}">
            <span class="ri" style="${x.active ? '' : 'color:var(--muted)'}">${icon('clock')}</span><span class="rb"><span class="rt">${esc(x.name)}</span><span class="rs">${esc(x.when)}${x.next ? ' · nächste: ' + esc(x.next) : ''}${x.active ? '' : ' · pausiert'}</span></span><span class="chev">${icon('chevron-right')}</span></button>`).join('')}</div>`
            : `<div class="empty">${icon('clock')}<div>Noch keine Zeitpläne. Ein nächtlicher Neustart hält die meisten Server schnell.</div></div>`);
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'Neuer Zeitplan',
            fields: [['type', 'Was', 'select', 'restart', { restart: 'Neustart', backup: 'Backup', start: 'Starten', stop: 'Stoppen', command: 'Befehl ausführen' }], ['command', 'Befehl (nur bei „Befehl ausführen“)', 'text'],
                ['time', 'Uhrzeit (HH:MM)', 'text', '04:00'], ['day', 'Wann', 'select', '*', { '*': 'Jeden Tag', 1: 'Montags', 2: 'Dienstags', 3: 'Mittwochs', 4: 'Donnerstags', 5: 'Freitags', 6: 'Samstags', 0: 'Sonntags' }]]
                .concat(minecraft ? [['warn', 'Spieler 1 Minute vorher im Chat warnen', 'select', '1', { 1: 'Ja', 0: 'Nein' }]] : []), button: 'Speichern',
            submit: (v) => api(`/servers/${id}/schedules`, { method: 'POST', body: { type: v.type, command: v.command || null, time: v.time, day: v.day, warn: v.warn === '1' } }) }).then((r) => r && refresh()));
        $$('[data-s]', body).forEach((b) => b.addEventListener('click', () => {
            const x = d.items[b.dataset.s];
            sheet(`<h3>${esc(x.name)}</h3><p>${esc(x.when)}<br>${x.tasks.map(esc).join(' → ')}</p><button class="btn ghost" data-t>${x.active ? 'Pausieren' : 'Wieder aktivieren'}</button><button class="btn danger" data-d>Löschen</button>`, (sh, close) => {
                $('[data-t]', sh).addEventListener('click', async () => { close(); try { toast((await api(`/servers/${id}/schedules/${x.id}/toggle`, { method: 'POST', body: {} })).message); refresh(); } catch (e) { toast(e.message, true); } });
                $('[data-d]', sh).addEventListener('click', async () => { close(); try { toast((await api(`/servers/${id}/schedules/${x.id}`, { method: 'DELETE' })).message); refresh(); } catch (e) { toast(e.message, true); } });
            });
        }));
    }

    async function propertiesScreen(el, id, name) {
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Minecraft-Einstellungen</h1><p class="subtitle">Gelten nach einem Neustart.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api(`/servers/${id}/properties`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<form data-f>${d.fields.map((f) => f.type === 'bool'
            ? `<label class="row" style="padding:12px 4px"><input type="checkbox" data-key="${esc(f.key)}" ${f.value === 'true' ? 'checked' : ''} style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt">${esc(f.label)}</span>${f.help ? `<span class="rs" style="white-space:normal">${esc(f.help)}</span>` : ''}</span></label>`
            : f.type === 'select'
            ? `<label class="field"><span>${esc(f.label)}</span><select class="input" data-key="${esc(f.key)}">${Object.entries(f.options).map(([k, v]) => `<option value="${esc(k)}" ${k === f.value ? 'selected' : ''}>${esc(v)}</option>`).join('')}</select></label>`
            : `<label class="field"><span>${esc(f.label)}${f.help ? ' · ' + esc(f.help) : ''}</span><input class="input" data-key="${esc(f.key)}" ${f.type === 'number' ? 'inputmode="numeric"' : ''} value="${esc(f.value)}"></label>`).join('')}
            <button class="btn" type="submit">Speichern</button></form>`;
        $('[data-f]', body).addEventListener('submit', async (e) => {
            e.preventDefault();
            const values = {};
            $$('[data-key]', e.target).forEach((i) => (values[i.dataset.key] = i.type === 'checkbox' ? (i.checked ? 'true' : 'false') : i.value));
            try { toast((await api(`/servers/${id}/properties`, { method: 'PUT', body: { values } })).message); haptic(); } catch (ex) { toast(ex.message, true); }
        });
    }

    async function pageScreen(el, id, name) {
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Öffentliche Seite</h1><p class="subtitle">Live-Status, Adresse und Vote-Button für deine Spieler.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api(`/servers/${id}/page`); } catch (e) { return failed(body, e, refresh); }
        const p = d.page;
        const chk = (k, label, sub) => `<label class="row" style="padding:12px 4px"><input type="checkbox" name="${k}" ${p[k] ? 'checked' : ''} style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt">${label}</span>${sub ? `<span class="rs">${sub}</span>` : ''}</span></label>`;
        const sub = d.subdomain;
        const addrCard = sub ? `<div class="card"><div class="card-label">Einfache Adresse</div><form data-addr class="composer"><input class="input" name="subdomain" value="${esc(sub.value || '')}" placeholder="meinserver" autocapitalize="off" autocomplete="off" maxlength="30"><span class="muted" style="align-self:center;white-space:nowrap">.${esc(sub.domain)}</span><button class="round" aria-label="Speichern">${icon('check')}</button></form>
            <div class="muted small" style="margin-top:8px">${sub.minecraft ? 'Spieler joinen ohne Port. Leer = Adresse entfernen.' : 'Bei diesem Spiel hängen Spieler noch den Port an.'}</div></div>` : '';
        body.innerHTML = addrCard + (d.public ? `<div class="card"><div class="card-label">Deine Seite</div><div class="mid" style="font-size:17px;word-break:break-all">${esc(d.url.replace(/^https?:\/\//, ''))}</div>
                <div style="display:flex;gap:18px;margin:10px 0 12px"><div><div class="mid">${d.views}</div><div class="muted small">Besuche</div></div><div><div class="mid">${d.votes}</div><div class="muted small">Stimmen (30 Tage)</div></div></div>
                <button class="btn" data-open>${icon('external-link')}Seite öffnen</button><button class="btn ghost" data-share>${icon('copy')}Link kopieren</button><button class="btn ghost" data-widget>Status-Widget-Link kopieren</button></div>` : '')
            + `<form data-f class="card">
                ${chk('enabled', 'Seite ist online')}
                ${d.list_enabled ? chk('listed', 'In der Serverliste zeigen', 'Spieler finden dich dort und können voten') : ''}
                <label class="field"><span>Adresse · ${esc(d.base.replace(/^https?:\/\//, ''))}…</span><input class="input" name="slug" value="${esc(p.slug)}" autocapitalize="off" autocomplete="off" maxlength="40"></label>
                <label class="field"><span>Kurzbeschreibung</span><input class="input" name="tagline" value="${esc(p.tagline || '')}" maxlength="120"></label>
                <label class="field"><span>Über den Server</span><textarea class="input" name="description" rows="5" maxlength="3000">${esc(p.description || '')}</textarea></label>
                <div class="field"><span>Tags (bis zu 6)</span><div class="chips">${d.all_tags.map((t) => `<label class="chip"><input type="checkbox" name="tags" value="${esc(t)}" ${p.tags.includes(t) ? 'checked' : ''}><span>${esc(t)}</span></label>`).join('')}</div></div>
                <label class="field"><span>Discord-Einladung</span><input class="input" name="discord_url" type="url" value="${esc(p.discord_url || '')}" placeholder="https://discord.gg/…"></label>
                <label class="field"><span>Website</span><input class="input" name="website_url" type="url" value="${esc(p.website_url || '')}" placeholder="https://"></label>
                <label class="field"><span>Farbe</span><input class="input" name="color" type="color" value="${esc(p.color)}" style="width:80px;padding:4px"></label>
                <button class="btn" type="submit">Speichern</button></form>`;
        $('[data-addr]', body)?.addEventListener('submit', async (e) => {
            e.preventDefault();
            try { toast((await api(`/servers/${id}/address`, { method: 'PUT', body: { subdomain: e.target.subdomain.value.trim().toLowerCase() || null } })).message); haptic(); } catch (ex) { toast(ex.message, true); }
        });
        $('[data-open]', body)?.addEventListener('click', () => openExternal(d.url));
        $('[data-share]', body)?.addEventListener('click', () => copy(d.url));
        $('[data-widget]', body)?.addEventListener('click', () => copy(d.widget));
        $('[data-f]', body).addEventListener('submit', async (e) => {
            e.preventDefault();
            const f = e.target;
            const v = { enabled: f.enabled.checked, listed: !!f.listed?.checked, slug: f.slug.value.trim().toLowerCase(), tagline: f.tagline.value || null, description: f.description.value || null,
                tags: $$('input[name="tags"]:checked', f).map((i) => i.value), discord_url: f.discord_url.value || null, website_url: f.website_url.value || null, color: f.color.value };
            try { toast((await api(`/servers/${id}/page`, { method: 'PUT', body: v })).message); haptic(); refresh(); } catch (ex) { toast(ex.message, true); }
        });
    }

    async function modsScreen(el, id, name) {
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Plugins & Mods</h1><p class="subtitle">Danach den Server neu starten.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api(`/servers/${id}/mods`); } catch (e) { return failed(body, e, refresh); }
        let source = 'modrinth';
        body.innerHTML = `${d.modpacks ? `<div class="chips" style="margin-bottom:10px"><button class="chip-btn on" data-src="modrinth">Mods</button><button class="chip-btn" data-src="curseforge">Modpacks</button></div>` : ''}
            <form data-s class="composer" style="margin-bottom:12px"><input class="input" name="q" placeholder="z. B. LuckPerms, WorldEdit" autocomplete="off"><button class="round" aria-label="Suchen">${icon('search')}</button></form>
            <div data-res></div>
            ${d.installed.length ? `<h2 class="section">Hier installiert</h2><div class="card tight">${d.installed.map((m) => `<div class="row"><span class="rb"><span class="rt">${esc(m.name)}</span><span class="rs">${esc(m.version || '')}${m.status === 'pending' ? ' · wird installiert …' : m.status === 'failed' ? ' · fehlgeschlagen' : ''}</span></span>${m.removable ? `<button class="pill" data-del="${m.id}">Entfernen</button>` : ''}</div>`).join('')}</div>` : ''}`;
        const res = $('[data-res]', body);
        const search = async () => {
            res.innerHTML = '<div class="skeleton"></div>';
            try {
                const r = await api(`/servers/${id}/mods/search?source=${source}&q=${encodeURIComponent($('[data-s]', body).q.value.trim())}`);
                res.innerHTML = r.items.length ? `<div class="card tight">${r.items.map((m) => `<div class="row"><span class="rb"><span class="rt">${esc(m.title)}</span><span class="rs">${esc(m.description)}</span></span><button class="pill" data-add="${esc(m.id)}">Installieren</button></div>`).join('')}</div>` : `<div class="empty">${icon('search')}<div>Nichts gefunden.</div></div>`;
                $$('[data-add]', res).forEach((b) => b.addEventListener('click', async () => {
                    if (source === 'curseforge' && !(await ask({ title: 'Modpack installieren?', text: 'Das Pack wird in den Serverordner entpackt und kann Dateien überschreiben. Mach vorher ein Backup und stopp den Server.', button: 'Installieren', danger: true, submit: async () => ({}) }))) return;
                    b.disabled = true;
                    try { toast((await api(`/servers/${id}/mods`, { method: 'POST', body: { source, id: b.dataset.add } })).message); haptic(); b.textContent = '✓'; } catch (e) { toast(e.message, true); b.disabled = false; }
                }));
            } catch (e) { res.innerHTML = `<div class="empty">${esc(e.message)}</div>`; }
        };
        $('[data-s]', body).addEventListener('submit', (e) => { e.preventDefault(); search(); });
        $$('[data-src]', body).forEach((b) => b.addEventListener('click', () => { source = b.dataset.src; $$('[data-src]', body).forEach((x) => x.classList.toggle('on', x === b)); search(); }));
        $$('[data-del]', body).forEach((b) => b.addEventListener('click', async () => { try { toast((await api(`/servers/${id}/mods/${b.dataset.del}`, { method: 'DELETE' })).message); refresh(); } catch (e) { toast(e.message, true); } }));
        search();
    }

    async function ideasScreen(el) {
        el.innerHTML = backBtn('Konto') + `<h1 class="title" style="margin-top:6px">Ideen & Wünsche</h1><p class="subtitle">Was sollen wir als Nächstes bauen?</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/ideas'); } catch (e) { return failed(body, e, refresh); }
        const tone = { open: 'var(--muted)', planned: 'var(--info)', doing: 'var(--warn)', done: 'var(--ok)', declined: 'var(--err)' };
        body.innerHTML = `<button class="btn" data-new style="margin:0 0 14px">${icon('plus')}Idee vorschlagen</button>`
            + (d.items.length ? `<div class="card tight">${d.items.map((x) => `<div class="row" style="align-items:flex-start">
                <button class="vote ${x.voted ? 'on' : ''}" data-v="${x.id}" ${x.closed ? 'disabled' : ''} aria-pressed="${x.voted}" aria-label="Voten">${icon('chevron-up')}<b>${x.votes}</b></button>
                <span class="rb"><span class="rt">${esc(x.title)}</span><span class="rs" style="color:${tone[x.status]};font-weight:600">${esc(x.status_label)}</span>
                ${x.body ? `<span class="rs">${esc(x.body)}</span>` : ''}${x.team_note ? `<span class="rs" style="color:var(--accent)">Team: ${esc(x.team_note)}</span>` : ''}</span></div>`).join('')}</div>`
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
        el.innerHTML = backBtn(name) + `<h1 class="title" style="margin-top:6px">Version & Spiel</h1><p class="subtitle">${esc(name)}</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/servers/${id}/versions`); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = (d.variable ? `<div class="card"><div class="card-label">${esc(d.variable.name)}</div><div class="mid">${esc(d.variable.value || '–')}</div><button class="btn" data-ver>Version wechseln</button>
                <div class="muted small" style="margin-top:8px">Der Server installiert die Version und startet neu, Welten bleiben. Sicherheitshalber vorher ein Backup machen.</div></div>` : '')
            + (d.games.length > 1 ? `<div class="card"><div class="card-label">Spiel</div><div class="mid">${esc(d.game || '–')}</div><button class="btn ghost" data-game>Anderes Spiel</button>
                <div class="muted small" style="margin-top:8px">Das neue Spiel wird frisch installiert. Dateien vom alten Spiel bleiben, also vorher Backup machen und aufräumen.</div></div>` : '')
            || `<div class="empty">${icon('layers')}<div>Für dieses Spiel gibt es nichts umzustellen.</div></div>`;
        const opts = Object.fromEntries((d.versions.includes(d.variable?.value) ? d.versions : [d.variable?.value, ...d.versions]).filter(Boolean).map((v) => [v, v]));
        $('[data-ver]', body)?.addEventListener('click', () => ask({ title: 'Version wechseln', fields: [['version', 'Version', 'select', d.variable.value, opts], ['current_password', 'Dein Passwort', 'password']], button: 'Wechseln',
            submit: (v) => api(`/servers/${id}/version`, { method: 'POST', body: v }) }).then((r) => r && refresh()));
        $('[data-game]', body)?.addEventListener('click', () => ask({ title: 'Anderes Spiel', text: `Tippe zur Bestätigung „${name}“.`, danger: true,
            fields: [['egg_id', 'Neues Spiel', 'select', '', Object.fromEntries(d.games.filter((g) => g.name !== d.game).map((g) => [g.id, g.name]))], ['confirm', 'Servername', 'text'], ['current_password', 'Dein Passwort', 'password']], button: 'Spiel wechseln',
            submit: (v) => api(`/servers/${id}/game`, { method: 'POST', body: { egg_id: Number(v.egg_id), confirm: v.confirm, current_password: v.current_password } }) }).then((r) => r && pop()));
    }

    /* ---------- Support ---------- */
    const ticketPill = (s, label) => `<span class="pill ${s === 'answered' ? 'info' : s === 'closed' ? '' : 'warn'}">${esc(label)}</span>`;

    async function supportScreen(el) {
        el.innerHTML = `<div class="topbar"><span></span><button class="round" type="button" data-new aria-label="Neues Ticket">${icon('plus')}</button></div>
            <h1 class="title">Support</h1><p class="subtitle">Wir antworten meist innerhalb weniger Stunden.</p><div data-body></div>`;
        $('[data-new]', el).addEventListener('click', () => push(newTicketScreen, null));
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/tickets'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.tickets.length ? `<div class="card tight">${d.tickets.map((t) => `<button class="row" data-t="${t.id}">
            <span class="ri">${icon('message-square')}</span><span class="rb"><span class="rt">${esc(t.subject)}</span><span class="rs">#${t.id}${t.server ? ' · ' + esc(t.server) : ''} · ${esc(t.last_reply || '')}</span></span>
            ${ticketPill(t.status, t.status_label)}</button>`).join('')}</div>`
            : `<div class="card"><div class="empty">${icon('life-buoy')}<div>Noch keine Tickets. Wenn etwas nicht klappt, schreib uns.</div></div><button class="btn" data-new2>${icon('plus')}Ticket erstellen</button></div>`;
        if (d.availability) body.insertAdjacentHTML('afterbegin', `<div class="card"><div class="row ${d.availability.online ? 'ok' : 'warn'}" style="padding:0"><span class="ri">${icon(d.availability.online ? 'circle-check' : 'clock')}</span><span class="rb"><span class="rt" style="color:var(--text);white-space:normal">${esc(d.availability.text)}</span></span></div></div>`);
        $$('[data-t]', body).forEach((b) => b.addEventListener('click', () => push(ticketScreen, Number(b.dataset.t))));
        $('[data-new2]', body)?.addEventListener('click', () => push(newTicketScreen, null));
        body.insertAdjacentHTML('beforeend', `<h2 class="section">Selbst nachlesen</h2><div class="card tight"><button class="row" data-help><span class="ri">${icon('file-text')}</span><span class="rb"><span class="rt">Hilfe-Center</span><span class="rs">Anleitungen und häufige Fragen</span></span><span class="chev">${icon('external-link')}</span></button></div>`);
        $('[data-help]', body).addEventListener('click', () => push(helpScreen));
    }

    async function ticketScreen(el, id) {
        el.innerHTML = backBtn('Support') + '<div data-body></div>';
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = (await api(`/tickets/${id}`)).ticket; } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<h1 class="title" style="margin-top:6px;font-size:28px">${esc(d.subject)}</h1>
            <p class="subtitle">#${d.id}${d.server ? ' · ' + esc(d.server) : ''} · ${ticketPill(d.status, d.status_label)}</p>
            <div class="msgs">${d.messages.map((m) => `<div class="msg ${m.staff ? 'staff' : 'me'}"><div class="msg-meta">${esc(m.author)} · ${esc(m.date)}</div><div class="msg-body">${esc(m.body)}</div></div>`).join('')}</div>
            <form class="composer" data-reply><textarea class="input" name="body" placeholder="${d.status === 'closed' ? 'Antworten öffnet das Ticket wieder' : 'Antwort schreiben …'}" maxlength="10000"></textarea>
            <button class="round" type="submit" aria-label="Senden">${icon('send')}</button></form>
            ${d.can_rate ? `<div class="card" style="margin-top:14px"><div class="mid" style="font-size:19px">War die Hilfe gut?</div>
                <div class="btn-row"><button class="btn ghost" data-rate="1">${icon('thumbs-up')}Ja</button><button class="btn ghost" data-rate="-1">${icon('thumbs-down')}Nein</button></div></div>`
              : d.rating ? `<p class="muted center small" style="margin-top:14px">${d.rating > 0 ? 'Danke für deine Bewertung!' : 'Danke für dein Feedback, wir schauen uns das an.'}</p>` : ''}
            <button class="btn ghost" data-close style="margin-top:14px">${d.status === 'closed' ? 'Ticket wieder öffnen' : 'Ticket schließen'}</button>`;
        el.scrollTop = el.scrollHeight;
        $('[data-reply]', body).addEventListener('submit', async (e) => {
            e.preventDefault();
            const f = e.target, v = f.body.value.trim();
            if (v.length < 2) return;
            $('button', f).disabled = true;
            try { await api(`/tickets/${id}/reply`, { method: 'POST', body: { body: v } }); haptic(); refresh(); }
            catch (ex) { toast(ex.message, true); $('button', f).disabled = false; }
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
        el.innerHTML = backBtn() + `<h1 class="title" style="margin-top:6px">Neues Ticket</h1><p class="subtitle">Beschreib kurz, was nicht klappt.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 1);
        let d;
        try { d = await api('/tickets'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<form data-f>
            <label class="field"><span>Betreff</span><input class="input" name="subject" maxlength="150" required></label>
            <label class="field"><span>Thema</span><select class="input" name="category">${Object.entries(d.categories).map(([k, v]) => `<option value="${esc(k)}" ${k === (serverId ? 'technical' : 'general') ? 'selected' : ''}>${esc(v)}</option>`).join('')}</select></label>
            ${d.servers.length ? `<label class="field"><span>Server (optional)</span><select class="input" name="server_id"><option value="">Kein bestimmter Server</option>${d.servers.map((s) => `<option value="${s.id}" ${s.id === serverId ? 'selected' : ''}>${esc(s.name)}</option>`).join('')}</select></label>` : ''}
            <label class="field"><span>Nachricht</span><textarea class="input" name="body" maxlength="10000" required></textarea></label>
            <div class="error-text" data-err></div>
            <button class="btn" type="submit">${icon('send')}Absenden</button></form>`;
        $('[data-f]', body).addEventListener('submit', async (e) => {
            e.preventDefault();
            const f = e.target, btn = $('button[type=submit]', f);
            btn.disabled = true;
            try {
                const r = await api('/tickets', { method: 'POST', body: { subject: f.subject.value.trim(), category: f.category.value, server_id: f.server_id?.value || null, body: f.body.value.trim() } });
                toast(r.message);
                stack.pop()?.el.remove();
                push(ticketScreen, r.id);
            } catch (ex) { $('[data-err]', f).textContent = ex.message; btn.disabled = false; }
        });
    }

    /* ---------- Finanzen ---------- */
    async function billingScreen(el) {
        el.innerHTML = `<div class="topbar"><span></span><button class="round" type="button" data-order aria-label="Server bestellen">${icon('plus')}</button></div>
            <h1 class="title">Finanzen</h1><p class="subtitle">Abos, Guthaben und Rechnungen</p><div data-body></div>`;
        $('[data-order]', el).addEventListener('click', () => push(shopScreen));
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/billing'); } catch (e) { return failed(body, e, refresh); }
        const cls = { active: 'ok', suspended: 'err', cancelled: 'warn', expired: '', provisioning: 'info', frozen: 'info' };
        const w = await api('/wallet').catch(() => null);
        body.innerHTML = (w ? `<div class="card wallet-card"><div class="card-label">Guthaben</div><div class="big">${esc(w.balance)}</div><div class="btn-row"><button class="btn" data-wallet>${icon('plus')}Aufladen</button><button class="btn ghost" data-wallet>Gutscheine & Freunde</button></div></div>` : '')
            + `<h2 class="section"${w ? '' : ' style="margin-top:0"'}>Abos</h2>` + (d.subscriptions.length ? d.subscriptions.map((s) => `<div class="card">
                <div style="display:flex;justify-content:space-between;gap:10px;align-items:flex-start"><div><div class="mid">${esc(s.server)}</div><div class="muted">${esc(s.plan || '')}</div></div><span class="pill ${cls[s.status] || ''}">${esc(s.status_label)}</span></div>
                <div class="split" style="margin:16px 0 0"><div><div class="card-label small">Monatlich</div><div style="font-weight:700;font-size:18px">${esc(s.monthly)}</div></div>
                <div><div class="card-label small">${s.status === 'cancelled' ? 'Läuft bis' : 'Bezahlt bis'}</div><div style="font-weight:700;font-size:18px">${esc(s.paid_until || '–')}</div></div></div>
                ${['active', 'suspended', 'frozen', 'cancelled'].includes(s.status) ? `<button class="btn ghost" data-manage="${s.id}" style="margin-top:14px">${icon('settings')}${s.test ? 'Server behalten' : 'Verwalten'}</button>` : ''}
                ${s.status === 'active' ? ''
                    : s.status === 'suspended' ? `<button class="btn" data-pay="${s.id}">Zahlung prüfen</button>`
                    : s.status === 'frozen' ? `<div class="muted small" style="margin-top:10px">Eingefroren · ${esc(s.frozen_left || '')} Restlaufzeit gespeichert</div><button class="btn" data-unfreeze="${s.id}">${icon('play')}Wieder starten</button>` : ''}
            </div>`).join('') : `<div class="card"><div class="empty">${icon('credit-card')}<div>Noch keine Abos.</div></div></div>`);
        body.insertAdjacentHTML('beforeend', `<h2 class="section">Rechnungen</h2>` + (d.invoices.length ? `<div class="card tight">${d.invoices.map((i) => `<button class="row" data-inv="${i.id}">
            <span class="ri">${icon('receipt')}</span><span class="rb"><span class="rt">${esc(i.number)}</span><span class="rs">${esc(i.date)}</span></span><span class="rv">${esc(i.free ? 'Kostenlos' : i.amount)}</span></button>`).join('')}</div>`
            : `<div class="card"><div class="empty">${icon('receipt')}<div>Noch keine Rechnungen.</div></div></div>`));
        $$('[data-inv]', body).forEach((b) => b.addEventListener('click', async () => {
            try { const { url } = await api(`/invoices/${b.dataset.inv}/link`); openExternal(url); } catch (e) { toast(e.message, true); }
        }));
        $$('[data-freeze]', body).forEach((b) => b.addEventListener('click', () => ask({ title: 'Server einfrieren?', text: 'Der Server wird ausgeschaltet und PayPal bucht nichts ab. Deine Dateien bleiben, die bezahlte Restzeit wird gespeichert. Nach spätestens 60 Tagen läuft er automatisch weiter.',
            fields: [['password', 'Dein Passwort', 'password']], button: 'Einfrieren', submit: (v) => api(`/billing/${b.dataset.freeze}/freeze`, { method: 'POST', body: v }) }).then((r) => r && refresh())));
        $$('[data-unfreeze]', body).forEach((b) => b.addEventListener('click', async () => {
            try { const r = await api(`/billing/${b.dataset.unfreeze}/unfreeze`, { method: 'POST', body: {} }); toast(r.message); haptic(); refresh(); } catch (e) { toast(e.message, true); }
        }));
        $$('[data-change]', body).forEach((b) => b.addEventListener('click', () => push(changePlanScreen, b.dataset.change)));
        $$('[data-manage]', body).forEach((b) => b.addEventListener('click', () => push(manageScreen, b.dataset.manage)));
        $$('[data-wallet]', body).forEach((b) => b.addEventListener('click', () => push(walletScreen)));
        $$('[data-pay]', body).forEach((b) => b.addEventListener('click', () => sheet(`<h3>Zahlung fehlt</h3><p>PayPal konnte die letzte Monatszahlung nicht abbuchen. Prüf in PayPal unter „Automatische Zahlungen“, ob das Zahlungsmittel noch stimmt. Sobald PayPal zahlt, läuft dein Server wieder von selbst.</p><button class="btn" data-pp>PayPal öffnen</button>`, (sh, close) => $('[data-pp]', sh).addEventListener('click', () => { close(); openExternal('https://www.paypal.com/myaccount/autopay/'); }))));
        $$('[data-cancel]', body).forEach((b) => b.addEventListener('click', () => push(manageScreen, b.dataset.cancel)));
        $$('[data-cancel-old]', body).forEach((b) => b.addEventListener('click', () => {
            const sub = d.subscriptions.find((s) => String(s.id) === b.dataset.cancel);
            sheet(`<h3>„${esc(sub.server)}“ kündigen?</h3><p>Der Server läuft bis ${esc(sub.paid_until || 'zum Ende des Zeitraums')} weiter und wird danach abgeschaltet. Bestätige mit deinem Passwort.</p>
                <form><label class="field"><span>Passwort</span><input class="input" name="password" type="password" autocomplete="current-password" required></label>
                <label class="field"><span>Grund (optional)</span><input class="input" name="reason" maxlength="200"></label><div class="error-text" data-err></div>
                <div class="btn-row"><button type="button" class="btn ghost" data-x>Abbrechen</button><button class="btn danger" type="submit">Kündigen</button></div></form>`, (sh, close) => {
                $('[data-x]', sh).addEventListener('click', close);
                $('form', sh).addEventListener('submit', async (e) => {
                    e.preventDefault();
                    const f = e.target;
                    try { const r = await api(`/billing/${sub.id}/cancel`, { method: 'POST', body: { password: f.password.value, reason: f.reason.value } }); close(); toast(r.message); refresh(); }
                    catch (ex) { $('[data-err]', sh).textContent = ex.message; }
                });
            });
        }));
    }

    /* ---------- Guthaben ---------- */
    async function walletScreen(el) {
        el.innerHTML = backBtn('Finanzen') + `<h1 class="title" style="margin-top:6px">Guthaben</h1><p class="subtitle">Abos mit Guthaben zahlen, Gutscheine, Freunde einladen.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/wallet'); } catch (e) { return failed(body, e, refresh); }
        const via = () => new Promise((resolve) => {
            if (!(d.paypal && d.stripe)) return resolve(d.stripe ? 'stripe' : 'paypal');
            let picked = null;
            sheet(`<h3>Wie möchtest du zahlen?</h3><button class="btn" data-v="paypal">PayPal</button><button class="btn ghost" data-v="stripe">${icon('credit-card')}Karte, Apple Pay, EPS …</button>`, (sh, close) => {
                $$('[data-v]', sh).forEach((b) => b.addEventListener('click', () => { picked = b.dataset.v; close(); resolve(picked); }));
            }, () => { if (!picked) resolve(null); });
        });
        const start = async (kind, v) => {
            const how = await via();
            if (!how) return null;
            const r = await api('/wallet/' + kind, { method: 'POST', body: { ...v, via: how } });
            await openExternal(r.url);
            sheet(`<h3>Bezahlung im Browser</h3><p>Schließ die Zahlung im Browser ab und komm dann zurück. Das Guthaben ist danach sofort da.</p><button class="btn" data-ok>Fertig, aktualisieren</button>`, (sh, close) => {
                $('[data-ok]', sh).addEventListener('click', () => { close(); refresh(); });
            });
            return {};
        };
        body.innerHTML = `<div class="card wallet-card"><div class="card-label">Dein Guthaben</div><div class="big">${esc(d.balance)}</div>
                ${d.paypal || d.stripe ? `<div class="chips" style="margin:12px 0 4px">${d.amounts.map((a) => `<button class="chip-btn" data-amt="${a}">${a} €</button>`).join('')}<button class="chip-btn" data-amt="">Anderer Betrag</button></div>` : '<div class="muted small">Aufladen ist gerade nicht möglich.</div>'}</div>
            <div class="card tight">
                <button class="row" data-redeem><span class="ri">${icon('star')}</span><span class="rb"><span class="rt">Gutschein einlösen</span><span class="rs">Code von einer Gutscheinkarte</span></span><span class="chev">${icon('chevron-right')}</span></button>
                ${d.paypal || d.stripe ? `<button class="row" data-gift><span class="ri">${icon('send')}</span><span class="rb"><span class="rt">Gutschein verschenken</span><span class="rs">Guthaben für den Server eines Freundes</span></span><span class="chev">${icon('chevron-right')}</span></button>` : ''}
            </div>
            <h2 class="section">Freunde einladen</h2>
            <div class="card"><div class="muted" style="margin-bottom:10px">${d.ref.has_bonus ? `Dein Freund bekommt ${esc(d.ref.welcome)}, du ${esc(d.ref.bonus)}, sobald er einen Server bezahlt.` : 'Teile deinen Link.'}${d.ref.partner ? ` Als Partner bekommst du zusätzlich ${d.ref.partner} % jeder Zahlung.` : ''}</div>
                <div class="mono small" style="word-break:break-all;margin-bottom:10px">${esc(d.ref.link)}</div>
                <div class="btn-row"><button class="btn" data-share>${icon('send')}Teilen</button><button class="btn ghost" data-copylink>${icon('copy')}Kopieren</button></div>
                <div class="split" style="margin-top:14px"><div><div class="card-label small">Registriert</div><div style="font-weight:700;font-size:18px">${d.ref.count}</div></div><div><div class="card-label small">Verdient</div><div style="font-weight:700;font-size:18px">${esc(d.ref.earned)}</div></div></div></div>
            ${d.cards.length ? `<h2 class="section">Deine Gutscheine</h2><div class="card tight">${d.cards.map((c) => `<button class="row" data-code="${esc(c.code)}" ${c.open ? '' : 'disabled'}><span class="ri">${icon('star')}</span><span class="rb"><span class="rt mono">${esc(c.code)}</span><span class="rs">${esc(c.amount)} · ${c.open ? 'gültig bis ' + esc(c.until || '') : 'eingelöst'}</span></span>${c.open ? `<span class="chev">${icon('copy')}</span>` : ''}</button>`).join('')}</div>` : ''}
            <h2 class="section">Verlauf</h2>
            ${d.history.length ? `<div class="card tight">${d.history.map((t) => `<div class="row"><span class="rb"><span class="rt">${esc(t.label)}</span><span class="rs">${esc(t.note || '')}</span><span class="rs">${esc(t.date)}</span></span><span class="rv" style="color:${t.plus ? 'var(--ok)' : 'var(--text)'}">${esc(t.amount)}</span></div>`).join('')}</div>`
                : `<div class="empty">${icon('credit-card')}<div>Noch keine Bewegungen. Lade auf, lös einen Gutschein ein oder lad Freunde ein.</div></div>`}`;
        $$('[data-amt]', body).forEach((b) => b.addEventListener('click', () => {
            if (b.dataset.amt) return start('topup', { amount: Number(b.dataset.amt) }).catch((e) => toast(e.message, true));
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
        el.innerHTML = backBtn('Finanzen') + '<div data-body></div>';
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/plans/' + id); } catch (e) { return failed(body, e, refresh); }
        const payLabel = { paypal: 'PayPal', credit: 'Guthaben', free: 'Kostenlos', test: 'Testserver' }[d.payment];
        const done = (r) => { if (r) { haptic(); refresh(); } };
        const call = async (path, method, payload) => { try { const r = await api(`/plans/${id}/${path}`, { method, body: payload || {} }); toast(r.message); haptic(); refresh(); } catch (e) { toast(e.message, true); } };
        body.innerHTML = `<h1 class="title" style="margin-top:6px">${esc(d.name)}</h1><p class="subtitle">${esc(d.plan)} · ${esc(payLabel)}</p>
            <div class="card"><div class="split"><div><div class="card-label small">${d.cancelled ? 'Läuft bis' : 'Bezahlt bis'}</div><div style="font-weight:700;font-size:18px">${esc(d.paid_until || '–')}</div></div>
                <div><div class="card-label small">${d.yearly ? 'Pro Jahr' : 'Pro Monat'}</div><div style="font-weight:700;font-size:18px">${esc(d.price)}</div></div></div>
                ${d.wallet ? `<div class="muted small" style="margin-top:12px">Dein Guthaben: ${esc(d.balance)}</div>` : ''}</div>
            ${d.payment === 'test' ? `<h2 class="section">Server behalten</h2><div class="card"><div class="muted" style="margin-bottom:12px">Wähl ein Paket. Bezahlt wird mit Guthaben; Dateien und Einstellungen bleiben.</div><button class="btn" data-keep>${icon('check')}Server behalten</button><button class="btn ghost" data-topup>Guthaben aufladen</button></div>` : ''}
            ${d.payment === 'credit' && !d.cancelled ? `<h2 class="section">Zahlung mit Guthaben</h2><div class="card tight">
                <label class="row" style="padding:12px 4px"><input type="checkbox" data-auto ${d.auto_renew ? 'checked' : ''} style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt">Automatisch verlängern</span><span class="rs">Einen Tag vor Ablauf aus dem Guthaben</span></span></label>
                ${d.price_year ? `<button class="row" data-period><span class="ri">${icon('clock')}</span><span class="rb"><span class="rt">Nächster Zeitraum: ${d.period_months >= 12 ? '12 Monate' : '1 Monat'}</span><span class="rs">1 Monat ${esc(d.price_month)} · 12 Monate ${esc(d.price_year)} (−${d.yearly_discount} %)</span></span><span class="chev">${icon('chevron-right')}</span></button>` : ''}
                ${d.can_pay_now ? `<button class="row link" data-paynow><span class="ri">${icon('credit-card')}</span><span class="rb"><span class="rt">Jetzt ${esc(d.price)} zahlen</span></span></button>` : ''}</div>` : ''}
            ${d.can_to_credit ? `<h2 class="section">Lieber mit Guthaben zahlen</h2><div class="card"><div class="muted" style="margin-bottom:12px">PayPal bucht nichts mehr ab. Deine bezahlte Zeit bleibt, danach verlängert sich das Abo aus deinem Guthaben.</div><button class="btn ghost" data-tocredit>Auf Guthaben umstellen</button></div>` : ''}
            ${d.addons.length ? `<h2 class="section">Extras</h2><div class="card tight">${d.addons.map((a) => `<button class="row" data-addon="${a.id}"><span class="ri">${icon('plus')}</span><span class="rb"><span class="rt">${esc(a.label)}</span><span class="rs">${esc(a.price)} / Monat${a.qty ? ' · gebucht: ' + a.qty + '×' : ''}</span></span><span class="chev">${icon('chevron-right')}</span></button>`).join('')}</div>` : ''}
            ${d.can_cancel ? `<h2 class="section">Kündigen</h2><div class="card tight">
                ${d.can_freeze ? `<button class="row" data-freeze><span class="ri">${icon('clock')}</span><span class="rb"><span class="rt">Pause gefällig?</span><span class="rs">Einfrieren: nichts wird abgebucht, Dateien bleiben</span></span><span class="chev">${icon('chevron-right')}</span></button>` : ''}
                ${d.offer ? `<button class="row" data-offer><span class="ri" style="color:var(--ok)">${icon('star')}</span><span class="rb"><span class="rt">${esc(d.offer)} Guthaben als Dankeschön</span><span class="rs">Bleib bei uns und wir schreiben es dir sofort gut</span></span><span class="chev">${icon('chevron-right')}</span></button>` : ''}
                <button class="row danger" data-cancel><span class="ri">${icon('x')}</span><span class="rb"><span class="rt">Abo kündigen</span></span></button></div>` : ''}`;
        $('[data-topup]', body)?.addEventListener('click', () => push(walletScreen));
        $('[data-keep]', body)?.addEventListener('click', () => ask({ title: 'Server behalten', fields: [['plan_id', 'Paket', 'select', d.keep_plans[0]?.id, Object.fromEntries(d.keep_plans.map((p) => [p.id, p.label]))], ['months', 'Zahlen für', 'select', '1', { 1: '1 Monat', 12: `12 Monate (−${d.yearly_discount} %)` }]], button: 'Behalten',
            submit: (v) => api(`/plans/${id}/keep`, { method: 'POST', body: { plan_id: Number(v.plan_id), months: Number(v.months) } }) }).then(done));
        $('[data-auto]', body)?.addEventListener('change', (e) => call('settings', 'PUT', { auto_renew: e.target.checked }));
        $('[data-period]', body)?.addEventListener('click', () => ask({ title: 'Nächster Zeitraum', fields: [['period_months', 'Zahlen für', 'select', String(d.period_months), { 1: '1 Monat – ' + d.price_month, 12: '12 Monate – ' + d.price_year }]], button: 'Speichern',
            submit: (v) => api(`/plans/${id}/settings`, { method: 'PUT', body: { period_months: Number(v.period_months) } }) }).then(done));
        $('[data-paynow]', body)?.addEventListener('click', () => call('pay-now', 'POST'));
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
        $('[data-offer]', body)?.addEventListener('click', () => call('offer', 'POST'));
        $('[data-cancel]', body)?.addEventListener('click', () => ask({ title: `„${d.name}“ kündigen?`, text: `Der Server läuft bis ${d.paid_until || 'zum Ende des Zeitraums'} weiter und wird danach abgeschaltet.`, danger: true,
            fields: [['reason_key', 'Warum kündigst du?', 'select', 'other', d.reasons], ['reason', 'Sonst noch etwas? (optional)', 'text'], ['password', 'Dein Passwort', 'password']], button: 'Kündigen',
            submit: (v) => api(`/billing/${id}/cancel`, { method: 'POST', body: v }) }).then((r) => { if (r) { pop(); refresh(); } }));
    }

    /* ---------- Team-Modus ---------- */
    async function teamScreen(el) {
        el.innerHTML = backBtn('Konto') + `<h1 class="title" style="margin-top:6px">Team</h1><p class="subtitle">Tickets, Nodes und Server auf einen Blick.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/team'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<div class="meters">
                <div class="meter"><div class="ml">Offene Tickets</div><div class="mv">${d.tickets_open}</div><div class="ms">${d.tickets_mine} für dich</div></div>
                <div class="meter"><div class="ml">Neue Abos heute</div><div class="mv">${d.new_subs_today}</div><div class="ms">${d.today ? 'Einnahmen ' + esc(d.today) : '&nbsp;'}</div></div></div>
            ${d.mrr ? `<div class="card"><div class="card-label">Monatlich wiederkehrend</div><div class="big">${esc(d.mrr)}</div></div>` : ''}
            <div class="card tight">
                <button class="row" data-tk><span class="ri">${icon('message-square')}</span><span class="rb"><span class="rt">Tickets</span><span class="rs">${d.on_duty.length ? 'Im Dienst: ' + esc(d.on_duty.join(', ')) : 'Gerade niemand im Dienst'}</span></span><span class="chev">${icon('chevron-right')}</span></button>
                <button class="row" data-sv><span class="ri">${icon('server')}</span><span class="rb"><span class="rt">Server suchen</span><span class="rs">Name, Kunde oder E-Mail · Start/Stopp</span></span><span class="chev">${icon('chevron-right')}</span></button></div>
            ${d.nodes.length ? `<h2 class="section">Nodes</h2><div class="card tight">${d.nodes.map((n) => `<div class="row ${n.up ? '' : 'err'}"><span class="ri">${icon(n.up ? 'circle-check' : 'circle-x')}</span><span class="rb"><span class="rt">${esc(n.name)}</span><span class="rs">${n.up ? `RAM ${n.memory ?? '–'} % · Speicher ${n.disk ?? '–'} %` : 'nicht erreichbar'}</span></span></div>`).join('')}</div>` : ''}`;
        $('[data-tk]', body).addEventListener('click', () => push(teamTicketsScreen));
        $('[data-sv]', body).addEventListener('click', () => push(teamServersScreen));
    }

    async function teamTicketsScreen(el, status = 'open') {
        el.innerHTML = backBtn('Team') + `<h1 class="title" style="margin-top:6px">Tickets</h1><div class="chips" style="margin:8px 0 14px">${[['open', 'Offen'], ['answered', 'Beantwortet'], ['closed', 'Zu']].map(([k, v]) => `<button class="chip-btn ${k === status ? 'on' : ''}" data-st="${k}">${v}</button>`).join('')}</div><div data-body></div>`;
        $$('[data-st]', el).forEach((b) => b.addEventListener('click', () => { pop(); push(teamTicketsScreen, b.dataset.st); }));
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/team/tickets?status=' + status); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.items.length ? `<div class="card tight">${d.items.map((t) => `<button class="row" data-t="${t.id}"><span class="ri" style="${t.priority === 'high' ? 'color:var(--err)' : ''}">${icon('message-square')}</span><span class="rb"><span class="rt">${esc(t.subject)}</span><span class="rs">#${t.id} · ${esc(t.user || '')} · ${esc(t.last)}${t.mine ? ' · dir zugewiesen' : ''}</span></span><span class="chev">${icon('chevron-right')}</span></button>`).join('')}</div>`
            : `<div class="empty">${icon('check')}<div>Nichts offen.</div></div>`;
        $$('[data-t]', body).forEach((b) => b.addEventListener('click', () => push(teamTicketScreen, Number(b.dataset.t))));
    }

    async function teamTicketScreen(el, id) {
        el.innerHTML = backBtn('Tickets') + '<div data-body></div>';
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/team/tickets/' + id); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<h1 class="title" style="margin-top:6px;font-size:26px">${esc(d.subject)}</h1><p class="subtitle">#${d.id} · ${esc(d.user.name)}${d.server ? ' · ' + esc(d.server) : ''}</p>
            ${d.user.notes || d.user.tags.length ? `<div class="card"><div class="card-label">Notizen</div>${d.user.tags.length ? `<div class="muted small">${esc(d.user.tags.join(', '))}</div>` : ''}<div style="white-space:pre-wrap">${esc(d.user.notes || '')}</div></div>` : ''}
            <div class="msgs">${d.messages.map((m) => `<div class="msg ${m.staff ? 'me' : ''}" ${m.internal ? 'style="opacity:.7;border:1px dashed var(--warn)"' : ''}><div class="small muted">${esc(m.name || '')} · ${esc(m.at)}${m.internal ? ' · intern' : ''}</div><div style="white-space:pre-wrap">${esc(m.body)}</div></div>`).join('')}</div>
            <form data-f style="margin-top:14px">
                ${d.templates.length || d.ai ? `<div class="chips" style="margin-bottom:8px">${d.ai ? '<button type="button" class="chip-btn" data-ai>KI-Vorschlag</button>' : ''}${d.templates.map((t, i) => `<button type="button" class="chip-btn" data-tpl="${i}">${esc(t.title)}</button>`).join('')}</div>` : ''}
                <label class="field"><span>Antwort</span><textarea class="input" name="body" rows="6"></textarea></label>
                <label class="row" style="padding:8px 4px"><input type="checkbox" name="internal" style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt">Interne Notiz</span></span></label>
                <label class="row" style="padding:8px 4px"><input type="checkbox" name="close" style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt">Danach schließen</span></span></label>
                <button class="btn" type="submit">${icon('send')}Senden</button></form>`;
        const f = $('[data-f]', body);
        $$('[data-tpl]', f).forEach((b) => b.addEventListener('click', () => { f.body.value = d.templates[b.dataset.tpl].body; }));
        $('[data-ai]', f)?.addEventListener('click', async (e) => {
            e.target.disabled = true; e.target.textContent = 'Schreibe …';
            try { f.body.value = (await api(`/team/tickets/${id}/draft`, { method: 'POST', body: {} })).draft; } catch (ex) { toast(ex.message, true); }
            e.target.disabled = false; e.target.textContent = 'KI-Vorschlag';
        });
        f.addEventListener('submit', async (e) => {
            e.preventDefault();
            if (f.body.value.trim().length < 2) return;
            try { toast((await api(`/team/tickets/${id}/reply`, { method: 'POST', body: { body: f.body.value, internal: f.internal.checked, close: f.close.checked } })).message); haptic(); refresh(); } catch (ex) { toast(ex.message, true); }
        });
    }

    async function teamServersScreen(el) {
        el.innerHTML = backBtn('Team') + `<h1 class="title" style="margin-top:6px">Server</h1><form data-s class="composer" style="margin:8px 0 14px"><input class="input" name="q" placeholder="Name, Kunde oder E-Mail" autocomplete="off"><button class="round" aria-label="Suchen">${icon('search')}</button></form><div data-body></div>`;
        const body = $('[data-body]', el);
        const load = async () => {
            loading(body, 2);
            try {
                const d = await api('/team/servers?q=' + encodeURIComponent($('[data-s]', el).q.value.trim()));
                body.innerHTML = d.items.length ? `<div class="card tight">${d.items.map((s) => `<button class="row" data-sv="${s.id}"><span class="ri" style="color:${s.paused ? 'var(--err)' : s.state === 'running' ? 'var(--ok)' : 'var(--muted)'}">${icon('server')}</span><span class="rb"><span class="rt">${esc(s.name)}</span><span class="rs">${esc(s.user || '?')} · ${esc(s.game || '')} · ${esc(s.node || '')}${s.paused ? ' · pausiert' : ''}</span></span><span class="chev">${icon('chevron-right')}</span></button>`).join('')}</div>` : `<div class="empty">${icon('search')}<div>Nichts gefunden.</div></div>`;
                $$('[data-sv]', body).forEach((b) => b.addEventListener('click', () => {
                    const s = d.items.find((x) => x.id === b.dataset.sv);
                    sheet(`<h3>${esc(s.name)}</h3><p>${esc(s.user || '')}</p>${['start', 'restart', 'stop', 'kill'].map((g) => `<button class="btn ${g === 'kill' ? 'danger' : g === 'start' ? '' : 'ghost'}" data-g="${g}">${{ start: 'Starten', restart: 'Neustarten', stop: 'Stoppen', kill: 'Hart stoppen' }[g]}</button>`).join('')}`, (sh, close) => {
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
    const navRow = (attr, ic, title, sub, cls = '') => `<button class="row ${cls}" ${attr}><span class="ri">${icon(ic)}</span><span class="rb"><span class="rt">${title}</span>${sub ? `<span class="rs">${sub}</span>` : ''}</span><span class="chev">${icon('chevron-right')}</span></button>`;

    async function accountScreen(el) {
        el.innerHTML = `<div class="topbar"></div><h1 class="title">Konto</h1><p class="subtitle">&nbsp;</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/me'); me = d.user; } catch (e) { return failed(body, e, refresh); }
        const u = d.user;
        $('.subtitle', el).textContent = u.email;
        body.innerHTML = `<div class="card tight"><button class="row" data-go="profile">${avatarHtml(u)}
                <span class="rb"><span class="rt">${esc(u.name)}</span><span class="rs">Kunde seit ${new Date(u.created_at).toLocaleDateString('de-AT', { month: 'long', year: 'numeric' })}</span></span><span class="chev">${icon('chevron-right')}</span></button></div>
            ${['admin', 'support'].includes(u.role) ? `<div class="card tight">${navRow('data-go="team"', 'shield-check', 'Team-Modus', 'Tickets, Nodes, Server')}</div>` : ''}
            <div class="card tight">
                ${navRow('data-go="notes"', 'bell', 'Mitteilungen', d.unread ? `${d.unread} ungelesen` : 'Alles gelesen')}
                ${navRow('data-push', 'send', desktop ? 'Windows-Benachrichtigungen' : 'Push-Mitteilungen', pushState())}
                ${navRow('data-alerts', 'alert-triangle', 'Server-Warnungen', d.server_alerts ? 'An: bei Absturz, vollem Speicher, Backup-Fehler' : 'Aus')}
            </div>
            <div class="card tight">
                ${navRow('data-go="profile"', 'user', 'Profil', 'Name, E-Mail, Bild')}
                ${navRow('data-go="address"', 'receipt', 'Rechnungsadresse', 'Steht auf deinen Rechnungen')}
                ${navRow('data-go="wallet"', 'credit-card', 'Guthaben', 'Aufladen, Gutscheine, Freunde einladen')}
                ${navRow('data-go="security"', u.two_factor ? 'shield-check' : 'shield', 'Sicherheit', u.two_factor ? 'Zwei-Faktor aktiv' : 'Zwei-Faktor ist aus')}
                ${navRow('data-go="tokens"', 'code', 'API-Zugänge & Geräte', 'Wer auf dein Konto zugreift')}
            </div>
            <div class="card tight">
                ${navRow('data-go="help"', 'file-text', 'Hilfe-Center', 'Anleitungen und häufige Fragen')}
                ${navRow('data-go="news"', 'newspaper', 'Neuigkeiten', 'Was sich zuletzt geändert hat')}
                ${navRow('data-go="ideas"', 'star', 'Ideen & Wünsche', 'Funktionen vorschlagen und voten')}
                ${navRow('data-web="/server-liste"', 'globe', 'Serverliste', 'Server unserer Kunden')}
                ${navRow('data-web="/legal/terms"', 'file-text', 'AGB')}
                ${navRow('data-web="/legal/privacy"', 'lock', 'Datenschutz')}
                ${navRow('data-web="/legal/imprint"', 'info', 'Impressum')}
            </div>
            <div class="card tight"><button class="row danger" data-out><span class="ri">${icon('log-out')}</span><span class="rb"><span class="rt">Abmelden</span></span></button></div>
            <p class="muted small center">Your Hoster App ${VERSION}</p>`;
        const screens = { notes: notificationsScreen, profile: profileScreen, address: addressScreen, security: securityScreen, tokens: tokensScreen, help: helpScreen, news: changelogScreen, ideas: ideasScreen, wallet: walletScreen, team: teamScreen };
        $$('[data-go]', body).forEach((b) => b.addEventListener('click', () => push(screens[b.dataset.go])));
        $('[data-push]', body).addEventListener('click', async () => { await setupPush(true); refresh(); });
        $('[data-alerts]', body).addEventListener('click', async () => {
            try { const r = await api('/alerts', { method: 'PUT', body: { server_alerts: !d.server_alerts } }); toast(r.message); haptic(); refresh(); } catch (e) { toast(e.message, true); }
        });
        $$('[data-web]', body).forEach((b) => b.addEventListener('click', () => openExternal(WEB + b.dataset.web)));
        $('[data-out]', body).addEventListener('click', () => ask({ title: 'Abmelden?', text: 'Du kannst dich jederzeit wieder anmelden.', button: 'Abmelden', submit: async () => ({}) }).then((r) => r && signOut()));
    }

    async function profileScreen(el) {
        el.innerHTML = backBtn('Konto') + `<h1 class="title" style="margin-top:6px">Profil</h1><p class="subtitle">&nbsp;</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/account'); } catch (e) { return failed(body, e, refresh); }
        $('.subtitle', el).textContent = d.verified ? 'E-Mail bestätigt' : 'E-Mail noch nicht bestätigt';
        body.innerHTML = `<div class="card" style="display:flex;gap:16px;align-items:center">${avatarHtml({ avatar: d.avatar, initials: (d.name || '?').slice(0, 2).toUpperCase() }, 72)}
                <div style="flex:1"><label class="btn ghost" style="margin:0 0 8px;cursor:pointer">${icon('plus')}Bild wählen<input type="file" accept="image/png,image/jpeg,image/webp" hidden data-file></label>
                ${d.avatar && !String(d.avatar).startsWith('http') ? `<button class="btn ghost" style="margin:0;color:var(--err)" data-rmpic>Bild entfernen</button>` : ''}</div></div>
            ${d.verified ? '' : `<div class="card"><div class="row warn" style="padding:0 0 10px"><span class="ri">${icon('mail')}</span><span class="rb"><span class="rt" style="color:var(--text)">Bitte bestätige deine E-Mail-Adresse</span><span class="rs">Ohne Bestätigung kannst du nichts bestellen.</span></span></div><button class="btn ghost" data-verify>Link nochmal senden</button></div>`}
            <form data-f novalidate>
                <label class="field"><span>Benutzername</span><input class="input" name="name" value="${esc(d.name)}" autocapitalize="none" maxlength="32"></label>
                <label class="field"><span>E-Mail</span><input class="input" name="email" type="email" value="${esc(d.email)}" autocapitalize="none"></label>
                <label class="row" style="padding:10px 4px"><input type="checkbox" name="changelog_mails" ${d.changelog_mails ? 'checked' : ''} style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt">Neuigkeiten per E-Mail</span><span class="rs">Wenn es neue Funktionen gibt</span></span></label>
                <label class="row" style="padding:10px 4px"><input type="checkbox" name="newsletter" ${d.newsletter ? 'checked' : ''} style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt">Newsletter</span><span class="rs">Angebote und News, höchstens ein paar Mal im Jahr</span></span></label>
                <div class="error-text" data-err></div><button class="btn" type="submit">Speichern</button></form>
            ${d.discord ? `<div class="card tight" style="margin-top:14px"><div class="row"><span class="ri">${icon('message-square')}</span><span class="rb"><span class="rt">Discord verknüpft</span><span class="rs">${esc(d.discord)}</span></span></div></div>` : ''}
            ${d.can_delete ? `<div class="card tight" style="margin-top:14px"><button class="row danger" data-del><span class="ri">${icon('circle-x')}</span><span class="rb"><span class="rt">Konto löschen</span><span class="rs">Geht erst, wenn alle Abos beendet sind</span></span></button></div>` : ''}`;
        $('[data-f]', body).addEventListener('submit', async (e) => {
            e.preventDefault();
            const f = e.target, v = { name: f.name.value.trim(), email: f.email.value.trim(), changelog_mails: f.changelog_mails.checked, newsletter: f.newsletter.checked };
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
        });
        $('[data-file]', body).addEventListener('change', async (e) => {
            const file = e.target.files[0];
            if (!file) return;
            const fd = new FormData();
            fd.append('avatar', file);
            try { const r = await apiForm('/account/avatar', fd); toast(r.message); refresh(); } catch (ex) { toast(ex.message, true); }
        });
        $('[data-rmpic]', body)?.addEventListener('click', async () => { try { const r = await api('/account/avatar', { method: 'POST', body: { remove: true } }); toast(r.message); refresh(); } catch (ex) { toast(ex.message, true); } });
        $('[data-verify]', body)?.addEventListener('click', async () => { try { toast((await api('/account/verify', { method: 'POST', body: {} })).message); } catch (ex) { toast(ex.message, true); } });
        $('[data-del]', body)?.addEventListener('click', () => ask({ title: 'Konto endgültig löschen?', text: `Dein Konto und alle Daten werden gelöscht. Rechnungen bleiben für die Buchhaltung. Tippe zur Bestätigung deinen Benutzernamen „${d.name}“.`, danger: true,
            fields: [['confirm', 'Benutzername', 'text'], ['current_password', 'Passwort', 'password']], button: 'Konto löschen',
            submit: (v) => api('/account/delete', { method: 'POST', body: v }) }).then(async (r) => { if (r) { token = null; await store.del('token'); loginScreen(); toast(r.message || 'Konto gelöscht'); } }));
    }

    async function addressScreen(el) {
        el.innerHTML = backBtn('Konto') + `<h1 class="title" style="margin-top:6px">Rechnungsadresse</h1><p class="subtitle">Steht auf deinen Rechnungen.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/account'); } catch (e) { return failed(body, e, refresh); }
        const b = d.billing;
        const f = (n, l, extra = '') => `<label class="field"><span>${l}</span><input class="input" name="${n}" value="${esc(b[n] || '')}" ${extra}></label>`;
        body.innerHTML = `<form novalidate>${f('billing_name', 'Name')}${f('billing_company', 'Firma (optional)')}${f('billing_street', 'Straße und Hausnummer')}
            <div class="split" style="margin:0">${f('billing_zip', 'PLZ', 'inputmode="numeric"')}${f('billing_city', 'Ort')}</div>
            <label class="field"><span>Land</span><select class="input" name="billing_country">${Object.entries(d.countries).map(([k, v]) => `<option value="${k}" ${k === b.billing_country ? 'selected' : ''}>${esc(v)}</option>`).join('')}</select></label>
            ${f('vat_id', 'UID-Nummer (optional, z. B. ATU12345678)', 'autocapitalize="characters"')}
            <div class="error-text" data-err></div><button class="btn" type="submit">Speichern</button></form>`;
        $('form', body).addEventListener('submit', async (e) => {
            e.preventDefault();
            const fm = e.target, v = {};
            ['billing_name', 'billing_company', 'billing_street', 'billing_zip', 'billing_city', 'billing_country', 'vat_id'].forEach((k) => (v[k] = fm.elements[k].value.trim() || null));
            try { const r = await api('/account/billing', { method: 'PUT', body: v }); toast(r.message); pop(); } catch (ex) { $('[data-err]', fm).textContent = ex.message; }
        });
    }

    function showCodes(codes) {
        sheet(`<h3>Wiederherstellungscodes</h3><p>Damit kommst du rein, wenn dein Handy weg ist. Jeder Code geht einmal. Speicher sie sicher, sie werden nur jetzt angezeigt.</p>
            <div class="card mono sel" style="columns:2;font-size:15px;line-height:1.9">${codes.map(esc).join('<br>')}</div><button class="btn" data-c>Alle kopieren</button>`, (sh) => {
            $('[data-c]', sh).addEventListener('click', () => copy(codes.join('\n')));
        });
    }

    async function securityScreen(el) {
        el.innerHTML = backBtn('Konto') + `<h1 class="title" style="margin-top:6px">Sicherheit</h1><p class="subtitle">Anmeldung und Geräte</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/security'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<div class="card tight">
                ${navRow('data-pw', 'key-round', 'Passwort ändern', 'Gilt auch fürs Game-Panel')}
                ${d.two_factor ? navRow('data-codes', 'file-text', 'Neue Wiederherstellungscodes', `${d.recovery_left} übrig`) + navRow('data-2off', 'shield', 'Zwei-Faktor ausschalten', '', 'danger')
                    : navRow('data-2on', 'shield-check', 'Zwei-Faktor einschalten', 'Mit einer Authenticator-App', 'link')}
                ${navRow('data-others', 'log-out', 'Alle anderen Geräte abmelden', 'Browser und andere Handys')}
            </div>
            ${d.passkeys.length ? `<h2 class="section">Passkeys</h2><div class="card tight">${d.passkeys.map((p, i) => navRow(`data-pk="${i}"`, 'key-round', esc(p.name), `seit ${esc(p.created)}${p.last_used ? ' · zuletzt ' + esc(p.last_used) : ''}`)).join('')}</div>
                <p class="muted small" style="margin:0 4px 14px">Neue Passkeys legst du im Browser an.</p>` : ''}
            <h2 class="section">Letzte Anmeldungen</h2><div class="card tight">${d.events.map((e) => `<div class="row ${e.ok ? '' : 'err'}"><span class="ri">${icon(e.ok ? 'circle-check' : 'circle-x')}</span>
                <span class="rb"><span class="rt">${esc(e.device)}</span><span class="rs">${esc(e.date)} · ${esc(e.ip || '')}${e.ok ? '' : ' · fehlgeschlagen'}</span></span></div>`).join('') || '<div class="empty">Noch keine.</div>'}</div>`;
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
                ${!desktop ? `<button class="btn ghost" data-open style="margin-top:0">${icon('external-link')}In Authenticator-App öffnen</button>` : ''}
                <button class="btn ghost" data-copy>${icon('copy')}Schlüssel kopieren</button><div class="mono sel center small" style="margin:8px 0 14px;color:var(--muted)">${esc(r.secret.replace(/(.{4})/g, '$1 '))}</div>
                <form><label class="field"><span>6-stelliger Code aus der App</span><input class="input mono" name="code" inputmode="numeric" maxlength="8" autocomplete="one-time-code"></label><div class="error-text" data-err></div>
                <button class="btn" type="submit">Einschalten</button></form>`, (sh, close) => {
                $('[data-open]', sh)?.addEventListener('click', () => { location.href = r.uri; });
                $('[data-copy]', sh).addEventListener('click', () => copy(r.secret));
                $('form', sh).addEventListener('submit', async (e) => {
                    e.preventDefault();
                    try { const x = await api('/security/two-factor/confirm', { method: 'POST', body: { code: e.target.code.value } }); close(); toast(x.message); showCodes(x.recovery_codes); refresh(); }
                    catch (ex) { $('[data-err]', sh).textContent = ex.message; }
                });
            });
        });
        $$('[data-pk]', body).forEach((b) => b.addEventListener('click', () => {
            const p = d.passkeys[b.dataset.pk];
            sheet(`<h3>${esc(p.name)}</h3><p>Passkey seit ${esc(p.created)}</p><button class="btn ghost" data-rn>Umbenennen</button><button class="btn danger" data-rm>Entfernen</button>`, (sh, close) => {
                $('[data-rn]', sh).addEventListener('click', () => { close(); ask({ title: 'Passkey umbenennen', fields: [['name', 'Name', 'text', p.name]], button: 'Speichern',
                    submit: (v) => api(`/security/passkeys/${p.id}`, { method: 'PATCH', body: v }) }).then((r) => r && refresh()); });
                $('[data-rm]', sh).addEventListener('click', () => { close(); ask({ title: 'Passkey entfernen?', danger: true, fields: [['current_password', 'Passwort', 'password']], button: 'Entfernen',
                    submit: (v) => api(`/security/passkeys/${p.id}/delete`, { method: 'POST', body: v }) }).then((r) => r && refresh()); });
            });
        }));
    }

    async function tokensScreen(el) {
        el.innerHTML = backBtn('Konto') + `<h1 class="title" style="margin-top:6px">API & Geräte</h1><p class="subtitle">Apps und Skripte mit Zugriff auf dein Konto</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/tokens'); } catch (e) { return failed(body, e, refresh); }
        const abil = { read: 'lesen', power: 'starten/stoppen', backups: 'Backups', app: 'App' };
        body.innerHTML = `<button class="btn" data-new style="margin:0 0 14px">${icon('plus')}API-Token erstellen</button>`
            + (d.tokens.length ? `<div class="card tight">${d.tokens.map((t, i) => `<button class="row" data-t="${i}"><span class="ri">${icon(t.app ? 'server' : 'code')}</span>
                <span class="rb"><span class="rt">${esc(t.name)}${t.current ? ' · dieses Gerät' : ''}</span><span class="rs">…${esc(t.hint)} · ${esc((t.abilities || []).map((a) => abil[a] || a).join(', '))}</span>
                <span class="rs">${t.last_used ? 'zuletzt ' + esc(t.last_used) : 'noch nie benutzt'}${t.expires ? ' · läuft ab ' + esc(t.expires) : ''}</span></span>${t.current ? '' : `<span class="chev">${icon('circle-x')}</span>`}</button>`).join('')}</div>`
            : `<div class="empty">${icon('code')}<div>Keine Zugänge.</div></div>`)
            + `<p class="muted small" style="margin:0 4px">Mit API-Tokens steuerst du deine Server aus eigenen Skripten: <span class="mono">${esc(WEB)}/api/v1</span></p>`;
        $('[data-new]', body).addEventListener('click', () => ask({ title: 'API-Token erstellen',
            fields: [['name', 'Name, z. B. „Discord-Bot“', 'text'], ['abilities', 'Darf zusätzlich zum Lesen', 'checks', [], { power: 'Server starten, stoppen, neu starten', backups: 'Backups erstellen' }],
                ['expires', 'Gültig', 'select', '90', { 30: '30 Tage', 90: '90 Tage', 365: '1 Jahr', never: 'Unbegrenzt' }], ['current_password', 'Dein Passwort', 'password']], button: 'Erstellen',
            submit: (v) => api('/tokens', { method: 'POST', body: v }) }).then((r) => {
            if (!r) return;
            refresh();
            sheet(`<h3>Dein neuer Token</h3><p>Kopier ihn jetzt, er wird nicht noch einmal angezeigt.</p><div class="card mono sel" style="overflow-wrap:anywhere;font-size:14px">${esc(r.token)}</div><button class="btn" data-c>${icon('copy')}Kopieren</button>`,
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
        el.innerHTML = backBtn() + `<h1 class="title" style="margin-top:6px">Hilfe-Center</h1><p class="subtitle">Anleitungen und häufige Fragen</p>
            <form class="composer" data-s style="margin-bottom:14px"><input class="input" name="q" placeholder="Wobei brauchst du Hilfe?" value="${esc(q)}"><button class="round" type="submit" aria-label="Suchen">${icon('chevron-right')}</button></form><div data-body></div>`;
        $('[data-s]', el).addEventListener('submit', (e) => { e.preventDefault(); const top = stack[stack.length - 1]; top.args = [e.target.q.value.trim()]; refresh(); });
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/help' + (q ? '?q=' + encodeURIComponent(q) : '')); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.groups.length ? d.groups.map((g) => `<h2 class="section">${esc(g.category)}</h2><div class="card tight">${g.articles.map((a) => navRow(`data-a="${a.id}"`, 'file-text', esc(a.title), esc(a.excerpt || ''))).join('')}</div>`).join('')
            : `<div class="empty">${icon('file-text')}<div>Nichts gefunden. Schreib uns einfach ein Ticket.</div><button class="btn ghost" data-ticket>Ticket erstellen</button></div>`;
        $$('[data-a]', body).forEach((b) => b.addEventListener('click', () => push(articleScreen, Number(b.dataset.a))));
        $('[data-ticket]', body)?.addEventListener('click', () => push(newTicketScreen, null));
    }

    async function articleScreen(el, id) {
        el.innerHTML = backBtn('Hilfe') + '<div data-body></div>';
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/help/' + id); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = `<h1 class="title" style="margin-top:6px;font-size:28px">${esc(d.title)}</h1>${d.excerpt ? `<p class="subtitle">${esc(d.excerpt)}</p>` : ''}<div class="card prose sel">${d.html}</div>
            <p class="muted center">Noch Fragen?</p><button class="btn ghost" data-ticket>Ticket erstellen</button>`;
        $$('.prose a', body).forEach((a) => a.addEventListener('click', (e) => { e.preventDefault(); openLink(a.href); }));
        $('[data-ticket]', body).addEventListener('click', () => push(newTicketScreen, null));
    }

    async function changelogScreen(el) {
        el.innerHTML = backBtn() + `<h1 class="title" style="margin-top:6px">Neuigkeiten</h1><p class="subtitle">Was sich bei Your Hoster geändert hat</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api('/changelog'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.entries.map((e) => `<div class="card"><div class="muted small">${e.version ? 'Version ' + esc(e.version) + ' · ' : ''}${esc(e.date)}</div><div class="mid" style="margin:4px 0 8px">${esc(e.title)}</div><div class="prose sel">${e.html}</div></div>`).join('')
            || `<div class="empty">${icon('newspaper')}<div>Noch keine Einträge.</div></div>`;
        $$('.prose a', body).forEach((a) => a.addEventListener('click', (e) => { e.preventDefault(); openExternal(a.href); }));
    }

    /* ---------- Bestellen ---------- */
    const specs = (p) => [p.memory ? `${(p.memory / 1024).toLocaleString('de-AT', { maximumFractionDigits: 1 })} GB RAM` : null, p.cpu ? `${p.cpu / 100} vCores` : null,
        p.disk ? `${Math.round(p.disk / 1024)} GB Speicher` : null, `${p.backups} Backups`, `${p.databases} Datenbanken`].filter(Boolean);

    async function shopScreen(el) {
        el.innerHTML = backBtn() + `<h1 class="title" style="margin-top:6px">Server bestellen</h1><p class="subtitle">Monatlich, jederzeit kündbar. Mit PayPal oder Guthaben.</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/shop'); } catch (e) { return failed(body, e, refresh); }
        const block = d.blockers.length ? `<div class="card"><div class="row warn" style="padding:0 0 10px"><span class="ri">${icon('alert-triangle')}</span><span class="rb"><span class="rt" style="color:var(--text)">Vor der ersten Bestellung</span>
            <span class="rs" style="white-space:normal">${d.blockers.includes('verify') ? 'Bestätige deine E-Mail-Adresse. ' : ''}${d.blockers.includes('billing') ? 'Trag deine Rechnungsadresse ein.' : ''}</span></span></div>
            ${d.blockers.includes('billing') ? `<button class="btn ghost" data-addr>Rechnungsadresse eintragen</button>` : ''}${d.blockers.includes('verify') ? `<button class="btn ghost" data-verify>Bestätigungslink senden</button>` : ''}</div>` : '';
        const testCard = d.test && !d.blockers.length ? `<div class="card" style="box-shadow:inset 0 0 0 2px var(--ok)"><div class="mid">Erst testen: ${d.test.hours} Stunden gratis</div>
            <div class="muted" style="margin:6px 0 12px">Ein ${esc(d.test.name)}-Server ohne Bezahlung. Danach mit Guthaben behalten oder einfach auslaufen lassen.</div><button class="btn" data-test>${icon('rocket')}Testserver starten</button></div>` : '';
        body.innerHTML = block + testCard + (d.plans.length ? d.plans.map((p) => `<div class="card" ${p.featured ? 'style="box-shadow:inset 0 0 0 2px var(--accent)"' : ''}>
                <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:10px"><div><div class="mid">${esc(p.name)}</div>${p.description ? `<div class="muted">${esc(p.description)}</div>` : ''}</div>${p.featured ? '<span class="pill info">Beliebt</span>' : ''}</div>
                <div style="margin:12px 0 6px"><span class="big" style="font-size:34px">${esc(p.price)}</span>${p.free ? '' : '<span class="muted"> / Monat</span>'}</div>
                ${p.offer ? `<div class="pill ok" style="margin-bottom:8px">${esc(p.offer)}${p.first ? ' · erster Monat ' + esc(p.first) : ''}</div>` : ''}
                <div class="muted" style="line-height:1.8">${specs(p).map(esc).join(' · ')}</div>
                ${p.yearly ? `<div class="muted small" style="margin-top:6px">oder ${esc(p.yearly)} im Jahr mit Guthaben (−${d.yearly_discount} %)</div>` : ''}
                <button class="btn" data-p="${p.id}" ${d.blockers.length || (p.free && d.free_left < 1) || (!p.free && !p.paypal && !p.credit) ? 'disabled' : ''}>${p.free && d.free_left < 1 ? 'Gratis-Server schon vergeben' : 'Auswählen'}</button></div>`).join('')
            : `<div class="empty">${icon('rocket')}<div>Gerade gibt es keine Pakete. Schau später nochmal vorbei.</div></div>`);
        $$('[data-p]', body).forEach((b) => b.addEventListener('click', () => push(planScreen, Number(b.dataset.p))));
        $('[data-test]', body)?.addEventListener('click', () => push(planScreen, d.test.plan, true));
        $('[data-addr]', body)?.addEventListener('click', () => push(addressScreen));
        $('[data-verify]', body)?.addEventListener('click', async () => { try { toast((await api('/account/verify', { method: 'POST', body: {} })).message); } catch (ex) { toast(ex.message, true); } });
    }

    async function planScreen(el, planId, test = false) {
        el.innerHTML = backBtn('Pakete') + '<div data-body></div>';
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
            <form novalidate data-f>
            <label class="field"><span>Name deines Servers</span><input class="input" name="server_name" maxlength="60" placeholder="z. B. Survival mit Freunden"></label>
            <label class="field"><span>Spiel</span><select class="input" name="egg_id">${d.games.map((g) => `<option value="${g.id}">${esc(g.name)}</option>`).join('')}</select></label>
            <div data-vars></div>
            ${d.locations.length > 1 ? `<label class="field"><span>Standort</span><select class="input" name="node_id">${d.locations.map((l) => `<option value="${l.id}">${esc(l.name)}</option>`).join('')}</select></label>` : `<input type="hidden" name="node_id" value="${d.locations[0].id}">`}
            ${!p.free && !test && p.credit ? `<label class="field"><span>Bezahlen mit · dein Guthaben: ${esc(shop.balance)}</span><select class="input" name="pay">
                ${p.paypal ? '<option value="paypal">PayPal, monatlich</option>' : ''}<option value="credit_month">Guthaben, monatlich (${esc(p.price)})</option>${p.yearly ? `<option value="credit_year">Guthaben, jährlich (${esc(p.yearly)}, −${shop.yearly_discount} %)</option>` : ''}</select></label>` : ''}
            ${p.free || test ? '' : `<label class="field" data-coupon-f><span>Gutscheincode (optional)</span><div class="composer"><input class="input" name="coupon" autocapitalize="characters" autocomplete="off"><button type="button" class="round" data-check aria-label="Prüfen">${icon('check')}</button></div></label><div class="muted small" data-cmsg style="margin:-4px 4px 12px"></div>`}
            <div class="card"><div class="card-label">Erster Monat</div><div class="mid" data-first>${esc(p.first || p.price)}</div><div class="muted small" data-monthly>${p.free ? 'Kostenlos' : 'danach ' + esc(p.price) + ' pro Monat'}</div></div>
            ${shop.terms ? `<label class="row" style="padding:10px 4px"><input type="checkbox" name="terms" style="width:22px;height:22px;accent-color:var(--accent)"><span class="rb"><span class="rt" style="font-size:15px">Ich akzeptiere die <a href="#" data-terms>AGB</a></span></span></label>` : ''}
            <div class="error-text" data-err></div>
            <button class="btn" type="submit" data-go-btn>${test ? 'Testserver starten' : p.free ? 'Gratis-Server erstellen' : 'Weiter zu PayPal'}</button></form>`;
        if (test) { $('[data-first]', body).textContent = 'Gratis'; $('[data-monthly]', body).textContent = 'Endet nach der Testzeit von selbst'; }
        const f = $('[data-f]', body);
        const renderVars = () => {
            const g = d.games.find((x) => String(x.id) === f.egg_id.value);
            $('[data-vars]', f).innerHTML = (g?.variables || []).map((v) => {
                const m = (v.rules || []).join('|').match(/in:([^|]+)/);
                const input = m ? `<select class="input" name="env.${esc(v.env)}">${m[1].split(',').map((o) => `<option ${o === v.default ? 'selected' : ''}>${esc(o)}</option>`).join('')}</select>`
                    : `<input class="input" name="env.${esc(v.env)}" value="${esc(v.default)}">`;
                return `<label class="field"><span>${esc(v.name)}${v.description ? ` <span class="small">· ${esc(v.description)}</span>` : ''}</span>${input}</label>`;
            }).join('');
        };
        renderVars();
        f.egg_id.addEventListener('change', renderVars);
        const syncPay = () => {
            if (!f.pay) return;
            const credit = f.pay.value !== 'paypal';
            $('[data-go-btn]', f).textContent = credit ? 'Mit Guthaben zahlen' : 'Weiter zu PayPal';
            const cf = $('[data-coupon-f]', f); if (cf) cf.hidden = credit;
            $('[data-first]', f).textContent = f.pay.value === 'credit_year' ? p.yearly : (p.first && !credit ? p.first : p.price);
            $('[data-monthly]', f).textContent = f.pay.value === 'credit_year' ? 'für 12 Monate, danach automatisch aus dem Guthaben' : credit ? 'pro Monat, automatisch aus dem Guthaben' : 'danach ' + p.price + ' pro Monat';
        };
        f.pay?.addEventListener('change', syncPay);
        syncPay();
        $('[data-terms]', f)?.addEventListener('click', (e) => { e.preventDefault(); openExternal(shop.terms); });
        $('[data-check]', f)?.addEventListener('click', async () => {
            const code = f.coupon.value.trim();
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
            const v = { server_name: f.server_name.value.trim(), egg_id: Number(f.egg_id.value), node_id: Number(f.node_id.value) || null, coupon: f.pay && f.pay.value !== 'paypal' ? null : (f.coupon?.value.trim() || null), terms: f.terms ? f.terms.checked : true, env: {} };
            if (f.pay) v.pay = f.pay.value;
            if (test) v.test = 1;
            $$('[name^="env."]', f).forEach((i) => (v.env[i.name.slice(4)] = i.value));
            const btn = $('button[type=submit]', f);
            btn.disabled = true;
            $('[data-err]', f).textContent = '';
            try {
                const r = await api('/shop/' + planId, { method: 'POST', body: v });
                if (r.pay) {
                    await openExternal(r.url);
                    stack.splice(0).forEach((x) => x.el.remove());
                    await showTab('billing');
                    sheet(`<h3>Bezahlung bei PayPal</h3><p>Schließ die Zahlung im Browser ab. Danach wird dein Server automatisch eingerichtet, das dauert etwa eine Minute.</p><button class="btn" data-ok>Fertig, Status prüfen</button><button class="btn ghost" data-again>PayPal nochmal öffnen</button>`, (sh, close) => {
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
        el.innerHTML = backBtn('Finanzen') + `<h1 class="title" style="margin-top:6px">Paket wechseln</h1><p class="subtitle">&nbsp;</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 2);
        let d;
        try { d = await api(`/billing/${subId}/change`); } catch (e) { return failed(body, e, refresh); }
        $('.subtitle', el).textContent = 'Aktuell: ' + (d.current || '');
        body.innerHTML = d.plans.length ? d.plans.map((p) => `<div class="card"><div class="mid">${esc(p.name)}</div><div style="margin:6px 0"><b>${esc(p.price)}</b>${p.free ? '' : ' / Monat'}</div>
            <div class="muted">${specs(p).map(esc).join(' · ')}</div><button class="btn" data-p="${p.id}">Wechseln</button></div>`).join('')
            : `<div class="empty">${icon('layers')}<div>Für dieses Spiel gibt es gerade kein anderes Paket.</div></div>`;
        $$('[data-p]', body).forEach((b) => b.addEventListener('click', () => {
            const p = d.plans.find((x) => String(x.id) === b.dataset.p);
            ask({ title: `Zu „${p.name}“ wechseln?`, text: p.free ? 'Die neuen Werte gelten sofort.' : 'PayPal fragt dich nach der Bestätigung des neuen Betrags. Die neuen Werte gelten, sobald PayPal bestätigt.', button: 'Wechseln',
                submit: (v) => api(`/billing/${subId}/change`, { method: 'POST', body: { plan_id: p.id } }) }).then(async (r) => {
                if (!r) return;
                if (r.url) { await openExternal(r.url); toast('Bestätige den Wechsel bei PayPal.'); }
                pop();
            });
        }));
    }


    async function notificationsScreen(el) {
        el.innerHTML = backBtn() + `<h1 class="title" style="margin-top:6px">Mitteilungen</h1><p class="subtitle">&nbsp;</p><div data-body></div>`;
        const body = $('[data-body]', el);
        loading(body, 3);
        let d;
        try { d = await api('/notifications'); } catch (e) { return failed(body, e, refresh); }
        body.innerHTML = d.notifications.length ? `<div class="card tight">${d.notifications.map((n, i) => `<button class="row" data-n="${i}">
            <span class="ri" style="${n.read ? 'color:var(--muted)' : ''}">${icon(window.ICONS[n.icon] ? n.icon : 'bell')}</span>
            <span class="rb"><span class="rt" style="${n.read ? '' : 'font-weight:600'}">${esc(n.title)}</span><span class="rs">${esc(n.body)}</span><span class="rs">${esc(n.date)}</span></span></button>`).join('')}</div>`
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
                await PN.addListener('pushNotificationReceived', (n) => toast(n.title || 'Neue Mitteilung'));
            }
            if (platform === 'android') { try { await PN.createChannel({ id: 'panel', name: 'Panel', importance: 4, visibility: 1 }); } catch {} }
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
        try { P.SystemBars?.setStyle({ style: 'DARK' }); } catch {}
        try {
            P.App?.addListener('backButton', () => {
                if ($('.sheet')) { $('.sheet-bg')?.click(); return; }
                if (pop()) return;
                if (tab !== 'overview' && token) return showTab('overview');
                P.App.minimizeApp ? P.App.minimizeApp() : P.App.exitApp();
            });
            P.App?.addListener('resume', () => { if (token) refresh(); });
        } catch {}
        window.addEventListener('offline', () => toast('Keine Internetverbindung', true));
        token = await store.get('token');
        try { P.SplashScreen?.hide(); } catch {}
        if (!token) return loginScreen();
        await showTab('overview');
        setupPush();
        desktopPoll();
    }

    start();
})();
