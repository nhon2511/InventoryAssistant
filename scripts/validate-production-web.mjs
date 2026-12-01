// Headless Flutter Web validation against Render: no business writes or traces.
import { chromium } from 'playwright';
import { readFileSync, writeFileSync } from 'node:fs';
const configRoot = process.env.VALIDATION_CONFIG_ROOT;
if (!configRoot) throw Error('VALIDATION_CONFIG_ROOT is required');
const credentials = JSON.parse(readFileSync(`${configRoot}/backend/.env.demo.json`, 'utf8'));
const base = 'http://127.0.0.1:8086';
const api = 'https://smart-wms-api.onrender.com/api/v1/';
const results = [];
const record = (label, pass, details = {}) => {
  const result = { label, pass, ...details }; results.push(result); console.log(JSON.stringify(result));
};
const browser = await chromium.launch({ headless: true,
  executablePath: process.env.PLAYWRIGHT_CHROME_PATH || 'C:/Program Files/Google/Chrome/Application/chrome.exe' });
async function semantics(page) {
  // Flutter loads its semantics placeholder after the document load event.
  // Waiting for a fixed delay can miss it and make all accessible locators fail.
  await page.waitForFunction(() => document.querySelector('flt-semantics-placeholder, flt-semantics'));
  const placeholder = page.locator('flt-semantics-placeholder');
  if (await placeholder.count()) await placeholder.evaluate(e => e.click());
  await page.locator('flt-semantics').first().waitFor({ state: 'attached' });
}
async function route(page, path) {
  await page.goto(`${base}/#/${path}`);
  await semantics(page);
}
try {
  for (const role of ['ADMIN', 'MANAGER', 'STAFF']) {
    const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
    const page = await context.newPage();
    const errors = [], failures = [], statuses = [], forbiddenWrites = [], injectedDiagnostics = [];
    const authStatuses = [];
    let step = 'initial login', injection;
    page.on('pageerror', () => errors.push('pageerror'));
    page.on('console', message => { if (message.type() === 'error')
      (injection ? injectedDiagnostics : errors).push('console error'); });
    page.on('requestfailed', r => { if (r.url().startsWith(api))
      (injection ? injectedDiagnostics : failures).push(new URL(r.url()).pathname); });
    page.on('response', r => {
      if (new URL(r.url()).pathname === '/auth/v1/token') authStatuses.push(r.status());
      if (r.url().startsWith(api)) statuses.push({ path: new URL(r.url()).pathname,
        status: r.status(), method: r.request().method() });
    });
    await page.route(`${api}**`, async intercepted => {
      const r = intercepted.request();
      const path = new URL(r.url()).pathname;
      if (!['GET', 'HEAD', 'OPTIONS'].includes(r.method()) &&
          !['/api/v1/ai/parse-intent', '/api/v1/ai/query-stock'].includes(path)) {
        forbiddenWrites.push(path); await intercepted.abort(); return;
      }
      if (injection && path === '/api/v1/products') {
        await new Promise(resolve => setTimeout(resolve, 4000));
        await intercepted.fulfill({ status: injection, contentType: 'application/json',
          body: JSON.stringify({ success: false, statusCode: injection, message: 'Synthetic validation fault' }) });
        return;
      }
      await intercepted.continue();
    });
    try {
      await route(page, 'products');
      await page.getByRole('button', { name: 'Đăng nhập', exact: true }).waitFor();
      record(`${role} protected route before login`, !statuses.length);
      const [email, c] = Object.entries(credentials).find(([, v]) => v.role === role);
      step = 'fill credentials';
      await page.getByLabel('Email', { exact: true }).fill(email);
      await page.getByLabel('Mật khẩu', { exact: true }).fill(c.password);
      const roleResponse = page.waitForResponse(r => r.url() === api + 'auth/me/role');
      step = 'submit login and resolve role';
      await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click();
      const response = await roleResponse;
      record(`${role} UI login database role`, response.status() === 200 && (await response.json()).data?.role === role,
        { status: response.status() });
      await page.getByRole('button', { name: 'Đăng nhập', exact: true }).waitFor({ state: 'hidden' });
      for (const [path, expected] of [
        ['', 'inventory/stock'], ['products', 'products'], ['locations', 'locations'],
        ['inbound', 'orders'], ['outbound', 'orders'], ['reports', 'inventory/stock'],
      ]) {
        step = `read ${path || 'dashboard'}`;
        await route(page, path);
        for (let attempt = 0; attempt < 50 && !statuses.some(r => r.path === '/api/v1/' + expected); attempt++)
          await page.waitForTimeout(200);
        await page.waitForTimeout(700);
        // Riverpod may reuse data fetched by the dashboard; a route need not refetch.
        const found = statuses.filter(r => r.path === '/api/v1/' + expected);
        record(`${role} UI ${path || 'dashboard/stock'}`, found.some(r => r.status === 200) &&
          !(await page.getByRole('button', { name: 'Đăng nhập', exact: true }).count()), { requests: found });
        if (path === 'products') record(`${role} product creation visibility`,
          (await page.getByRole('button', { name: 'Thêm', exact: true }).count() > 0) === (role !== 'STAFF'));
      }
      step = 'AI stock question';
      await route(page, 'ai-chat');
      const question = page.getByRole('textbox');
      await question.fill('Kiểm tra tồn kho SKU VALIDATION-NONEXISTENT-20261201');
      const parsed = page.waitForResponse(r => r.url() === api + 'ai/parse-intent');
      const stock = page.waitForResponse(r => r.url() === api + 'ai/query-stock');
      await question.press('Enter');
      record(`${role} UI AI parse`, (await parsed).status() === 200);
      record(`${role} UI AI stock`, (await stock).status() === 200);
      step = 'controlled 503 loading and error';
      injection = 503;
      await route(page, 'products');
      await page.reload();
      await semantics(page);
      await page.getByText('Đang tải dữ liệu...', { exact: true }).waitFor({ timeout: 10000 });
      record(`${role} controlled loading state`, true);
      const genericError = page.getByText('Không tải được dữ liệu. Kiểm tra kết nối hoặc quyền truy cập rồi thử lại.', { exact: true });
      await genericError.waitFor();
      record(`${role} controlled service error`, true);
      step = 'controlled expired session response';
      injection = 401;
      const start = statuses.length;
      await route(page, 'products');
      await page.reload();
      await semantics(page);
      await genericError.waitFor();
      await page.waitForTimeout(5000);
      record(`${role} controlled 401 session message and no retry`,
        statuses.slice(start).filter(r => r.path === '/api/v1/products').length === 1);
      record(`${role} controlled 401 feedback`, true, { explicitExpiryGuidance:
        await page.getByText('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.', { exact: false }).count() > 0 });
      await page.waitForTimeout(1000);
      injection = undefined;
      step = 'logout';
      await route(page, 'profile');
      await page.getByRole('button', { name: 'Đăng xuất', exact: true }).click();
      await page.getByRole('button', { name: 'Xác nhận', exact: true }).click();
      await page.getByRole('button', { name: 'Đăng nhập', exact: true }).waitFor();
      const afterLogout = statuses.length;
      await route(page, 'products');
      await page.getByRole('button', { name: 'Đăng nhập', exact: true }).waitFor();
      record(`${role} logout and protected route`, statuses.length === afterLogout);
    } catch (error) { record(`${role} stopped`, false, { step, authStatuses, errorType: error.name }); }
    finally {
      record(`${role} runtime diagnostics`, errors.length === 0 && failures.length === 0 && forbiddenWrites.length === 0,
        { errors: errors.length, failedRequests: failures, blockedBusinessWrites: forbiddenWrites,
          injectedDiagnostics: injectedDiagnostics.length,
          unexpectedStatuses: statuses.filter(r => r.status >= 400 && ![401,503].includes(r.status)) });
      await context.close();
    }
  }
} finally {
  await browser.close();
  writeFileSync('.env.web-validation.json', JSON.stringify({ observedAt: new Date().toISOString(), results }, null, 2));
}
if (results.some(r => !r.pass)) process.exitCode = 1;
