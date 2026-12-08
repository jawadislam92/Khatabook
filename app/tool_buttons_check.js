// Usage: node tool_buttons_check.js <out_dir> <base_url> <canvaskit_dir> <email> <password> [ur]
// Signs in on the web build against dev, then walks every screen it can reach
// and taps every button, tab, chip and switch on it, one at a time. After each
// tap it notes what happened (new page, a box opened, something changed, or
// nothing) and any error: a page error, a console error, a failed request to
// Supabase, or the generic "Something went wrong" message. Buttons that delete,
// sign out, send messages or change a job's state are skipped (see SKIP).
// Pass "ur" as the last argument to walk the app in Urdu.
// Prints one line per tap and a summary of problems; exits 1 if any.
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');
const [out, base, ckDir, email, password, lang] = process.argv.slice(2);
const urdu = lang === 'ur';
const t0 = Date.now();
const stamp = () => ((Date.now() - t0) / 1000).toFixed(1).padStart(7) + 's';

// Never tapped: they delete, sign out, message people, open other apps, change
// a job's state on the shared test data, or change the language mid walk.
const SKIP = new RegExp([
  'sign out', 'delete', 'remove', 'leave', 'void', 'cancel this', 'reverse', 'archive',
  'make owner', 'forgot', 'بھول', 'lock up to', 'pick a date', 'unlock', 'make manager', 'make member', 'change role', 'transfer',
  'share', 'whatsapp', 'send', '^call', '^map$', 'sms',
  'start work', 'finish job', 'confirm, i will go', "can't finish", 'mark paid', 'record payment', 'reopen',
  'lock with a pin', 'fingerprint', 'big and simple', '^english$', 'اردو', '^back$', 'show menu$',
  'سائن آؤٹ', 'ڈیلیٹ', 'حذف', 'ہٹائیں', 'شیئر', 'واٹس ایپ', 'بھیجیں', 'واپس',
].join('|'), 'i');
// The same actions in Urdu: every Urdu string whose English text is skipped.
const SKIP_UR = (() => {
  const en = JSON.parse(fs.readFileSync(__dirname + '/lib/l10n/app_en.arb', 'utf8'));
  const ur = JSON.parse(fs.readFileSync(__dirname + '/lib/l10n/app_ur.arb', 'utf8'));
  const esc = (t) => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const words = [];
  for (const k of Object.keys(en)) {
    if (k.startsWith('@') || typeof en[k] !== 'string' || typeof ur[k] !== 'string') continue;
    if (en[k].length > 60 || en[k].includes('{')) continue;
    if (SKIP.test(en[k].trim())) words.push(esc(ur[k].trim()));
  }
  return words.length ? new RegExp(words.join('|')) : /$^/;
})();
const skipped = (label) => SKIP.test(label) || SKIP_UR.test(label);
const ERROR_TEXT = /Something went wrong|کچھ غلط ہو گیا/;
const BTN_ROLES = ['button', 'checkbox', 'switch', 'radio', 'tab', 'menuitem', 'link', 'menuitemradio', 'option'];

let errs = [];
const problems = [];
const log = (...a) => console.log(stamp(), ...a);

