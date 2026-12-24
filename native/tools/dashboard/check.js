'use strict';
const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const assert = require('assert');
const { chromium } = require('playwright');
const fixtures = require('./fixtures');

const REPO = path.resolve(__dirname, '../../..');
const PAGE = path.join(REPO, 'docs/dashboard');
const SHOTS = process.env.SHOTS || path.join(os.tmpdir(), 'ledger-dashboard-shots');
const read = (file) => fs.readFileSync(path.join(REPO, file), 'utf8');
const PROJECT = read('docs/dashboard/config.js').match(/url: "([^"]+)"/)[1];
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css' };
const SECTIONS = ['today', 'players', 'funnel', 'retention', 'economy', 'store', 'features', 'health'];
const WIDTHS = [390, 1280];

function staticChecks() {
  const swift = read('native/App/Ledger/Core/Online/OnlineConfig.swift');
  const config = read('docs/dashboard/config.js');
  const key = config.match(/key: "([^"]+)"/)[1];
  assert(swift.includes(`URL(string: "${PROJECT}")`), 'config.js url differs from OnlineConfig.swift');
  assert(swift.includes(`publishableKey: String = "${key}"`), 'config.js key differs from OnlineConfig.swift');
  assert(key.startsWith('sb_publishable_'), 'config.js key is not the publishable key');
  assert(read('docs/dashboard/index.html').includes(`connect-src ${PROJECT};`), 'CSP does not match the project URL');
  for (const file of fs.readdirSync(PAGE)) {
    const text = fs.readFileSync(path.join(PAGE, file), 'utf8');
    assert(!/service_role|sb_secret_|eyJhbGciOi|innerHTML|insertAdjacentHTML|\beval\(|mock|fixture/i.test(text), 'forbidden text in ' + file);
    assert(!/[\w.+-]+@[\w-]+\.\w+/.test(text), 'email address in ' + file);
  }
}

function serve() {
  const server = http.createServer((request, response) => {
    const name = new URL(request.url, 'http://x').pathname.replace(/^\/dashboard\//, '') || 'index.html';
    const file = path.join(PAGE, path.basename(name));
    if (!fs.existsSync(file)) return response.writeHead(404).end();
    response.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] }).end(fs.readFileSync(file));
  });
  return new Promise((done) => server.listen(0, '127.0.0.1', () => done(server)));
}

async function open(browser, base, { width = 1280, signedIn = true, data = fixtures.build, rpc, token } = {}) {
  const context = await browser.newContext({ viewport: { width, height: 900 }, serviceWorkers: 'block' });
  const seen = { calls: [], authorize: null, problems: [], outside: [] };
  const headers = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*', 'Access-Control-Allow-Methods': '*' };
  const json = (route, status, body) => route.fulfill({ status, headers, contentType: 'application/json', body: JSON.stringify(body) });
  await context.route('**/*', async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    if (url.origin === new URL(base).origin) return route.continue();
    if (url.origin !== PROJECT) {
      seen.outside.push(url.href);
      return route.abort();
    }
    if (request.method() === 'OPTIONS') return route.fulfill({ status: 204, headers });
    if (url.pathname === '/auth/v1/settings') return json(route, 200, { external: { apple: true, google: true } });
    if (url.pathname === '/auth/v1/authorize') {
      seen.authorize = url;
      return route.fulfill({ status: 200, contentType: 'text/html', body: '<!doctype html>provider' });
    }
    if (url.pathname === '/auth/v1/token') {
      seen.calls.push(url.searchParams.get('grant_type'));
      if (token) return token(route, json);
      return json(route, 200, { access_token: 'a', refresh_token: 'r', expires_in: 3600 });
    }
    if (url.pathname === '/auth/v1/logout') {
      seen.calls.push('logout');
      return route.fulfill({ status: 204, headers });
    }
    const name = url.pathname.split('/').pop();
    const args = JSON.parse(request.postData() || '{}');
    seen.calls.push(name + (args.p_days ? ':' + args.p_days : ''));
    if (rpc && (await rpc(name, route, json))) return;
    return json(route, 200, data(args.p_days || 30)[name]);
  });
  if (signedIn) {
    await context.addInitScript(() => {
      if (!sessionStorage.getItem('seeded')) {
        sessionStorage.setItem('seeded', '1');
        sessionStorage.setItem('ledger.dashboard.session', JSON.stringify({ access: 'a', refresh: 'r', expires: Date.now() + 3600000 }));
      }
    });
  }
  const page = await context.newPage();
  page.on('pageerror', (e) => seen.problems.push(e.message));
  page.on('console', (m) => {
    if (/Content Security Policy|Refused to/.test(m.text())) seen.problems.push(m.text());
  });
  await page.goto(base);
  return { context, page, seen };
}

