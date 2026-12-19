/* End-to-end smoke test: serves www/, mocks the panel API, walks the main screens. */
import http from 'http';
import fs from 'fs';
import path from 'path';
import puppeteer from 'puppeteer-core';
import chromium from '@sparticuz/chromium';

const ROOT = path.resolve(process.cwd(), 'www');
const PORT = 8099;
const SID = '0123456789abcdef01234567';
const results = [];
let consoleErrors = [];
const failedReqs = [];

const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.svg': 'image/svg+xml', '.json': 'application/json', '.woff2': 'font/woff2', '.jpg': 'image/jpeg' };

const server = http.createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0]);
  if (p === '/') p = '/index.html';
  const file = path.join(ROOT, p);
  if (!file.startsWith(ROOT) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); return res.end('nf'); }
  res.writeHead(200, { 'content-type': MIME[path.extname(file)] || 'application/octet-stream' });
  res.end(fs.readFileSync(file));
});
await new Promise((r) => server.listen(PORT, '127.0.0.1', r));

/* ---------------- panel API mock ---------------- */
const now = new Date();
const iso = (min) => new Date(now.getTime() + min * 60000).toISOString();
const money = (n) => n.toLocaleString('de-AT', { style: 'currency', currency: 'EUR' });

const MOCK = {
  login: { token: 'e2e-token', name: 'Test', email: 'test@example.com', message: 'Willkommen' },
  me: { unread: 2, user: { id: 1, name: 'Testspieler', email: 'test@example.com', avatar: null, initials: 'TE', role: 'support', created_at: '2024-03-01', two_factor: false, verified: true } },
  overview: { greeting: 'Guten Morgen, Testspieler', unread: 2, welcome: null, hints: [], monthly: '9,99 €', next_payment: null, status: null, news: null, servers: [{ id: SID, name: 'Survival Freunde', game: 'Minecraft', plan: 'Starter', location: 'Wien', state: 'running', players: 3, last_state: 3, ready: true, suspended: false, can: { power: true } }],
    server_total: 1, server_running: 1, server_offline: 0, unread: 2, tickets_open: 1, active_subscriptions: 1, monthly_total: 9.99,
    servers_ready: [{ id: SID, name: 'Survival Freunde', game: 'Minecraft', plan: 'Starter', location: 'Wien', state: 'running', players: 3, owner: true, ready: true, suspended: false, can: { power: true } }] },
  servers: { servers: [{ id: SID, name: 'Survival Freunde', game: 'Minecraft', plan: 'Starter', location: 'Wien', state: 'running', players: 3, last_state: 3, ready: true, owner: true, owner_name: null, suspended: false, backups_limit: 3, databases_limit: 1, panel_url: 'https://panel.example', can: { power: true, backups: true, databases: true, settings: true, panel: true, owner: true }, game_label: 'Minecraft', icon: null }], pending: [], shared: [] },
  [`server:${SID}`]: { server: { id: SID, name: 'Survival Freunde', game: 'Minecraft', location: 'Wien', state: 'running', players: 3, last_state: 3, ready: true, owner: true, suspended: false, backups_limit: 3, databases_limit: 1, panel_url: 'https://panel.example', owner_name: 'Testspieler', can: { power: true, backups: true, databases: true, settings: true, panel: true, owner: true } },
    can: { power: true, backups: true, databases: true, settings: true, panel: true, owner: true } },
  [`status:${SID}`]: { state: 'running', address: 'mc.example.at:25565', players: { online: 3, max: 20, names: ['Alex', 'Steve', 'Herobrine'] },
    cpu: { used: 12.5, limit: 400 }, memory: { used: 2048, limit: 6144 }, disk: { used: 3500, limit: 10240 }, uptime: 3600, net: { rx: 12345, tx: 67890 } },
  [`history:${SID}`]: { cpu_limit: 400, memory_limit: 6144, points: Array.from({ length: 40 }, (_, i) => ({ t: now.getTime() - (40 - i) * 3600000, cpu: 5 + (i % 9) * 4, mem: 1800 + (i % 7) * 150, players: i % 6 })) },
  [`tools:${SID}`]: { minecraft: 'paper', mods: 'plugin', can: { settings: true, owner: true }, games: [] },
  [`members:${SID}`]: { items: [{ id: 5, name: 'Buddy', email: 'b@example.com', accepted: true, permissions: ['power'] }, { id: 6, name: null, email: 'c@example.com', accepted: false, permissions: [] }] },
  [`backups:${SID}`]: { limit: 3, items: [{ uuid: 'b1', name: 'vor Update', size: 1536, created: iso(-120), done: true, ok: true, locked: false }, { uuid: 'b2', name: 'täglich', size: 1600, created: iso(-480), done: true, ok: true, locked: true }] },
  [`databases:${SID}`]: { limit: 1, items: [{ id: 9, name: 'mc_panel', host: 'db.example.at', user: 'mc_panel_x', password: 'secret123', remote: '%' }] },
  [`startup:${SID}`]: { command: 'java -Xmx4G -jar paper.jar', variables: [{ env: 'MINECRAFT_VERSION', name: 'Minecraft-Version', value: '1.21.1', description: 'Spielversion', editable: true, rules: 'required|regex:/^[0-9.]+$/' }, { env: 'EULA', name: 'EULA', value: 'true', description: null, editable: false, rules: 'required' }] },
  [`players:${SID}`]: { can: true, whitelist_on: true, whitelist: ['Alex', 'Steve'], ops: ['Alex'], banned: [] },
  [`schedules:${SID}`]: { items: [{ id: 2, name: 'Neustart nachts', when: 'täglich 04:00', tasks: ['warn', 'restart'], next: iso(600), active: true, type: 'restart', time: '04:00', day: '*' }] },
  [`properties:${SID}`]: { fields: [{ key: 'difficulty', label: 'Schwierigkeit', value: 'normal', type: 'select', options: { peaceful: 'Friedlich', easy: 'Leicht', normal: 'Normal', hard: 'Schwer' }, help: null }, { key: 'pvp', label: 'PvP', value: 'true', type: 'bool', help: 'Spieler dürfen sich bekämpfen' }, { key: 'max_players', label: 'Max. Spieler', value: '20', type: 'number', help: null }, { key: 'motd', label: 'MOTD', value: 'Willkommen!', type: 'string', help: 'Text in der Serverliste' }] },
  [`page:${SID}`]: { public: true, url: 'https://yourhoster.at/s/survival', widget: 'https://yourhoster.at/s/survival/widget', views: 1234, votes: 56, list_enabled: true, all_tags: ['pvp', 'survival', 'minigames', 'creative', 'roleplay', 'factions', 'skyblock'],
    base: 'yourhoster.at/s/', subdomain: { domain: 'yourhoster.at', value: 'survival', minecraft: true }, page: { slug: 'survival', tagline: 'Freundlicher Survival-Server', description: 'PvP, Events und mehr.', tags: ['pvp', 'survival'], color: '#3d6bff', discord_url: 'https://discord.gg/x', website_url: null, enabled: true, listed: true } },
  [`mods:${SID}`]: { installed: [{ id: 'luckperms', name: 'LuckPerms', version: '5.4', status: 'ok', removable: true }], modpacks: true },
  [`mods:search:${SID}`]: { items: [{ id: 'worldedit', title: 'WorldEdit', description: 'Welt schnell bearbeiten' }, { id: 'coreprotect', title: 'CoreProtect', description: 'Alles auditieren' }] },
  [`versions:${SID}`]: { game: 'Minecraft', game_label: 'Minecraft Paper', variable: { name: 'Version', value: '1.21.1', env: 'MINECRAFT_VERSION' }, versions: ['1.21.1', '1.21', '1.20.6'], games: [{ id: 12, name: 'Minecraft Paper' }, { id: 13, name: 'Minecraft Vanilla' }] },
  tickets: { tickets: [{ id: 42, subject: 'Server startet nicht', status: 'answered', status_label: 'Beantwortet', server: 'Survival Freunde', last_reply: 'heute', unread: 1 }, { id: 41, subject: 'Rechnung frage', status: 'open', status_label: 'Offen', server: null, last_reply: 'gestern', unread: 0 }],
    categories: { general: 'Allgemein', technical: 'Technisch', billing: 'Rechnung', plugin: 'Plugin-Problem', request: 'Anfrage', other: 'Sonstiges' }, servers: [{ id: SID, name: 'Survival Freunde' }], availability: { online: true, text: 'Support ist gerade da — wir antworten meist innerhalb weniger Stunden.' } },
  ticket: { id: 42, subject: 'Server startet nicht', status: 'answered', status_label: 'Beantwortet', server: 'Survival Freunde', can_rate: true, rating: null,
    messages: [{ author: 'Testspieler', date: '18.12.2026 09:00', body: 'Mein Server geht nicht mehr an.', staff: false }, { author: 'Support – Lena', date: '18.12.2026 09:30', body: 'Wir schauen drauf, gib uns eine Minute.', staff: true }] },
  billing: { balance: '0,00 €', subscriptions: [{ id: 7, server: 'Survival Freunde', plan: 'Minecraft Starter', status: 'active', status_label: 'Aktiv', monthly: money(9.99), paid_until: '01.01.2027', yearly: false, test: false, can_cancel: true, can_freeze: true, can_to_credit: false }],
    invoices: [{ id: 100, number: '2026-0042', date: '01.12.2026', amount: money(9.99), free: false }] },
  wallet: { balance: '12,50 €', min: 1, amounts: [5, 10, 25, 50], paypal: true, stripe: true, cards: [{ code: 'ABC123', amount: money(10), open: true, until: '31.12.2026' }],
    ref: { link: 'https://yourhoster.at/r/TEST123', has_bonus: true, welcome: money(5), bonus: money(5), partner: null, count: 3, earned: money(15) },
    history: [{ label: 'Guthaben gekauft', note: 'PayPal', date: '01.12.2026', amount: '+ ' + money(20), plus: true }, { label: 'Abo bezahlt', note: 'Survival Freunde', date: '01.12.2026', amount: '− ' + money(9.99), plus: false }] },
  plan: { id: 7, name: 'Survival Freunde', plan: 'Minecraft Starter', payment: 'paypal', paid_until: '01.01.2027', price: money(9.99), yearly: false, can_cancel: true, can_freeze: true, can_to_credit: false, can_pay_now: true, auto_renew: true, addons: [{ id: 3, label: 'Mehr RAM (2 GB)', price: money(3), qty: 0, max: 3 }], wallet: false, balance: null, offer: null, cancel: false, offer_text: null, reasons: { other: 'Sonstiges', price: 'Zu teuer', missing: 'Funktionen fehlen' } },
  shop: { balance: '12,50 €', paypal: true, credit: true, yearly_discount: 20, terms: 'https://yourhoster.at/legal/terms', free_left: 1, blockers: [],
    plans: [{ id: 1, name: 'Gratis', price: '0,00 €', free: true, featured: false, memory: 2048, cpu: 100, disk: 5120, backups: 1, databases: 1, first: null, yearly: null, credit: true, paypal: false, offer: null },
      { id: 2, name: 'Starter', price: money(4.99), free: false, featured: true, memory: 4096, cpu: 200, disk: 10240, backups: 3, databases: 2, first: money(2.99), yearly: money(47.9), credit: true, paypal: true, offer: '−40 % im ersten Monat' }] },
  [`shop:plan`]: { plan: { id: 2, name: 'Starter', price: money(4.99), first: money(2.99), yearly: money(47.9), credit: true, paypal: true, free: false },
    games: [{ id: 15, name: 'Minecraft', variables: [{ env: 'MC_VERSION', name: 'Version', description: 'Spielversion', default: '1.21.1', rules: ['required', 'in:1.21.1,1.21,1.20.6'] }, { env: 'SERVER_TYPE', name: 'Typ', description: null, default: 'paper', rules: ['required', 'in:paper,folia,purpur'] }] },
      { id: 16, name: 'Valheim', variables: [{ env: 'WORLD', name: 'Welt', description: null, default: 'Midgard', rules: ['required'] }] }],
    locations: [{ id: 3, name: 'Wien' }, { id: 4, name: 'Frankfurt' }] },
  ideas: { items: [{ id: 1, title: 'Discord-Verknüpfung', body: 'Status im Discord-Server zeigen', votes: 12, voted: false, status: 'planned', status_label: 'Geplant', team_note: 'Kommt im Januar', closed: false }, { id: 2, title: 'Mehr Speicher', body: null, votes: 5, voted: true, status: 'open', status_label: 'Offen', team_note: null, closed: false }] },
  security: { two_factor: false, recovery_left: 0, passkeys: [], events: [{ device: 'Chrome · iPhone', date: '18.12.2026 10:00', ip: '1.2.3.4', ok: true }, { device: 'Unbekannt', date: '17.12.2026 22:00', ip: '9.9.9.9', ok: false }] },
  tokens: { tokens: [{ id: 1, name: 'Discord-Bot', hint: 'ab12', abilities: ['read', 'power'], last_used: 'gestern', expires: '18.03.2027', current: false, app: false }, { id: 2, name: 'App auf diesem Gerät', hint: 'zz99', abilities: ['read', 'power', 'backups', 'app'], last_used: 'gerade eben', expires: null, current: true, app: true }] },
  account: { name: 'Testspieler', email: 'test@example.com', avatar: null, changelog_mails: true, newsletter: false, verified: true, can_delete: true, discord: 'Test#1234', two_factor: false, billing: { billing_name: 'Max Mustermann', billing_company: '', billing_street: 'Hauptstraße 1', billing_zip: '1010', billing_city: 'Wien', billing_country: 'AT', vat_id: '' }, countries: { AT: 'Österreich', DE: 'Deutschland', CH: 'Schweiz' } },
  help: { groups: [{ category: 'Erste Schritte', articles: [{ id: 10, title: 'Server starten und beitreten', excerpt: 'In 3 Schritten im Spiel' }, { id: 11, title: 'Backup anlegen', excerpt: 'Sicherheit vor Updates' }] }, { category: 'Abrechnung', articles: [{ id: 12, title: 'Guthaben aufladen', excerpt: 'PayPal und Gutscheine' }] }] },
  article: { id: 10, title: 'Server starten und beitreten', excerpt: 'In 3 Schritten im Spiel', html: '<p>Tippe auf <b>Start</b> und trage danach die Adresse <code>mc.example.at</code> ein.</p>' },
  changelog: { entries: [{ version: '1.9', date: '15.12.2026', title: 'Zeitpläne für alle', html: '<p>Auto-Neustart und Auto-Backup gibt es jetzt in jeder App.</p>' }, { version: null, date: '02.12.2026', title: 'Schnellere Konsole', html: '<p>Live-Ausgabe läuft jetzt flüssiger.</p>' }] },
  notifications: { notifications: [{ id: 1, title: 'Backup fertig', body: '„täglich“ wurde erstellt', date: 'heute 04:03', url: '/servers/' + SID, icon: 'check', read: false }, { id: 2, title: 'Antwort auf #42', body: 'Support hat geantwortet', date: 'gestern', url: '/tickets/42', icon: 'message-square', read: false }] },
  team: { tickets_open: 5, tickets_mine: 2, new_subs_today: 3, today: money(29.97), mrr: money(1234), on_duty: ['Lena', 'Sam'], nodes: [{ id: 1, name: 'AT-VIE-01', up: true, memory: 61, disk: 44 }, { id: 2, name: 'DE-FRA-01', up: false, memory: null, disk: null }] },
  'team:tickets': { items: [{ id: 44, subject: 'Plugin kaputt', user: 'Alex', last: 'vor 5 Min', priority: 'high', mine: true }, { id: 45, subject: 'Frage zu Rechnung', user: 'Sam', last: 'vor 1 Std', priority: 'normal', mine: false }] },
  'team:servers': { items: [{ id: SID, name: 'Survival Freunde', user: 'Alex', game: 'Minecraft', node: 'AT-VIE-01', state: 'running', paused: false }] },
};