async function enableSemantics(page) {
  await page.evaluate(() => { const el = document.querySelector('flt-semantics-placeholder[role="button"]'); if (el) el.dispatchEvent(new MouseEvent('click', { bubbles: true })); });
  await page.waitForTimeout(1000);
}
async function hasText(page, t) { return page.evaluate((t) => [...document.querySelectorAll('flt-semantics')].some(e => (e.textContent || '').includes(t) || (e.getAttribute('aria-label') || '').includes(t)), t); }
async function findText(page, text) {
  return page.evaluate((t) => {
    const els = [...document.querySelectorAll('flt-semantics, input, textarea')]
      .filter(e => (e.textContent || '').includes(t) || (e.getAttribute('aria-label') || '').includes(t))
      .map(e => ({ r: e.getBoundingClientRect(), pri: (e.getAttribute('role') === 'button' || e.tagName === 'INPUT') ? 0 : 1 }))
      .filter(x => x.r.width > 0 && x.r.height > 0)
      .sort((a, b) => a.pri - b.pri || a.r.width * a.r.height - b.r.width * b.r.height).map(x => x.r);
    return els.length ? { x: els[0].x + els[0].width / 2, y: els[0].y + els[0].height / 2 } : null;
  }, text);
}
async function tapText(page, text, timeout = 8000) {
  const deadline = Date.now() + timeout;
  while (Date.now() < deadline) {
    const box = await findText(page, text);
    if (box) { await page.mouse.click(box.x, box.y); await page.waitForTimeout(600); return true; }
    await page.waitForTimeout(300);
  }
  return false;
}
async function buttons(page) {
  return page.evaluate((roles) => {
    const outv = []; const seen = {};
    for (const e of document.querySelectorAll('flt-semantics')) {
      const role = e.getAttribute('role');
      if (!(e.hasAttribute('flt-tappable') || roles.includes(role))) continue;
      if (e.querySelector('[role="button"],[flt-tappable]')) continue;
      const r = e.getBoundingClientRect();
      if (r.width < 2 || r.height < 2 || r.bottom < 0 || r.top > innerHeight) continue;
      let label = (e.getAttribute('aria-label') || e.textContent || '').trim().replace(/\s+/g, ' ').slice(0, 70);
      if (!label) label = `(no label ${role || 'tappable'} @${Math.round(r.x)},${Math.round(r.y)})`;
      seen[label] = (seen[label] || 0) + 1;
      outv.push({ label, n: seen[label], role: role || 'tappable', x: r.x + r.width / 2, y: r.y + r.height / 2 });
    }
    return outv;
  }, BTN_ROLES);
}
async function signature(page) {
  return page.evaluate(() => location.hash + '|' + [...document.querySelectorAll('flt-semantics')]
    .map(e => (e.getAttribute('aria-label') || '') + (e.getAttribute('aria-checked') || '') + (e.getAttribute('aria-selected') || '') + (e.children.length ? '' : (e.textContent || '')))
    .join('¦').slice(0, 6000));
}
const hashOf = (page) => page.evaluate(() => location.hash);
const stripVar = (l) => l.replace(/\d+/g, '#').slice(0, 24);
async function pageKey(page) { const l = [...new Set((await buttons(page)).map(b => stripVar(b.label)))].sort(); return l.slice(0, 12).join('~'); }
const norm = (h) => h.replace(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/g, ':id').replace(/\?.*$/, '');

async function unlockIfNeeded(page) {
  if (await hasText(page, "Don't use a PIN")) { await tapText(page, "Don't use a PIN"); await page.waitForTimeout(1500); }
  if (await hasText(page, 'PIN استعمال نہ کریں')) { await tapText(page, 'PIN استعمال نہ کریں'); await page.waitForTimeout(1500); }
}
async function goHash(page, h) {
  const cur = await hashOf(page);
  if (cur === h) { await page.evaluate(() => { location.hash = '#/settings'; }); await page.waitForTimeout(900); }
  await page.evaluate((h) => { location.hash = h; }, h);
  await page.waitForTimeout(2200);
}
async function reach(page, screen) {
  for (let i = 0; i < 3 && (await escapeAll(page)); i++);
  await goHash(page, screen.hash);
  for (const p of screen.prep) {
    let hit = null;
    for (let i = 0; i < 20 && !hit; i++) { hit = (await buttons(page)).find(x => x.label === p.label && x.n === p.n) || (await buttons(page)).find(x => x.label === p.label); if (!hit) await page.waitForTimeout(400); }
    if (!hit) return false;
    await page.mouse.click(hit.x, hit.y); await page.waitForTimeout(1800);
  }
  return true;
}
// Closes a box or sheet if one is open. Returns true if the page changed.
async function escapeAll(page) {
  const before = await signature(page);
  await page.keyboard.press('Escape');
  await page.waitForTimeout(700);
  return (await signature(page)) !== before;
}

