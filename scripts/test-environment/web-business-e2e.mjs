import { chromium } from 'playwright';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { randomUUID } from 'node:crypto';
import { config, assertStack, runtime, sql, literal, save, auth } from './environment.mjs';
const c=config();assertStack();
const accounts=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json')));
const results=[];const prefix=`UI-${Date.now()}`;
const browser=await chromium.launch({headless:true,executablePath:process.env.PLAYWRIGHT_CHROME_PATH||'C:/Program Files/Google/Chrome/Application/chrome.exe'});
const context=await browser.newContext({viewport:{width:1440,height:1000}});const page=await context.newPage();
let step='login', fault=false;const errors=[], failed=[], denied=[], directBusinessWrites=[];
page.on('pageerror',()=>errors.push('pageerror'));
page.on('console',m=>{if(m.type()==='error'&&!fault&&step!=='AI unavailable')errors.push('console error');});
page.on('requestfailed',r=>{if(r.url().startsWith(c.NEST_API_BASE_URL)&&!fault)failed.push(new URL(r.url()).pathname);});
await page.route('**/*',async route=>{
  const r=route.request(),u=new URL(r.url());
  if(u.origin===c.SUPABASE_URL&&(u.pathname.startsWith('/functions/v1/')||
    (u.pathname.startsWith('/rest/v1/')&&!u.pathname.startsWith('/rest/v1/profiles')&&!['GET','HEAD'].includes(r.method())))) {
    directBusinessWrites.push({method:r.method(),path:u.pathname});return route.abort();
  }
  if(u.origin===c.WEB_BASE_URL || u.origin===c.SUPABASE_URL || u.origin===new URL(c.NEST_API_BASE_URL).origin) {
    if(fault&&u.pathname==='/api/v1/products')return route.fulfill({status:401,contentType:'application/json',body:'{"success":false,"statusCode":401}'});
    return route.continue();
  }
  if(['GET','HEAD'].includes(r.method())&&['www.gstatic.com','fonts.gstatic.com','fonts.googleapis.com'].includes(u.hostname))return route.continue();
  denied.push(u.hostname);return route.abort();
});
function check(label,pass,details={}){results.push({label,pass,...details});console.log(JSON.stringify(results.at(-1)));}
async function semantics(){await page.waitForFunction(()=>document.querySelector('flt-semantics-placeholder, flt-semantics'));const p=page.locator('flt-semantics-placeholder');if(await p.count())await p.evaluate(e=>e.click());await page.locator('flt-semantics').first().waitFor({state:'attached'});}
async function go(path){await page.goto(c.WEB_BASE_URL+'/#/'+path);await semantics();}
async function login(role){await go('login');await page.getByLabel('Email',{exact:true}).fill(accounts[role].email);await page.getByLabel('Mật khẩu',{exact:true}).fill(accounts[role].password);const response=page.waitForResponse(r=>r.url().endsWith('/api/v1/auth/me/role'));await page.getByRole('button',{name:'Đăng nhập',exact:true}).click();const r=await response;check(`${role} login`,r.status()===200&&(await r.json()).data?.role===role);await page.getByRole('button',{name:'Đăng nhập',exact:true}).waitFor({state:'hidden'});}
async function logout(){await go('profile');await page.getByRole('button',{name:'Đăng xuất',exact:true}).click();await page.getByRole('button',{name:'Xác nhận',exact:true}).click();await page.getByRole('button',{name:'Đăng nhập',exact:true}).waitFor();}
async function saveApi(method,path,button,confirm=false){const response=page.waitForResponse(r=>r.url().endsWith('/api/v1/'+path)&&r.request().method()===method);await page.getByRole('button',{name:button,exact:true}).click();if(confirm)await page.getByRole('button',{name:'Xác nhận',exact:true}).click();const r=await response;check(`${method} ${path.replace(/[0-9a-f-]{36}/g,':id')}`,r.ok(),{status:r.status()});if(!r.ok())throw Error('Local API write failed');return(await r.json()).data;}
async function choose(label){
  await page.getByRole('button',{name:label,exact:true}).click();
  const target=page.getByRole('menuitem',{name:new RegExp(prefix)}).first();
  // Flutter exposes only visible dropdown entries in semantics. Repeated local
  // runs append fixtures, so scroll the menu instead of assuming the first page.
  for(let n=0;n<30&&!await target.count();n++) {
    await page.getByRole('menu').hover();await page.mouse.wheel(0,500);await page.waitForTimeout(150);
  }
  await target.click();
}
async function typeField(label,value){const field=page.getByLabel(label,{exact:true});await field.click();await field.press('ControlOrMeta+A');await field.pressSequentially(value,{delay:25});await field.press('Tab');await page.waitForTimeout(150);}
try {
  await login('MANAGER');
  step='product';await go('products');await page.getByRole('button',{name:'Thêm',exact:true}).click();
  for(const[label,value]of Object.entries({'Tên sản phẩm':prefix,SKU:prefix,'Mã vạch':prefix,'Đơn vị':'Pcs'}))await page.getByLabel(label,{exact:true}).fill(value);
  const product=await saveApi('POST','products','Lưu');
  check('UI product versus DB',sql(`SELECT name FROM public.products WHERE id=${literal(product.id)}::uuid`)===prefix);
  step='location';await go('locations');await page.getByRole('button',{name:'Thêm',exact:true}).click();
  for(const[label,value]of Object.entries({'Khu (Zone)':prefix,'Dãy (Aisle)':'A','Kệ (Rack)':'R','Ô (Bin)':'B','Mã vạch vị trí':prefix}))await page.getByLabel(label,{exact:true}).fill(value);
  const location=await saveApi('POST','locations','Lưu');
  for(const type of ['inbound','outbound']) {
    step=type+' form';await go(type+'/new');step=type+' choose product';await choose('Sản phẩm *');step=type+' choose location';await choose('Vị trí *');
    const quantity=type==='inbound'?'10':'3';
    if(type==='inbound')await typeField('Số lô (tùy chọn)',prefix);
    await typeField('Số lượng *',quantity);
    step=type+' save draft';const order=await saveApi('POST','orders/draft','Xác nhận lưu nháp');
    step=type+' approve';await go(type+'/'+order.id);await saveApi('POST',`orders/${order.id}/review`,'Duyệt',true);
    step=type+' complete';const actual=page.getByRole('textbox',{name:new RegExp(`dự kiến ${quantity}`)});await actual.click();await actual.press('ControlOrMeta+A');await actual.pressSequentially(quantity);await actual.press('Tab');
    await saveApi('POST',`orders/${order.id}/confirm`,'Xác nhận tồn kho',true);
    check(`${type} UI completed versus DB`,sql(`SELECT status FROM public.warehouse_orders WHERE id=${literal(order.id)}::uuid`)==='COMPLETED');
  }
  check('UI receive/ship stock and ledger',sql(`SELECT quantity_on_hand FROM public.inventory_items WHERE product_id=${literal(product.id)}::uuid`)==='7'&&
    sql(`SELECT count(*) FROM public.stock_ledger WHERE product_id=${literal(product.id)}::uuid`)==='2');
  step='stocktake';await go('stocktake');await choose('Dòng tồn kho');
  await typeField('Lý do kiểm kê',prefix);await typeField('Số lượng đếm thực tế','8');
  await saveApi('POST','warehouse/counts','Lưu kiểm kê');
  check('UI stocktake versus DB',sql(`SELECT quantity_on_hand FROM public.inventory_items WHERE product_id=${literal(product.id)}::uuid`)==='8');
  step='FEFO fixtures';
  const session=await auth('token?grant_type=password',accounts.MANAGER);
  for(const[n,quantity]of [[30,3],[60,5]]) {
    const expiryDate=new Date(Date.now()+n*86400000).toISOString().slice(0,10);
    const r=await fetch(c.NEST_API_BASE_URL+'/inventory/receive',{method:'POST',headers:{Authorization:`Bearer ${session.access_token}`,'Content-Type':'application/json'},
      body:JSON.stringify({productId:product.id,locationId:location.id,lotNumber:prefix+'-'+n,expiryDate,quantity,idempotencyKey:randomUUID()})});
    if(!r.ok)throw Error('FEFO fixture setup failed');
  }
  step='FEFO form';await go('outbound/new');await choose('Sản phẩm *');await choose('Vị trí *');
  await page.getByRole('switch',{name:/Tự động phân bổ LOT/}).click();
  await typeField('Số lượng *','9');
  const fefo=await saveApi('POST','orders/draft','Xác nhận lưu nháp');
  check('UI FEFO split across three LOTs',fefo.items.length===3&&fefo.items.find(x=>x.lotNumber===prefix+'-30')?.expectedQuantity===3&&
    fefo.items.find(x=>x.lotNumber===prefix+'-60')?.expectedQuantity===5&&fefo.items.find(x=>x.lotNumber===prefix)?.expectedQuantity===1);
  await go('outbound/'+fefo.id);await saveApi('POST',`orders/${fefo.id}/review`,'Duyệt',true);
  for(const q of ['3','5','1']) {const actual=page.getByRole('textbox',{name:new RegExp(`dự kiến ${q}$`)});await actual.click();await actual.press('ControlOrMeta+A');await actual.pressSequentially(q);await actual.press('Tab');}
  await saveApi('POST',`orders/${fefo.id}/confirm`,'Xác nhận tồn kho',true);
  check('UI FEFO completed versus actual database',sql(`SELECT status FROM public.warehouse_orders WHERE id=${literal(fefo.id)}::uuid`)==='COMPLETED'&&
    sql(`SELECT count(*) FROM public.stock_ledger WHERE order_id=${literal(fefo.id)}::uuid`)==='3');
  step='reports';await go('reports');await page.getByRole('group',{name:/^Báo cáo kho /}).waitFor();check('UI reports rendered',true);
  step='AI unavailable';await go('ai-chat');const box=page.getByRole('textbox');await box.fill('Kho còn bao nhiêu hàng?');const aiResponse=page.waitForResponse(r=>r.url().endsWith('/api/v1/ai/parse-intent'));await box.press('Enter');check('local AI missing test key handled', (await aiResponse).status()===503);
  step='session expiry';fault=true;await go('products');await page.reload();await semantics();await page.getByText('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',{exact:true}).waitFor();
  await page.getByRole('button',{name:'Đăng nhập lại',exact:true}).click();await page.getByRole('button',{name:'Đăng nhập',exact:true}).waitFor();check('expired session reauthentication action',true);fault=false;
  step='staff permissions';await login('STAFF');await go('products');await page.getByText('Tra cứu SKU, mã vạch và đơn vị hàng hóa.',{exact:true}).waitFor();check('STAFF product write control hidden',await page.getByRole('button',{name:'Thêm',exact:true}).count()===0);await logout();
  step='admin';await login('ADMIN');await go('products');await page.getByRole('button',{name:'Thêm',exact:true}).waitFor();check('ADMIN write control available',true);await logout();
}catch(error){
  save('.env.web-debug.json',{step,snapshot:await page.locator('body').ariaSnapshot()});
  check('web workflow stopped',false,{step,errorType:error.name,code:error.cause?.code,frame:error.stack?.split('\n').find(s=>s.includes('web-business-e2e.mjs'))?.trim()});
}
finally{
  check('client cutover avoids protected Direct API DML and legacy Edge calls',directBusinessWrites.length===0,{violations:directBusinessWrites.length});
  check('browser runtime diagnostics',errors.length===0&&failed.length===0&&denied.length===0,{errors:errors.length,failedRequests:failed,blockedExternal:denied});
  await browser.close();save('.env.web-business-results.json',{observedAt:new Date().toISOString(),results});
}
if(results.some(r=>!r.pass))process.exitCode=1;
