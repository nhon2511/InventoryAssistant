// Direct Playwright browser runtime: no Chrome extension, traces or token logging.
import { chromium } from 'playwright';
import { readFileSync } from 'node:fs';
const credentials = JSON.parse(readFileSync(new URL('../backend/.env.demo.json', import.meta.url)));
const browser = await chromium.launch({ headless: true,
  executablePath: process.env.PLAYWRIGHT_CHROME_PATH || 'C:/Program Files/Google/Chrome/Application/chrome.exe' });
const base = process.env.DEMO_WEB_URL || 'http://localhost:8080';
const results = [];
async function enableAccessibility(page) {
  const placeholder = page.locator('flt-semantics-placeholder');
  if (await placeholder.count()) await placeholder.evaluate(element => element.click());
}
try {
  for (const role of (process.env.DEMO_TEST_ROLES || 'ADMIN,MANAGER,STAFF').split(',').filter(r => ['ADMIN','MANAGER','STAFF'].includes(r))) {
    const context = await browser.newContext({ viewport: role === 'STAFF'
      ? { width: 390, height: 844 } : { width: 1280, height: 900 } });
    const page = await context.newPage();
    let step = 'login';
    try {
      await page.goto(base);
      await page.waitForTimeout(2500);
      await enableAccessibility(page);
      const email = `${role.toLowerCase()}@smartwms.example.com`;
      await page.getByLabel('Email', { exact: true }).fill(email);
      await page.getByLabel('Mật khẩu', { exact: true }).fill(credentials[email].password);
      const roleResponse = page.waitForResponse(r => r.url().endsWith('/api/v1/auth/me/role'));
      await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click();
      const response = await roleResponse;
      const resolved = (await response.json()).data?.role;
      if (response.status() !== 200 || resolved !== role) throw Error('Role mismatch');
      await page.waitForTimeout(2000);
      for (const route of ['products', 'reports', 'stocktake']) {
        step = `route:${route}`;
        await page.goto(`${base}/#/${route}`);
        await page.waitForTimeout(2500);
        await enableAccessibility(page);
        if (await page.getByRole('button', { name: 'Đăng nhập', exact: true }).count()) throw Error('Unexpected login');
        if (route === 'products' && role === 'MANAGER') {
          const name = `WMS-DEMO-UI-${Date.now()}`;
          await page.getByRole('button', { name: 'Thêm', exact: true }).click();
          for (const [label, value] of Object.entries({ 'Tên sản phẩm': name,
            SKU: name, 'Mã vạch': name, 'Đơn vị': 'Pcs' })) {
            await page.getByLabel(label, { exact: true }).fill(value);
          }
          const created = page.waitForResponse(r => r.url().endsWith('/api/v1/products') && r.request().method() === 'POST');
          await page.getByRole('button', { name: 'Lưu', exact: true }).click();
          if ((await created).status() !== 201) throw Error('UI product create failed');
        }
      }
      step = 'select-demo-stock';
      await page.getByRole('button', { name: 'Dòng tồn kho', exact: true }).click();
      // Only the isolated demo records created by test-warehouse-operations.mjs.
      await page.getByRole('menuitem', { name: /WMS-DEMO-COUNT-/ }).first().click();
      if (role === 'MANAGER') {
        const field = page.getByLabel('Số lượng đếm thực tế', { exact: true });
        const current = Number(await field.inputValue());
        await field.fill(String(current + 1));
        await page.getByLabel('Lý do kiểm kê', { exact: true }).fill('Playwright isolated demo count');
        const saved = page.waitForResponse(r => r.url().endsWith('/api/v1/warehouse/counts') && r.request().method() === 'POST');
        await page.getByRole('button', { name: 'Lưu kiểm kê', exact: true }).click();
        if ((await saved).status() !== 200) throw Error('Count failed');
        await page.getByText('Đã lưu kiểm kê.', { exact: true }).waitFor();
      }
      if (role === 'STAFF' && await page.getByRole('button', { name: 'Lưu kiểm kê', exact: true }).count())
        throw Error('Staff mutation control exposed');
      results.push({ role, pass: true, viewport: role === 'STAFF' ? '390x844' : '1280x900' });
    } catch {
      results.push({ role, pass: false, step });
      process.exitCode = 1;
    } finally { await context.close(); }
  }
} finally { await browser.close(); }
console.log(JSON.stringify({ results }));