(async () => {
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch();
  const ctx = await browser.newContext({ viewport: { width: 412, height: 1600 }, deviceScaleFactor: 1 });
  const page = await ctx.newPage();
  page.on('pageerror', e => errs.push('PAGEERROR ' + e.message.slice(0, 200)));
  page.on('console', m => { if (m.type() === 'error') errs.push('console.error ' + m.text().slice(0, 200)); });
  page.on('response', async r => { const u = r.url(); if (u.includes('supabase.co') && r.status() >= 400) { let b = ''; try { b = (await r.text()).slice(0, 160); } catch (_) {} errs.push(`HTTP ${r.status()} ${r.request().method()} ${u.replace(/^https:\/\/[^/]+/, '').slice(0, 100)} ${b}`); } });
  page.on('popup', p => { p.close().catch(() => {}); });
  page.on('filechooser', () => {});
  page.on('dialog', d => d.dismiss().catch(() => {}));
  await page.route('https://www.gstatic.com/flutter-canvaskit/**', route => {
    const u = new URL(route.request().url()); const rel = u.pathname.split('/').slice(3).join('/'); const file = path.join(ckDir, rel);
    const type = file.endsWith('.js') ? 'application/javascript' : file.endsWith('.wasm') ? 'application/wasm' : 'application/octet-stream';
    route.fulfill({ status: 200, contentType: type, body: fs.readFileSync(file) });
  });

  await page.goto(base, { waitUntil: 'networkidle' });
  await page.waitForTimeout(4000);
  await enableSemantics(page);
  // Always sign in in English; switch to Urdu in Settings afterwards.
  if (await hasText(page, 'English')) { await tapText(page, 'English'); await tapText(page, 'Continue'); }
  await page.waitForTimeout(800);
  if (await hasText(page, 'Standard')) { await tapText(page, 'Standard'); await tapText(page, 'Continue'); }
  await tapText(page, 'Email'); await page.keyboard.type(email, { delay: 10 });
  await tapText(page, 'Password'); await page.keyboard.type(password, { delay: 10 });
  await tapText(page, 'Sign in');
  await page.waitForTimeout(5000);
  await unlockIfNeeded(page);
  if (urdu) {
    await goHash(page, '#/settings');
    await tapText(page, 'اردو');
    await page.waitForTimeout(1500);
    await goHash(page, '#/spaces');
  }
  await page.screenshot({ path: path.join(out, '00-start.png') });
  log('start at', await hashOf(page));

  const queue = [{ hash: '#/spaces', prep: [], from: 'start' }, { hash: '#/settings', prep: [], from: 'start' }, { hash: '#/notifications', prep: [], from: 'start' }];
  const visited = new Set();
  let taps = 0;

  while (queue.length) {
    const screen = queue.shift();
    if (!(await reach(page, screen))) { log('cannot reach', screen.from); continue; }
    const key = norm(screen.hash) + '|' + (await pageKey(page));
    if (visited.has(key)) continue;
    visited.add(key);
    const name = norm(screen.hash) + (screen.prep.length ? ' > ' + screen.prep.map(p => p.label.slice(0, 30)).join(' > ') : '');
    errs = [];
    await page.waitForTimeout(800);
    if (await hasText(page, 'Something went wrong')) problems.push(`${name}: shows the error message on open`);
    if (errs.length) problems.push(`${name}: on open: ${errs.join(' | ')}`);
    await page.screenshot({ path: path.join(out, `s${visited.size.toString().padStart(2, '0')}.png`) });
    const list = await buttons(page);
    log(`SCREEN ${name}  (${list.length} buttons)`);
    const prefixCount = {};
    for (const b of list) {
      if (skipped(b.label)) { log('   skip', JSON.stringify(b.label)); continue; }
      const pre = stripVar(b.label);
      prefixCount[pre] = (prefixCount[pre] || 0) + 1;
      if (prefixCount[pre] > 2) continue; // long lists: the first two rows are enough
      let now = (await buttons(page)).find(x => x.label === b.label && x.n === b.n);
      if (!now) { await reach(page, screen); now = (await buttons(page)).find(x => x.label === b.label && x.n === b.n); }
      if (!now) { log('   gone', JSON.stringify(b.label)); continue; }
      const before = await signature(page);
      const keyBefore = await pageKey(page);
      const h0 = await hashOf(page);
      errs = [];
      await page.mouse.click(now.x, now.y);
      taps++;
      await page.waitForTimeout(1600);
      const h1 = await hashOf(page);
      let what;
      if (h1 !== h0) {
        what = 'opens ' + norm(h1);
        queue.push({ hash: h1, prep: [], from: name + ' / ' + b.label });
      } else if ((await signature(page)) === before) {
        what = 'NOTHING';
      } else {
        const keyAfter = await pageKey(page);
        if (await escapeAll(page) && (await signature(page)) === before) what = 'box opens';
        else if (keyAfter !== keyBefore && screen.prep.length < 5) {
          what = 'opens a page';
          queue.push({ hash: h0, prep: [...screen.prep, { label: b.label, n: b.n }], from: name + ' / ' + b.label });
        } else what = 'changes the page';
      }
      if (await hasText(page, 'Something went wrong')) errs.push('shows "Something went wrong"');
      const ok = !errs.length;
      log(`   ${ok ? 'ok  ' : 'ERR '} [${b.role}] ${JSON.stringify(b.label)} -> ${what}${ok ? '' : '  ' + errs.join(' | ')}`);
      if (!ok) problems.push(`${name}: "${b.label}": ${errs.join(' | ')}`);
      if (what === 'NOTHING' && !['tab', 'radio', 'option', 'checkbox'].includes(b.role)) problems.push(`${name}: "${b.label}" did nothing`);
      if ((await signature(page)) !== before) await reach(page, screen);
    }
  }

  await browser.close();
  log(`walked ${visited.size} screens, ${taps} taps`);
  console.log('\nPROBLEMS (' + problems.length + ')');
  for (const p of problems) console.log(' - ' + p);
  process.exit(problems.length ? 1 : 0);
})();