const HELP = {
  'POST:/login': MOCK.login,
  'GET:/me': MOCK.me,
  'GET:/overview': MOCK.overview,
  'GET:/servers': MOCK.servers,
  'GET:/notifications': MOCK.notifications,
  'POST:/notifications/read': { ok: true },
  'GET:/billing': MOCK.billing,
  'GET:/wallet': MOCK.wallet,
  'GET:/plans/7': MOCK.plan,
  'GET:/tickets': MOCK.tickets,
  'GET:/tickets/42': { ticket: MOCK.ticket },
  'GET:/team': MOCK.team,
  'GET:/team/tickets/44': { id: 44, subject: 'Plugin kaputt', server: 'Survival Freunde', ai: true, templates: [{ title: 'Standard-Antwort', body: 'Hallo! Wir schauen uns das an.' }], user: { name: 'Alex', notes: 'Kunde seit 2024', tags: ['vip', 'lange dabei'] }, messages: [{ name: 'Alex', at: '18.12.2026 10:00', body: 'Mein CoreProtect-Plugin startet nicht mehr.', staff: false, internal: false }] },
  'GET:/team/tickets?status=open': { items: MOCK['team:tickets'].items },
  'GET:/team/tickets?status=answered': { items: [] },
  'GET:/team/tickets?status=closed': { items: [] },
  'GET:/team/servers?q=': MOCK['team:servers'],
  'GET:/ideas': MOCK.ideas,
  'GET:/security': MOCK.security,
  'GET:/tokens': MOCK.tokens,
  'GET:/account': MOCK.account,
  'GET:/help': MOCK.help,
  'GET:/help/10': MOCK.article,
  'GET:/changelog': MOCK.changelog,
  'GET:/shop': MOCK.shop,
  'GET:/shop/2': { ...MOCK['shop:plan'], plan: { ...MOCK['shop:plan'].plan, id: 2 } },
  'GET:/shop/1': { ...MOCK['shop:plan'], plan: { ...MOCK['shop:plan'].plan, id: 1, name: 'Gratis', price: '0,00 €', free: true, first: null, yearly: null, paypal: false } },
  'GET:/shop/1/test': { ...MOCK['shop:plan'], plan: { ...MOCK['shop:plan'].plan, id: 1, free: true, paypal: false, credit: true, first: null } },
  'GET:/billing/7/change': { current: 'Minecraft Starter', plans: [{ id: 8, name: 'Minecraft Pro', price: money(19.99), memory: 8192, cpu: 400, disk: 20480, backups: 5, databases: 3 }, { id: 9, name: 'Minecraft Free', price: money(0), free: true, memory: 2048, cpu: 100, disk: 5120, backups: 1, databases: 1 }] },
};

