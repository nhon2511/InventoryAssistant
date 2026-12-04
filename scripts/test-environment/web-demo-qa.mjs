import {chromium} from 'playwright';
import {readFileSync,mkdirSync} from 'node:fs';
import {resolve} from 'node:path';
import {randomBytes} from 'node:crypto';
import {config,assertStack,runtime,auth,sql,literal,save} from './environment.mjs';
const c=config();assertStack();
const accounts=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json')));
const redactValues=Object.values(accounts).flatMap(a=>[a.email,a.password]);
const sizes={desktop:[1920,1080],laptop:[1366,768],tablet:[768,1024],mobile:[390,844]};
const selected=process.argv[2]??'desktop';if(!sizes[selected])throw Error('Known viewport required');
if(process.argv[3]&&!['business','states','reports'].includes(process.argv[3]))throw Error('Known QA mode required');
const [width,height]=sizes[selected],prefix=`QA05-${selected.toUpperCase()}-${Date.now()}`;
const evidence=resolve(runtime,'.env.qa05-web',selected);mkdirSync(evidence,{recursive:true});
const results=[],errors=[],failures=[],blocked=[];let step='start',fault=null;
const browser=await chromium.launch({headless:true,executablePath:process.env.PLAYWRIGHT_CHROME_PATH||'C:/Program Files/Google/Chrome/Application/chrome.exe'});
const context=await browser.newContext({viewport:{width,height},timezoneId:'Asia/Ho_Chi_Minh',serviceWorkers:'block'});const page=await context.newPage();page.setDefaultTimeout(30000);
page.on('pageerror',()=>errors.push({step,type:'pageerror'}));
page.on('console',m=>{if(/RenderFlex overflowed|EXCEPTION CAUGHT BY/.test(m.text()))errors.push({step,type:'Flutter layout/runtime exception'});else if(m.type()==='error'&&!fault&&step!=='AI mock errors')errors.push({step,type:'console error'});});
page.on('requestfailed',r=>{if(!fault&&r.url().startsWith(c.NEST_API_BASE_URL))failures.push({step,path:new URL(r.url()).pathname.replace(/[\da-f-]{36}/g,':id')});});
await page.route('**/*',async route=>{
 const r=route.request(),u=new URL(r.url());
 if(u.origin===c.SUPABASE_URL&&(u.pathname.startsWith('/functions/v1/')||(u.pathname.startsWith('/rest/v1/')&&!u.pathname.startsWith('/rest/v1/profiles')&&!['GET','HEAD'].includes(r.method())))){blocked.push('Direct business write');return route.abort();}
 if(u.origin===new URL(c.NEST_API_BASE_URL).origin&&u.pathname==='/api/v1/products'&&r.method()==='GET'){
  if(fault)console.log(JSON.stringify({injectedFault:fault}));
  if(fault==='empty')return route.fulfill({status:200,contentType:'application/json',body:'{"success":true,"data":[]}'});
  if(fault==='loading'){await new Promise(r=>setTimeout(r,4000));return route.continue();}
  if(fault==='offline')return route.abort();
  if(fault===401||fault===503)return route.fulfill({status:fault,contentType:'application/json',body:JSON.stringify({success:false,statusCode:fault})});
 }
 if([c.WEB_BASE_URL,c.SUPABASE_URL,new URL(c.NEST_API_BASE_URL).origin].includes(u.origin))return route.continue();
 if(['GET','HEAD'].includes(r.method())&&['www.gstatic.com','fonts.gstatic.com','fonts.googleapis.com'].includes(u.hostname))return route.continue();
 blocked.push('Unexpected external origin');return route.abort();
});
function check(label,pass,actual){results.push({label,status:pass?'PASS':'FAIL',...(actual===undefined?{}:{actual})});console.log(JSON.stringify(results.at(-1)));if(!pass)throw Error('QA assertion failed');}
async function semantics(){await page.waitForFunction(()=>document.querySelector('flt-semantics-placeholder,flt-semantics'));const p=page.locator('flt-semantics-placeholder');if(await p.count())await p.evaluate(e=>e.click());await page.locator('flt-semantics').first().waitFor({state:'attached'});}
async function go(path){await page.goto(c.WEB_BASE_URL+'/#/'+path);await semantics();await page.waitForTimeout(400);}
async function visible(locator){
 for(let n=0;n<40;n++){
  if(await locator.count()){const box=await locator.boundingBox();if(box&&box.y+box.height/2>=20&&box.y+box.height/2<height-5)return locator;const direction=box&&box.y<40?-1:1;await page.mouse.move(width*.7,height*.6);await page.mouse.wheel(0,direction*350);}
  else{await page.mouse.move(width*.7,height*.6);await page.mouse.wheel(0,350);}
  await page.waitForTimeout(100);
 }throw Error('UI target not reachable: '+locator.toString());
}
async function click(name){const x=page.getByRole('button',{name,exact:true}).last();await visible(x);await x.click();}
async function field(label,value){const x=page.getByLabel(label,{exact:true}).last();await visible(x);await x.click();await x.press('ControlOrMeta+A');await x.pressSequentially(value,{delay:8});await x.press('Tab');await page.waitForTimeout(100);}
async function choose(label,pattern=prefix){const escaped=label.replace(/[.*+?^${}()|[\]\\]/g,'\\$&');const b=page.getByRole('button',{name:new RegExp('^'+escaped+'(?: |$)')}).last();await visible(b);await b.click();const target=page.getByRole('menuitem',{name:new RegExp(pattern)}).first();for(let n=0;n<200&&!await target.count();n++){await page.getByRole('menu').hover();await page.mouse.wheel(0,150);await page.waitForTimeout(100);}if(!await target.count())throw Error('Dropdown target missing: '+label);await target.click();}
async function sendChat(text){const chat=page.getByRole('textbox').last();await chat.click();await chat.press('ControlOrMeta+A');await chat.pressSequentially(text,{delay:15});await chat.press('Tab');await page.waitForTimeout(200);await click('Gửi tin nhắn');}
async function screenshot(name){await page.screenshot({path:resolve(evidence,name+'.png')});}
async function apiResponse(method,path,button,confirm=false){const pending=page.waitForResponse(r=>new URL(r.url()).pathname==='/api/v1/'+path&&r.request().method()===method);await click(button);if(confirm)await click('Xác nhận');const r=await pending;check(step+' HTTP',r.ok(),r.status());return r.status()===204?null:(await r.json()).data;}
async function login(role){step=role+' login';await go('login');await field('Email',accounts[role].email);await field('Mật khẩu',accounts[role].password);const pending=page.waitForResponse(r=>r.url().endsWith('/api/v1/auth/me/role'));await click('Đăng nhập');const r=await pending;check(step,r.status()===200&&(await r.json()).data?.role===role);await page.getByRole('button',{name:/^Menu tài khoản(?: |$)/}).waitFor();await page.waitForTimeout(500);}
async function logout(){await go('profile');await click('Đăng xuất');await click('Xác nhận');await page.getByRole('button',{name:'Đăng nhập',exact:true}).waitFor();}
let product,location;const orders=[];
function stock(){return JSON.parse(sql(`SELECT json_build_object('onHand',coalesce(sum(quantity_on_hand),0),'reserved',coalesce(sum(quantity_reserved),0),'ledger',(SELECT count(*) FROM public.stock_ledger WHERE product_id=${literal(product.id)}::uuid)) FROM public.inventory_items WHERE product_id=${literal(product.id)}::uuid`));}
let verifier;
async function verify(label,onHand,reserved,ledger){
 const actual=stock();check(label,actual.onHand===onHand&&actual.reserved===reserved&&(ledger===undefined||actual.ledger===ledger),actual);
 verifier??=await auth('token?grant_type=password',accounts.MANAGER);
 const response=await fetch(c.NEST_API_BASE_URL+'/inventory/stock?productId='+product.id,{headers:{Authorization:'Bearer '+verifier.access_token}});
 const rows=(await response.json()).data;
 check(label+' API balance',response.status===200&&rows.reduce((n,r)=>n+r.quantityOnHand,0)===onHand&&rows.reduce((n,r)=>n+r.quantityReserved,0)===reserved);
 if(onHand){const previous=page.url();await go('products/'+product.id);await page.getByText(/Thực có:/).first().waitFor();const rendered=(await page.locator('body').ariaSnapshot()).replace(/\s+/g,' ');for(const row of rows)check(label+' UI stock row',rendered.includes('Thực có: '+row.quantityOnHand+' · Giữ chỗ: '+row.quantityReserved+' Lô: '+row.lotNumber));await page.goto(previous);await semantics();await page.waitForTimeout(400);}
}
async function expiry(value){const b=page.getByRole('button',{name:'Chọn hạn sử dụng',exact:true}).last();await visible(b);await b.click();await click('Chuyển sang chế độ nhập');await page.getByLabel('Nhập ngày',{exact:true}).fill(value);await page.waitForTimeout(300);await click('OK');await page.getByRole('button',{name:'OK',exact:true}).waitFor({state:'hidden'});await page.waitForTimeout(300);}
async function line(lot,quantity,date){await choose('Sản phẩm *');await choose('Vị trí *');await field('Số lượng *',String(quantity));await field('Số lô (tùy chọn)',lot);if(date)await expiry(date);}
async function approve(order){await logout();await login('MANAGER');step='manager approve';await go(order.type.toLowerCase()+'/'+order.id);const o=await apiResponse('POST','orders/'+order.id+'/review','Duyệt',true);await logout();await login('STAFF');return o;}
async function complete(order){step='owner complete';await go(order.type.toLowerCase()+'/'+order.id);for(const item of order.items){const x=page.getByRole('textbox',{name:new RegExp('dự kiến '+item.expectedQuantity+'$')});await visible(x);await x.click();await x.press('ControlOrMeta+A');await x.pressSequentially(String(item.expectedQuantity));await x.press('Tab');}await apiResponse('POST','orders/'+order.id+'/confirm','Xác nhận tồn kho',true);check('completed status versus DB',sql(`SELECT status FROM public.warehouse_orders WHERE id=${literal(order.id)}::uuid`)==='COMPLETED');}
async function readonlyReports(){
 step='quiescent dashboard/report totals';
 const expected=JSON.parse(sql(`SELECT json_build_object('skus',(SELECT count(DISTINCT product_id) FROM public.inventory_items WHERE quantity_on_hand>0),'low',(SELECT count(*) FROM public.products p WHERE coalesce((SELECT sum(quantity_on_hand-quantity_reserved) FROM public.inventory_items WHERE product_id=p.id),0)<p.min_safety_stock),'units',(SELECT json_object_agg(unit,total) FROM (SELECT p.unit,sum(i.quantity_on_hand) total FROM public.inventory_items i JOIN public.products p ON p.id=i.product_id GROUP BY p.unit) x))`));
 const session=await auth('token?grant_type=password',accounts.MANAGER);
 async function read(path){const r=await fetch(c.NEST_API_BASE_URL+path,{headers:{Authorization:'Bearer '+session.access_token}});check('readonly '+path.replace(/[a-f0-9-]{36}/g,':id'),r.status===200);return(await r.json()).data;}
 const products=await read('/products'),stock=await read('/inventory/stock'),units={};for(const r of stock){const unit=products.find(p=>p.id===r.productId).unit;units[unit]=(units[unit]??0)+r.quantityOnHand;}
 const available=id=>stock.filter(r=>r.productId===id).reduce((n,r)=>n+r.quantityOnHand-r.quantityReserved,0);
 check('API versus PostgreSQL aggregate',new Set(stock.filter(r=>r.quantityOnHand>0).map(r=>r.productId)).size===expected.skus&&products.filter(p=>available(p.id)<p.minSafetyStock).length===expected.low&&JSON.stringify(Object.entries(units).sort())===JSON.stringify(Object.entries(expected.units).sort()),expected);
 await go('');await page.getByText(/Sản phẩm đang có tồn/).first().waitFor();let rendered=(await page.locator('body').ariaSnapshot()).replace(/\s+/g,' ');
 check('dashboard SKU and low-stock versus DB',rendered.includes('Sản phẩm đang có tồn '+expected.skus+' SKU')&&rendered.includes('Dưới mức an toàn '+expected.low+' SKU'));await screenshot('12-reconciled-dashboard');
 for(let n=0;n<3;n++){await page.mouse.move(width*.7,height*.6);await page.mouse.wheel(0,300);await page.waitForTimeout(150);rendered+=' '+(await page.locator('body').ariaSnapshot()).replace(/\s+/g,' ');}
 for(const[unit,total]of Object.entries(expected.units))check('dashboard unit '+unit,rendered.includes(total+' '+unit));
 await go('reports');await page.getByRole('group',{name:/^Báo cáo kho /}).waitFor();rendered=(await page.locator('body').ariaSnapshot()).replace(/\s+/g,' ');for(const[unit,total]of Object.entries(expected.units))check('reports unit '+unit+' versus API/DB',rendered.includes(unit+' '+total));
 await screenshot('10-reconciled-report');
 const record=JSON.parse(sql(`SELECT json_build_object('id',id,'createdAt',created_at) FROM public.warehouse_orders ORDER BY created_at DESC LIMIT 1`)),order=await read('/orders/'+record.id);
 check('order creation instant versus DB',new Date(order.createdAt).getTime()===new Date(record.createdAt).getTime());
 await go(order.type.toLowerCase()+'/'+order.id);await page.getByText(/Ngày tạo:/).first().waitFor();const date=new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Ho_Chi_Minh',day:'2-digit',month:'2-digit',year:'numeric',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(new Date(record.createdAt)).replace(',','');
 check('order timestamp displays device local time',(await page.locator('body').ariaSnapshot()).includes('Ngày tạo: '+date));await screenshot('11-local-order-time');
 const fefoId=sql(`SELECT o.id FROM public.warehouse_orders o WHERE o.type='OUTBOUND' AND o.status='COMPLETED' AND o.id IN (SELECT i.order_id FROM public.warehouse_order_items i JOIN public.products p ON p.id=i.product_id WHERE p.sku LIKE 'QA05-%' GROUP BY i.order_id HAVING count(*)=2 AND sum(i.expected_quantity)=12) ORDER BY o.created_at DESC LIMIT 1`),fefo=await read('/orders/'+fefoId);check('readonly completed FEFO split',fefo.items.length===2&&fefo.items.some(i=>i.expectedQuantity===10&&i.actualQuantity===10)&&fefo.items.some(i=>i.expectedQuantity===2&&i.actualQuantity===2));await go('outbound/'+fefoId);await page.getByText(/Dự kiến: 10 · Thực tế: 10/).first().waitFor();await screenshot('13-reconciled-fefo');
}
async function catalogCrud(){
 const temporary=prefix+'-TEMP';step='catalog create for deletion';await go('products');await click('Thêm');for(const[k,v]of Object.entries({'Tên sản phẩm':temporary,SKU:temporary,'Mã vạch':temporary,'Đơn vị':'Pcs'}))await field(k,v);const p=await apiResponse('POST','products','Lưu');
 step='catalog edit';await go('products/'+p.id);await click('Sửa');await field('Tên sản phẩm',temporary+'-EDIT');await apiResponse('PUT','products/'+p.id,'Lưu');await page.getByRole('button',{name:'Lưu',exact:true}).waitFor({state:'hidden'});check('edited product versus DB',sql(`SELECT name FROM public.products WHERE id=${literal(p.id)}::uuid`)===temporary+'-EDIT');
 step='catalog delete';await apiResponse('DELETE','products/'+p.id,'Xóa',true);check('deleted product versus DB',sql(`SELECT count(*) FROM public.products WHERE id=${literal(p.id)}::uuid`)==='0');
 step='location create for deletion';await go('locations');await click('Thêm');for(const[k,v]of Object.entries({'Khu (Zone)':temporary,'Dãy (Aisle)':'A','Kệ (Rack)':'R','Ô (Bin)':'B','Mã vạch vị trí':temporary}))await field(k,v);const l=await apiResponse('POST','locations','Lưu');await page.getByRole('button',{name:'Lưu',exact:true}).waitFor({state:'hidden'});await field('Tìm khu, dãy, kệ, ô hoặc mã vạch',temporary);
 step='location edit';await click('Thao tác vị trí');await page.getByRole('menuitem',{name:'Sửa',exact:true}).click();await field('Ô (Bin)','EDIT');await apiResponse('PUT','locations/'+l.id,'Lưu');await page.getByRole('button',{name:'Lưu',exact:true}).waitFor({state:'hidden'});check('edited location versus DB',sql(`SELECT bin_code FROM public.locations WHERE id=${literal(l.id)}::uuid`)==='EDIT');
 step='location delete';await click('Thao tác vị trí');const pending=page.waitForResponse(r=>new URL(r.url()).pathname==='/api/v1/locations/'+l.id&&r.request().method()==='DELETE');await page.getByRole('menuitem',{name:'Xóa',exact:true}).click();await click('Xác nhận');check('location delete HTTP',(await pending).status()===204);check('deleted location versus DB',sql(`SELECT count(*) FROM public.locations WHERE id=${literal(l.id)}::uuid`)==='0');
}
try{
 if(process.argv[3]==='reports'){await login('MANAGER');await readonlyReports();}else{
 if(process.argv[3]==='states'){await login('MANAGER');}else{
 step='registration';await go('register');await click('Đăng ký');await page.getByText('Vui lòng nhập họ và tên',{exact:true}).last().waitFor();check('registration required-field validation',true);
 const signupEmail=`qa05-${Date.now()}@wms-test.invalid`,signupPassword=randomBytes(24).toString('base64url');
 redactValues.push(signupEmail,signupPassword);
 for(const[k,v]of Object.entries({'Họ và tên':'QA05 Synthetic Signup',Email:signupEmail,'Mật khẩu':signupPassword}))await field(k,v);
 const registered=page.waitForResponse(r=>r.url().includes('/auth/v1/signup'));await click('Đăng ký');check('UI signup',(await registered).ok());await page.getByRole('button',{name:/^Menu tài khoản(?: |$)/}).waitFor();check('signup trusted STAFF role',sql(`SELECT role FROM public.trusted_user_roles WHERE user_id=(SELECT id FROM auth.users WHERE email=${literal(signupEmail)})`)==='STAFF');await logout();
 await login('ADMIN');await catalogCrud();step='admin create product';await go('products');await click('Thêm');for(const[k,v]of Object.entries({'Tên sản phẩm':prefix,SKU:prefix,'Mã vạch':prefix,'Đơn vị':'Pcs'}))await field(k,v);product=await apiResponse('POST','products','Lưu');check('product UI/API/DB',sql(`SELECT sku FROM public.products WHERE id=${literal(product.id)}::uuid`)===prefix);
 step='admin create location';await go('locations');await click('Thêm');for(const[k,v]of Object.entries({'Khu (Zone)':prefix,'Dãy (Aisle)':'A','Kệ (Rack)':'R','Ô (Bin)':'B','Mã vạch vị trí':prefix}))await field(k,v);location=await apiResponse('POST','locations','Lưu');await screenshot('01-admin-location');await logout();
 await login('STAFF');step='staff permissions';await go('products');check('STAFF cannot create catalog',await page.getByRole('button',{name:'Thêm',exact:true}).count()===0);
 step='multi LOT inbound';await go('inbound/new');await click('Xác nhận lưu nháp');check('empty order validation visible',await page.getByText('Chọn sản phẩm.',{exact:false}).count()>0||await page.getByText('Chọn sản phẩm',{exact:false}).count()>0);
 await line(prefix+'-EARLY',10,'31/01/2030');await click('Thêm dòng hàng');await line(prefix+'-LATE',20,'31/12/2030');const inbound=await apiResponse('POST','orders/draft','Xác nhận lưu nháp');orders.push(inbound.id);check('two LOTs and dates saved',inbound.items.length===2&&inbound.items.find(x=>x.lotNumber===prefix+'-EARLY')?.expiryDate?.startsWith('2030-01-31')&&inbound.items.find(x=>x.lotNumber===prefix+'-LATE')?.expiryDate?.startsWith('2030-12-31'));await verify('draft inbound has no stock',0,0,0);const approvedIn=await approve(inbound);await verify('approved inbound has no stock',0,0,0);await complete(approvedIn);await verify('inbound UI/API/DB stock',30,0,2);await screenshot('02-inbound-completed');
 step='auto FEFO';await go('outbound/new');await choose('Sản phẩm *');await choose('Vị trí *');await page.getByRole('switch',{name:/Tự động phân bổ LOT/}).click();await field('Số lượng *','12');const outbound=await apiResponse('POST','orders/draft','Xác nhận lưu nháp');orders.push(outbound.id);check('FEFO selects EARLY10 LATE2',outbound.items.length===2&&outbound.items.find(x=>x.lotNumber===prefix+'-EARLY')?.expectedQuantity===10&&outbound.items.find(x=>x.lotNumber===prefix+'-LATE')?.expectedQuantity===2);await verify('outbound draft no reservation',30,0,2);const approvedOut=await approve(outbound);await verify('approved outbound reserves12',30,12,2);await complete(approvedOut);await verify('outbound stock and ledger',18,0,4);await screenshot('03-fefo-completed');
 step='manual LOT';await go('outbound/new');await choose('Sản phẩm *');await choose('Vị trí *');await choose('Lô tồn kho *',prefix+'-LATE');await field('Số lượng *','1');const manual=await apiResponse('POST','orders/draft','Xác nhận lưu nháp');check('manual LOT preserved',manual.items[0].lotNumber===prefix+'-LATE');await complete(await approve(manual));await verify('manual stock',17,0,5);
 await logout();await login('MANAGER');step='stocktake';await go('stocktake');await choose('Dòng tồn kho',prefix+'-LATE');await field('Lý do kiểm kê','QA05 synthetic count');await field('Số lượng đếm thực tế','18');await apiResponse('POST','warehouse/counts','Lưu kiểm kê');await verify('count adjustment and ledger',18,0,6);await choose('Dòng tồn kho',prefix+'-LATE');await page.getByText('50 biến động gần nhất',{exact:true}).waitFor();await page.getByText(/ADJUSTMENT: \+1 · Tồn 18/).waitFor();check('ledger UI count delta and balance',true);await screenshot('04-stocktake-ledger');
 step='dashboard';await go('');await page.getByRole('heading',{name:'VẬN HÀNH KHO',exact:true}).waitFor();await screenshot('05-dashboard');check('dashboard rendered',true);
 step='reports';await go('reports');await page.getByRole('group',{name:/^Báo cáo kho /}).waitFor();check('reports rendered',true);await screenshot('06-reports');
 step='AI mock query';await go('ai-chat');await sendChat('Kho còn bao nhiêu '+prefix+'?');await page.getByText(/^MOCK Gemini:/).waitFor();check('AI query via explicit MOCK SDK',true);await screenshot('07-ai-mock');
 step='AI mock draft';await sendChat('Tạo phiếu nhập 2 '+prefix);await page.getByRole('button',{name:'Mở form để kiểm tra',exact:true}).waitFor();await click('Mở form để kiểm tra');const aiDraft=await apiResponse('POST','orders/draft','Xác nhận lưu nháp');check('AI assisted draft enters review workflow',aiDraft.status==='PENDING');await verify('AI draft no stock mutation',18,0,6);step='manager approves AI draft';await go('inbound/'+aiDraft.id);await apiResponse('POST','orders/'+aiDraft.id+'/review','Duyệt',true);await verify('AI approval no stock mutation',18,0,6);
 }
 step='empty state';fault='empty';await go('products');await page.reload();await semantics();await page.getByRole('button',{name:/^Menu tài khoản(?: |$)/}).waitFor();await go('products');await page.getByText('Không có sản phẩm phù hợp. Hãy đổi từ khóa hoặc bộ lọc.',{exact:true}).waitFor();check('empty state',true);await screenshot('08-empty');
 step='loading state';fault='loading';await go('products');await page.reload();await semantics();await page.getByRole('button',{name:/^Menu tài khoản(?: |$)/}).waitFor();await go('products');check('loading indicator',await page.getByText('Đang tải dữ liệu...',{exact:true}).count()>0);await page.getByText('Tra cứu SKU, mã vạch và đơn vị hàng hóa.',{exact:true}).waitFor();check('loading resolves',true);
 step='network error';fault='offline';await go('products');await page.reload();await semantics();await page.getByRole('button',{name:/^Menu tài khoản(?: |$)/}).waitFor();await go('products');await page.getByRole('button',{name:'Thử lại',exact:true}).waitFor();check('network failure has retry',true);await screenshot('09-error');fault=null;await click('Thử lại');await page.getByText('Tra cứu SKU, mã vạch và đơn vị hàng hóa.',{exact:true}).waitFor();check('network recovery',true);
 step='session expired';fault=401;await go('products');await page.reload();await semantics();await page.getByRole('button',{name:/^Menu tài khoản(?: |$)/}).waitFor();await go('products');await page.getByText('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',{exact:true}).waitFor();await click('Đăng nhập lại');await page.getByRole('button',{name:'Đăng nhập',exact:true}).waitFor();check('expired session action',await page.getByRole('button',{name:'Đăng nhập',exact:true}).count()>0);fault=null;
}
}catch(e){results.push({label:step,status:'FAIL',errorType:e.name,detail:redactValues.reduce((m,v)=>m.replaceAll(v,'[REDACTED]'),e.message).slice(0,300),frame:e.stack?.split('\n').find(x=>x.includes('web-demo-qa.mjs'))?.trim()});console.log(JSON.stringify(results.at(-1)));let snapshot=await page.locator('body').ariaSnapshot();for(const value of redactValues)snapshot=snapshot.replaceAll(value,'[REDACTED]');save(`.env.qa05-debug-${selected}.json`,{step,route:new URL(page.url()).hash,snapshot});}
finally{results.push({label:'runtime diagnostics',status:errors.length||failures.length||blocked.length?'FAIL':'PASS',actual:{errors,failures,blocked}});await browser.close();save(`.env.qa05-web-${selected}${process.argv[3]?'-'+process.argv[3]:''}.json`,{observedAt:new Date().toISOString(),viewport:{width,height},prefix,aiMode:'MOCK_SDK_NOT_LIVE',results,evidenceDirectory:evidence});}
if(results.some(x=>x.status==='FAIL'))process.exitCode=1;
