// End-to-end UI test using only fresh demo product/location/orders.
import { chromium } from 'playwright';
import { readFileSync } from 'node:fs';
const credentials = JSON.parse(readFileSync(new URL('../backend/.env.demo.json', import.meta.url)));
const browser = await chromium.launch({ headless: true,
  executablePath: process.env.PLAYWRIGHT_CHROME_PATH || 'C:/Program Files/Google/Chrome/Application/chrome.exe' });
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
const base = process.env.DEMO_WEB_URL || 'http://localhost:8080';
const prefix = `WMS-DEMO-UI-ORDER-${Date.now()}`;
let step = 'login';
const results = [];
async function enable() {
  const p = page.locator('flt-semantics-placeholder');
  if (await p.count()) await p.evaluate(element => element.click());
}
async function goto(route) { await page.goto(base + '/#/' + route); await page.waitForTimeout(2500); await enable(); }
async function chooseDemo() {
  const option = page.getByRole('menuitem', {name:new RegExp(prefix)}).first();
  for (let attempt=0; attempt<25 && !(await option.count()); attempt++) {
    await page.getByRole('menu').hover();
    await page.mouse.wheel(0,240);
    await page.waitForTimeout(150);
  }
  await option.click();
}
async function save(method, path, button) {
  const response = page.waitForResponse(r => r.url().endsWith('/api/v1/' + path) && r.request().method() === method);
  await page.getByRole('button', { name: button, exact: true }).click();
  if (path.endsWith('/review') || path.endsWith('/confirm')) {
    await page.getByRole('button',{name:'Xác nhận',exact:true}).click();
  }
  const r = await response;
  console.log(JSON.stringify({method,path:path.replace(/[0-9a-f]{8}-[0-9a-f-]{27}/g,':id'),status:r.status()}));
  if (!r.ok()) throw Error('API failure');
  return (await r.json()).data;
}
try {
  await goto('login');
  await page.getByLabel('Email', { exact: true }).fill('manager@smartwms.example.com');
  await page.getByLabel('Mật khẩu', { exact: true }).fill(credentials['manager@smartwms.example.com'].password);
  await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click();
  await page.waitForTimeout(3000);
  step = 'product'; await goto('products');
  await page.getByRole('button', { name: 'Thêm', exact: true }).click();
  for (const [label,value] of Object.entries({ 'Tên sản phẩm':prefix,SKU:prefix,'Mã vạch':prefix,'Đơn vị':'Pcs' }))
    await page.getByLabel(label,{exact:true}).fill(value);
  await save('POST','products','Lưu');
  step = 'location'; await goto('locations');
  await page.getByRole('button', { name: 'Thêm', exact: true }).click();
  for (const [label,value] of Object.entries({ 'Khu (Zone)':prefix,'Dãy (Aisle)':'A','Kệ (Rack)':'R','Ô (Bin)':'B','Mã vạch vị trí':prefix }))
    await page.getByLabel(label,{exact:true}).fill(value);
  await save('POST','locations','Lưu');
  for (const type of ['inbound','outbound']) {
    step = `${type}:create`; await goto(type + '/new');
    step = `${type}:select-product`;
    await page.getByRole('button', { name:'Sản phẩm *',exact:true }).click();
    await chooseDemo();
    step = `${type}:select-location`;
    await page.getByRole('button', { name:'Vị trí *',exact:true }).click();
    await chooseDemo();
    const quantity = type === 'inbound' ? '2' : '1';
    step = `${type}:quantities`;
    await page.getByLabel('Số lượng *',{exact:true}).fill(quantity);
    if (type === 'inbound') await page.getByLabel('Số lô (tùy chọn)',{exact:true}).fill(prefix);
    step = `${type}:save-draft`;
    const order = await save('POST','orders/draft','Xác nhận lưu nháp');
    step = `${type}:review`; await goto(`${type}/${order.id}`);
    await save('POST',`orders/${order.id}/review`,'Duyệt');
    await page.waitForTimeout(1000);
    step = `${type}:confirm`;
    await page.getByRole('textbox',{name:new RegExp(`dự kiến ${quantity}`)}).fill(quantity);
    await save('POST',`orders/${order.id}/confirm`,'Xác nhận tồn kho');
    results.push({type,createdReviewedCompleted:true});
  }
} catch {
  const validation = await page.getByText(/Chọn sản phẩm|Chọn vị trí|Nhập số nguyên|vượt tồn|Chọn ngày hợp lệ/).allTextContents();
  results.push({pass:false,step,validation}); process.exitCode=1;
}
finally { await browser.close(); }
console.log(JSON.stringify({results}));