const loaded = async (page) => {
  await page.waitForSelector('#body-health');
  await page.waitForFunction(() => !document.body.innerText.includes('Loading\u2026'));
  await page.waitForTimeout(150);
};

async function noOverflow(page, label) {
  const bad = await page.evaluate(() => {
    const width = document.documentElement.clientWidth;
    const out = [...document.querySelectorAll('body *')].filter((n) => !n.closest('.scroll') && !n.closest('[hidden]'))
      .filter((n) => n.getBoundingClientRect().right > width + 0.5).map((n) => n.tagName + '.' + n.getAttribute('class'));
    const clipped = [...document.querySelectorAll('.scroll')].filter((n) => n.scrollWidth > n.clientWidth + 1)
      .map((n) => 'table scrolls sideways: ' + n.querySelector('th').textContent);
    return { page: document.documentElement.scrollWidth - width, out: out.slice(0, 5), clipped };
  });
  assert(bad.page <= 0 && bad.out.length === 0, label + ' overflows: ' + JSON.stringify(bad));
  return bad.clipped;
}

async function noData(page, label) {
  const found = await page.evaluate(() => ({ sections: document.querySelectorAll('section').length, charts: document.querySelectorAll('svg, table').length, text: document.body.innerText }));
  assert.strictEqual(found.sections + found.charts, 0, label + ' shows data');
  assert(!/18,432|Retention|Economy/.test(found.text), label + ' leaks text');
}

const clean = (seen) => {
  assert.deepStrictEqual(seen.problems, [], 'page errors or CSP violations');
  assert.deepStrictEqual(seen.outside, [], 'requests to other hosts');
};