function mockApi(method, url) {
  const u = new URL(url);
  let p = u.pathname.replace('/api/v1/app', '');
  const q = u.search;
  const key = `${method}:${p}`;
  if (HELP[key + q] !== undefined) return HELP[key + q];
  if (HELP[key] !== undefined) return HELP[key];
  if (HELP[`${method}:${p}${q}`] !== undefined) return HELP[`${method}:${p}${q}`];
  if (p === '/server-status') return MOCK.overview.servers;
  let m;
  if ((m = p.match(/^\/servers\/([0-9a-z]+)\/(\w+)/))) {
    const sub = m[2];
    const base = `${sub}:${m[1]}`;
    if (sub === 'history') return MOCK[`history:${m[1]}`];
    if (sub === 'status') return MOCK[`status:${m[1]}`];
    if (sub === 'tools') return MOCK[`tools:${m[1]}`];
    if (sub === 'mods') return q.includes('search') ? MOCK[`mods:search:${m[1]}`] : MOCK[`mods:${m[1]}`];
    if (MOCK[base] !== undefined) return MOCK[base];
  }
  if ((m = p.match(/^\/servers\/([0-9a-z]+)$/))) return MOCK[`server:${m[1]}`];
  if ((m = p.match(/^\/servers\/([0-9a-z]+)\/(power|command|name|reinstall|leave|world-reset|version|game|properties|page|address|players|backups|databases|members|schedules|startup)$/))) {
    if (m[2] === 'backups' || m[2] === 'databases' || m[2] === 'members') return { message: 'ok' };
    return { message: 'Gespeichert' };
  }
  if (/^\/servers\/[0-9a-z]+\/backups\/[^/]+/.test(p)) return { message: 'ok' };
  if (/^\/servers\/[0-9a-z]+\/databases\/[^/]+/.test(p)) return { message: 'ok' };
  if (/^\/servers\/[0-9a-z]+\/members\/[^/]+/.test(p)) return { message: 'ok' };
  if (/^\/servers\/[0-9a-z]+\/schedules\/[^/]+/.test(p)) return { message: 'ok' };
  if (p === '/tickets' && method === 'POST') return { id: 99, message: 'Ticket erstellt' };
  if (/^\/tickets\/\d+\/reply$/.test(p)) return { message: 'Gesendet' };
  if (/^\/tickets\/\d+\/rate$/.test(p)) return { message: 'Danke!' };
  if (/^\/tickets\/\d+\/close$/.test(p)) return { message: 'Geschlossen' };
  if (/^\/plans\/\d+\/(keep|settings|addon|pay-now|to-credit|offer)$/.test(p)) return { message: 'Gespeichert' };
  if (/^\/billing\/\d+\/(freeze|unfreeze|cancel)$/.test(p)) return { message: 'Erledigt' };
  if (/^\/billing\/\d+\/change$/.test(p) && method === 'POST') return { message: 'Wechsel eingeleitet' };
  if (/^\/shop\/\d+\/coupon$/.test(p)) return { ok: true, first: money(1.99), monthly: money(4.99), message: 'Gutschein: −1 €' };
  if (p === '/account' || p === '/account/billing' || p === '/account/avatar') return { message: 'Gespeichert' };
  if (p === '/security/password' || p === '/security/logout-others') return { message: 'Erledigt' };
  if (p === '/security/two-factor') return { secret: 'JBSWY3DPEHPK3PXP', uri: 'otpauth://totp/YourHoster:test?secret=JBSWY3DPEHPK3PXP&issuer=YourHoster' };
  if (p === '/security/two-factor/confirm') return { message: 'Zwei-Faktor an', recovery_codes: ['AAAA-BBBB', 'CCCC-DDDD'] };
  if (p === '/tokens' && method === 'POST') return { token: 'yh_pat_test_token_123', message: 'erstellt' };
  if (p === '/push') return { message: 'ok' };
  if (p === '/alerts') return { message: 'Gespeichert' };
  if (p === '/team/tickets/44/draft') return { draft: 'Hallo, wir kümmern uns darum.' };
  if (/^\/team\/tickets\/\d+\/reply$/.test(p)) return { message: 'Antwort gesendet' };
  if (/^\/team\/servers\/[^/]+\/power$/.test(p)) return { message: 'Signal gesendet' };
  if (p === '/overview-compact') return MOCK.overview.servers;
  return null;
}

