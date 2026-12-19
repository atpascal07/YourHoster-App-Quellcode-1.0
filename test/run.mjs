/* Test-Harness: startet einen statischen Server auf www/ und lädt eine Seite mit Chromium.
   Aufruf: node test/run.mjs <page.html> [screenshot.png] [--click sel]...
   Env: LD_LIBRARY_PATH=/tmp/al2023-libs/lib */
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, '..', 'www');
const page = process.argv[2] || '_probe.html';
const shot = process.argv[3] && !process.argv[3].startsWith('--') ? process.argv[3] : null;
const clicks = process.argv.filter((a, i) => a === '--click').map((_, idx) => process.argv[process.argv.indexOf('--click') + idx * 2 + 1]).length ? [] : [];
// simpler: parse --click pairs
const actions = [];
for (let i = 0; i < process.argv.length; i++) {
  if (process.argv[i] === '--click') actions.push({ type: 'click', sel: process.argv[i + 1] });
  if (process.argv[i] === '--fill') actions.push({ type: 'fill', sel: process.argv[i + 1], value: process.argv[i + 2] });
  if (process.argv[i] === '--wait') actions.push({ type: 'wait', ms: parseInt(process.argv[i + 1], 10) });
}

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.json': 'application/json', '.woff2': 'font/woff2' };

const server = http.createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0]);
  if (p === '/') p = '/index.html';
  const file = path.join(ROOT, p);
  if (!file.startsWith(ROOT) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    res.writeHead(404); res.end('nf'); return;
  }
  res.writeHead(200, { 'Content-Type': MIME[path.extname(file)] || 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
});

await new Promise(r => server.listen(0, '127.0.0.1', r));
const port = server.address().port;

const chromium = (await import('@sparticuz/chromium')).default;
const puppeteer = await import('puppeteer-core');

const browser = await puppeteer.launch({
  executablePath: await chromium.executablePath(),
  args: [...chromium.args, '--no-sandbox', '--disable-setuid-sandbox', `--allow-origin=http://127.0.0.1:${port}`],
  headless: 'shell',
  defaultViewport: { width: 390, height: 844, isMobile: true, hasTouch: true, deviceScaleFactor: 2 },
});

const b = await browser;
const p = await b.newPage();
const errors = [];
p.on('console', m => { if (m.type() === 'error' || m.type() === 'warning') errors.push(`[${m.type()}] ${m.text()}`); });
p.on('pageerror', e => errors.push('[pageerror] ' + e.message));
p.on('requestfailed', r => errors.push('[reqfail] ' + r.url() + ' ' + (r.failure()?.errorText || '')));

await p.goto(`http://127.0.0.1:${port}/${page}`, { waitUntil: 'networkidle0', timeout: 30000 });
await new Promise(r => setTimeout(r, 800));

for (const a of actions) {
  if (a.type === 'wait') { await new Promise(r => setTimeout(r, a.ms)); continue; }
  if (a.type === 'fill') {
    await p.evaluate((sel, value) => {
      const el = document.querySelector(sel);
      if (!el) return;
      if (el.tagName.startsWith('ION-')) { el.value = value; el.dispatchEvent(new CustomEvent('ionInput', { detail: { value }, bubbles: true, composed: true })); }
      else { el.value = value; el.dispatchEvent(new Event('input', { bubbles: true })); }
    }, a.sel, a.value).catch(() => {});
    continue;
  }
  if (a.type === 'click') {
    const ok = await p.evaluate(sel => { const el = document.querySelector(sel); if (!el) return false; (el.click ? el : el).click(); return true; }, a.sel);
    if (!ok) errors.push('[click-miss] ' + a.sel);
    await new Promise(r => setTimeout(r, 500));
  }
}

const logText = await p.evaluate(() => document.getElementById('log')?.textContent || '(no #log)').catch(() => '(no #log)');
console.log('=== PAGE LOG ===\n' + logText);
console.log('=== CONSOLE/ERRORS (' + errors.length + ') ===');
errors.slice(0, 40).forEach(e => console.log(e));

if (shot) {
  await p.screenshot({ path: path.resolve(__dirname, '..', shot), fullPage: false });
  console.log('SHOT: ' + shot);
}
await b.close();
server.close();