async function main() {
  staticChecks();
  fs.mkdirSync(SHOTS, { recursive: true });
  const server = await serve();
  const base = `http://127.0.0.1:${server.address().port}/dashboard/`;
  const browser = await chromium.launch();
  const results = [];
  const check = async (name, work) => {
    await work();
    results.push(name);
    console.log('ok ' + name);
  };
  const shot = (page, name) => page.screenshot({ path: path.join(SHOTS, name + '.png'), fullPage: true });

  for (const width of WIDTHS) {
    await check(`signed out shows no data at ${width}`, async () => {
      const { context, page, seen } = await open(browser, base, { width, signedIn: false });
      await page.waitForSelector('[data-provider="apple"]');
      await noData(page, 'signed out');
      await noOverflow(page, 'signed out');
      assert(!seen.calls.some((c) => c.startsWith('admin_')), 'signed out page called an admin function');
      await shot(page, `signed-out-${width}`);
      clean(seen);
      await context.close();
    });

    await check(`non-admin is refused at ${width}`, async () => {
      for (const message of ['not_admin', 'not_signed_in']) {
        const { context, page, seen } = await open(browser, base, { width, rpc: (name, route, json) => json(route, 400, { code: 'P0001', message }).then(() => true) });
        await page.waitForSelector('text=not an administrator');
        await noData(page, 'non-admin');
        await noOverflow(page, 'non-admin');
        assert.deepStrictEqual(seen.calls, ['admin_analytics_overview:7', 'logout']);
        assert.strictEqual(await page.evaluate(() => sessionStorage.getItem('ledger.dashboard.session')), null);
        await shot(page, `refused-${width}`);
        clean(seen);
        await context.close();
      }
    });

    await check(`admin sees every section at ${width}`, async () => {
      const { context, page, seen } = await open(browser, base, { width });
      await loaded(page);
      for (const id of SECTIONS) {
        assert(await page.locator(`#${id} .card, #${id} .tile`).count() > 0, id + ' did not render');
        assert.strictEqual(await page.locator(`#${id} .error`).count(), 0, id + ' shows an error');
      }
      assert(await page.locator('svg[role="img"]').count() >= 12, 'charts missing');
      assert.strictEqual(await page.evaluate(() => window.pwned), undefined, 'server text ran as markup');
      const sideways = await noOverflow(page, 'dashboard');
      if (sideways.length) console.log('   note ' + sideways.join('; '));
      await shot(page, `dashboard-${width}`);
      for (const id of SECTIONS) await page.locator('#' + id).screenshot({ path: path.join(SHOTS, `section-${id}-${width}.png`) });
      await page.locator('svg[role="img"]').first().hover();
      assert(await page.locator('#tip').isVisible(), 'no tooltip');
      for (const summary of await page.locator('summary').all()) await summary.click();
      await noOverflow(page, 'dashboard with tables open');
      for (const days of [7, 90]) {
        await page.click(`[data-range="${days}"]`);
        await loaded(page);
        for (const name of ['overview', 'funnel', 'retention', 'economy', 'store', 'errors']) assert(seen.calls.includes(`admin_analytics_${name}:${days}`), name + ' not asked for ' + days);
        await noOverflow(page, days + ' days');
        await shot(page, `range-${days}-${width}`);
      }
      await page.setViewportSize({ width: width === 390 ? 1280 : 390, height: 900 });
      await page.waitForTimeout(300);
      await noOverflow(page, 'after resize');
      await page.click('[data-action="signout"]');
      await page.waitForSelector('[data-provider="apple"]');
      await noData(page, 'after sign out');
      clean(seen);
      await context.close();
    });

    await check(`empty states at ${width}`, async () => {
      const { context, page, seen } = await open(browser, base, { width, data: fixtures.empty });
      await loaded(page);
      assert(await page.locator('.empty').count() >= 10, 'empty states missing');
      assert.strictEqual(await page.locator('.error').count(), 0);
      await noOverflow(page, 'empty');
      await shot(page, `empty-${width}`);
      clean(seen);
      await context.close();
    });

    await check(`error states at ${width}`, async () => {
      let broken = true;
      const { context, page, seen } = await open(browser, base, {
        width,
        rpc: async (name, route, json) => {
          if (!broken) return false;
          if (name === 'admin_analytics_store') return json(route, 500, { message: 'boom' }).then(() => true);
          if (name === 'admin_analytics_economy') return json(route, 404, { code: 'PGRST202' }).then(() => true);
          if (name === 'admin_analytics_funnel') return route.abort().then(() => true);
          if (name === 'admin_analytics_retention') return json(route, 200, { from: null, cohorts: [null] }).then(() => true);
          return false;
        }
      });
      await loaded(page);
      for (const id of ['store', 'economy', 'funnel', 'retention']) assert.strictEqual(await page.locator(`#${id} .error`).count(), 1, id + ' has no error');
      assert((await page.locator('#economy').innerText()).includes('migration has not been applied'));
      assert(await page.locator('#players svg').count() > 0, 'working sections vanished');
      await noOverflow(page, 'errors');
      await shot(page, `errors-${width}`);
      broken = false;
      await page.locator('#store button').click();
      await loaded(page);
      assert.strictEqual(await page.locator('.error').count(), 0, 'retry did not recover');
      clean(seen);
      await context.close();
    });
  }

  await check('server down before access is confirmed shows no data', async () => {
    const { context, page, seen } = await open(browser, base, { rpc: (name, route) => route.abort().then(() => true) });
    await page.waitForSelector('text=Could not reach the server');
    await noData(page, 'offline');
    clean(seen);
    await context.close();
  });

  await check('sign-in uses PKCE and finishes with the returned code', async () => {
    const { context, page, seen } = await open(browser, base, { signedIn: false });
    await page.click('[data-provider="apple"]');
    await page.waitForSelector('text=provider');
    const q = seen.authorize.searchParams;
    assert.strictEqual(q.get('provider'), 'apple');
    assert.strictEqual(q.get('redirect_to'), base);
    assert.strictEqual(q.get('code_challenge_method'), 's256');
    assert(q.get('code_challenge').length >= 43);
    await page.goto(base + '?code=abc');
    await loaded(page);
    assert(seen.calls.includes('pkce'));
    assert.strictEqual(page.url(), base);
    clean(seen);
    await context.close();
  });

  await check('a code without a started sign-in is ignored', async () => {
    const { context, page, seen } = await open(browser, base + '?code=planted', { signedIn: false });
    await page.waitForSelector('text=Sign-in did not finish');
    await noData(page, 'planted code');
    assert(!seen.calls.includes('pkce'));
    clean(seen);
    await context.close();
  });

  await check('an ended session returns to sign-in', async () => {
    const { context, page, seen } = await open(browser, base, {
      rpc: (name, route, json) => json(route, 401, { message: 'JWT expired' }).then(() => true),
      token: (route, json) => json(route, 400, { error: 'invalid_grant' })
    });
    await page.waitForSelector('[data-provider="apple"]');
    await noData(page, 'ended session');
    clean(seen);
    await context.close();
  });

  await browser.close();
  server.close();
  console.log(`${results.length} checks passed. Screenshots: ${SHOTS}`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