/* ---------------- browser ---------------- */
const exePath = await chromium.executablePath();
const browser = await puppeteer.launch({
  executablePath: exePath,
  args: [...chromium.args, '--no-sandbox', '--disable-dev-shm-usage'],
  headless: true,
  defaultViewport: { width: 390, height: 844, isMobile: true, hasTouch: true },
});
const page = await browser.newPage();
page.on('console', (m) => { if (m.type() === 'error') consoleErrors.push(m.text() + ' @ ' + m.location()?.url); });
page.on('pageerror', (e) => consoleErrors.push('PAGEERROR: ' + e.message));
page.on('requestfailed', (r) => failedReqs.push(r.url() + ' ' + r.failure()?.errorText));
await page.setRequestInterception(true);
page.on('request', (req) => {
  const url = req.url();
  if (url.startsWith('https://yourhoster.at/api/v1/app')) {
    const data = mockApi(req.method(), url);
    if (data !== null) {
      return req.respond({ status: 200, contentType: 'application/json', headers: { 'access-control-allow-origin': '*' }, body: JSON.stringify(data) });
    }
    return req.respond({ status: 404, contentType: 'application/json', headers: { 'access-control-allow-origin': '*' }, body: JSON.stringify({ error: 'Not Found', message: 'mock missing: ' + url }) });
  }
  if (url.startsWith('http://127.0.0.1:' + PORT)) return req.continue();
  return req.respond({ status: 200, contentType: 'application/json', body: JSON.stringify({}) });
});

