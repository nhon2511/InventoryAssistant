import { chromium } from 'playwright';
import { parseEnv } from 'node:util';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
try {
const env = parseEnv(readFileSync(new URL('../.env',import.meta.url),'utf8'));
const credentials = JSON.parse(readFileSync(new URL('../backend/.env.demo.json',import.meta.url)));
const tokens = {};
const prefix = `WMS-DEMO-STAFF-UI-${Date.now()}`;
for (const role of ['STAFF','MANAGER']) {
  const email = `${role.toLowerCase()}@smartwms.example.com`;
  const r = await fetch(env.SUPABASE_URL+'/auth/v1/token?grant_type=password', {method:'POST',
    headers:{apikey:env.SUPABASE_ANON_KEY,'Content-Type':'application/json'},
    body:JSON.stringify({email,password:credentials[email].password})});
  if(!r.ok) throw Error('Demo login failed');
  tokens[role]=(await r.json()).access_token;
}
async function api(role,path,body) {
  const r=await fetch('http://localhost:3000/api/v1/'+path,{method:'POST',
    headers:{Authorization:'Bearer '+tokens[role],'Content-Type':'application/json'},body:JSON.stringify(body)});
  if(!r.ok) throw Error('Demo API setup failed');
  return (await r.json()).data;
}
const product=await api('MANAGER','products',{name:prefix,sku:prefix,barcode:prefix});
const location=await api('MANAGER','locations',{zoneCode:'DEMO',aisleCode:'A',rackCode:'R',binCode:'B',locationBarcode:prefix});
const order=await api('STAFF','orders/draft',{type:'INBOUND',requestId:randomUUID(),note:prefix,
  items:[{productId:product.id,locationId:location.id,lotNumber:prefix,expectedQuantity:3}]});
await api('MANAGER',`orders/${order.id}/review`,{approve:true,idempotencyKey:randomUUID()});
const browser=await chromium.launch({headless:true,
  executablePath:process.env.PLAYWRIGHT_CHROME_PATH||'C:/Program Files/Google/Chrome/Application/chrome.exe'});
const page=await browser.newPage({viewport:{width:1280,height:900}});
async function enable(){const a=page.locator('flt-semantics-placeholder');if(await a.count())await a.evaluate(e=>e.click());}
try {
  await page.goto('http://localhost:8080');await page.waitForTimeout(2500);await enable();
  await page.getByLabel('Email',{exact:true}).fill('staff@smartwms.example.com');
  await page.getByLabel('Mật khẩu',{exact:true}).fill(credentials['staff@smartwms.example.com'].password);
  await page.getByRole('button',{name:'Đăng nhập',exact:true}).click();await page.waitForTimeout(3000);
  await page.goto(`http://localhost:8080/#/inbound/${order.id}`);await page.waitForTimeout(2500);await enable();
  await page.getByRole('textbox',{name:/dự kiến 3/}).fill('3');
  const response=page.waitForResponse(r=>r.url().endsWith(`/orders/${order.id}/confirm`)&&r.request().method()==='POST');
  await page.getByRole('button',{name:'Xác nhận tồn kho',exact:true}).click();
  await page.getByRole('button',{name:'Xác nhận',exact:true}).click();
  const r=await response;console.log(JSON.stringify({staffOwnApprovedOrderUi:r.status(),pass:r.status()===200}));
  if(r.status()!==200)process.exitCode=1;
}catch{console.log('STAFF_UI_COMPLETION_FAILED; details suppressed');process.exitCode=1;}
finally{await browser.close();}
} catch { console.log('STAFF_UI_SETUP_FAILED; details suppressed'); process.exitCode=1; }