page.on('response', (r) => { if (r.status() === 404) consoleErrors.push('HTTP404: ' + r.url()); });
const shot = async (name) => { await page.screenshot({ path: `test/shots/${name}.png` }); results.push(name); };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const q = (sel) => page.$(sel);
const qa = (sel) => page.$$(sel);
const clickText = async (text, scope = 'ion-item, ion-button') => {
  const ok = await page.evaluate((t, s) => {
    const els = [...document.querySelectorAll(s)];
    const el = els.find((e) => (e.textContent || '').replace(/\s+/g, ' ').includes(t));
    if (el) { el.click(); return true; }
    return false;
  }, text, scope);
  if (!ok) throw new Error('clickText not found: ' + text);
};
const errorsHere = () => [...consoleErrors];

fs.mkdirSync('test/shots', { recursive: true });

console.log('== login screen ==');
await page.goto(`http://127.0.0.1:${PORT}/`, { waitUntil: 'networkidle0' });
await page.waitForSelector('ion-input[name="email"]', { timeout: 15000 });
await wait(500);
await shot('01-login');

console.log('== login -> overview ==');
await page.type('ion-input[name="email"] input', 'test@example.com');
await page.type('ion-input[name="password"] input', 'geheim123');
await clickText('Anmelden', 'ion-button');
await page.waitForSelector('h1.title', { timeout: 15000 });
await wait(1500);
await shot('02-overview');

console.log('== tab: services ==');
await clickText('Dienste', 'ion-tab-button');
await wait(1200);
await shot('03-services');

console.log('== server detail ==');
await clickText('Survival Freunde', 'ion-item');
await wait(2000);
await shot('04-server');
const serverChecks = await page.evaluate(() => ({
  state: document.querySelector('[data-st]')?.textContent,
  cpu: document.querySelector('[data-m="cpu"]')?.textContent,
  addr: document.querySelector('[data-addr-v]')?.textContent,
  rows: [...document.querySelectorAll('[data-body] ion-item.row .rt')].map((e) => e.textContent),
}));
console.log('server checks:', JSON.stringify(serverChecks));

console.log('== subscreens ==');
for (const [label, shotName] of [['Live-Konsole', '05-console'], ['Backups', '06-backups'], ['Spieler', '07-players'], ['Startparameter', '08-startup'], ['Mitglieder', '09-members'], ['Zeitpläne', '10-schedules'], ['Minecraft-Einstellungen', '11-props'], ['Öffentliche Seite', '12-page'], ['Plugins', '13-mods'], ['Version & Spiel', '14-version'], ['Umbenennen', '15-rename-sheet']]) {
  try {
    await clickText(label, 'ion-item.row, ion-button');
    await wait(1400);
    await shot(shotName);
    await page.evaluate(() => { document.querySelector('ion-modal, ion-alert') && (document.querySelector('ion-modal').isOpen = false); });
    await wait(300);
    await page.evaluate(() => { const b = [...document.querySelectorAll('[data-back]')]; b[b.length - 1]?.click(); }); await wait(700);
    if (!(await page.$('[data-st]'))) { // went too far, re-open server
      await clickText('Survival Freunde', 'ion-item'); await wait(1500);
    }
  } catch (e) { console.log('subscreen FAIL', label, e.message); }
}

console.log('== support ==');
await page.evaluate(() => { window.__stack = null; });
await page.goto(`http://127.0.0.1:${PORT}/`, { waitUntil: 'networkidle0' }).catch(() => {});
// navigate via tabs instead (SPA state kept only if page not reloaded — reload resets, so redo login)
await page.waitForSelector('ion-input[name="email"]', { timeout: 8000 }).catch(() => {});
if (await page.$('ion-input[name="email"]')) {
  await page.type('ion-input[name="email"] input', 'test@example.com');
  await page.type('ion-input[name="password"] input', 'geheim123');
  await clickText('Anmelden', 'ion-button');
  await page.waitForSelector('h1.title', { timeout: 15000 });
  await wait(1200);
}
await clickText('Support', 'ion-tab-button');
await wait(1200);
await shot('16-support');
await clickText('Server startet nicht', 'ion-item');
await wait(1200);
await shot('17-ticket');
await page.evaluate(() => document.querySelector('[data-back]')?.click());
await wait(600);
await page.evaluate(() => document.querySelector('[data-new]')?.click());
await wait(1000);
await shot('18-new-ticket');
await page.evaluate(() => document.querySelector('[data-back]')?.click());
await wait(600);

console.log('== billing ==');
await clickText('Finanzen', 'ion-tab-button');
await wait(1500);
await shot('19-billing');
await clickText('Verwalten', 'ion-button');
await wait(1400);
await shot('20-manage');
await page.evaluate(() => document.querySelector('[data-back]')?.click());
await wait(600);
await clickText('Aufladen', 'ion-button');
await wait(1400);
await shot('21-wallet');
await page.evaluate(() => document.querySelector('[data-back]')?.click());
await wait(600);
await page.evaluate(() => document.querySelector('[data-order]')?.click());
await wait(1400);
await shot('22-shop');
await page.evaluate(() => document.querySelector('[data-back]')?.click());
await wait(600);

console.log('== account ==');
await clickText('Konto', 'ion-tab-button');
await wait(1400);
await shot('23-account');
for (const [label, shotName] of [['Profil', '24-profile'], ['Rechnungsadresse', '25-address'], ['Sicherheit', '26-security'], ['API', '27-tokens'], ['Ideen', '28-ideas'], ['Team-Modus', '29-team'], ['Mitteilungen', '30-notifications'], ['Neuigkeiten', '31-changelog'], ['Hilfe-Center', '32-help']]) {
  try {
    await clickText(label, 'ion-item.row');
    await wait(1200);
    await shot(shotName);
    await page.evaluate(() => { const b = [...document.querySelectorAll('[data-back]')]; b[b.length - 1]?.click(); }); await wait(700);
  } catch (e) { console.log('account FAIL', label, e.message); }
}

console.log('== team ==');
try {
  await clickText('Team-Modus', 'ion-item.row');
  await wait(1200);
  await shot('29-team');
  await page.evaluate(() => document.querySelector('[data-tk]')?.click());
  await wait(1200);
  await shot('33-team-tickets');
  await page.evaluate(() => [...document.querySelectorAll('ion-item.row')].find(i => i.textContent.includes('Plugin kaputt'))?.click());
  await wait(1200);
  await shot('34-team-ticket');
} catch (e) { console.log('team FAIL', e.message); }

consoleErrors = consoleErrors.filter((e) => !e.includes('/console'));
const summary = {
  shots: results.length,
  consoleErrors,
  failedReqs: failedReqs.filter((u) => !u.includes('favicon')),
  serverChecks,
};
console.log('SUMMARY ' + JSON.stringify(summary, null, 2));
await browser.close();
server.close();
process.exit(consoleErrors.length ? 1 : 0);
