import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { config, assertStack, runtime, auth, sql, literal, save } from './environment.mjs';
const ordersOnly = process.argv.includes('--orders-only');
const c=config();assertStack();
const accounts=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json')));
const fixtures=ordersOnly ? null : JSON.parse(readFileSync(resolve(runtime,'.env.business-fixtures.json')));
const results=[];
const before=ordersOnly ? null : sql('SELECT count(*) FROM public.products');

function orderFixture(ownerId) {
  const row = sql(`
    SELECT o.id, i.id
    FROM public.warehouse_orders o
    JOIN public.warehouse_order_items i ON i.order_id = o.id
    WHERE o.created_by = ${literal(ownerId)}::uuid
    ORDER BY o.id, i.id
    LIMIT 1
  `);
  if (!row) throw Error('Local order scope verification requires an order with a line for each fixture owner');
  const [orderId, itemId] = row.split('|');
  return {orderId, itemId};
}

if (accounts.STAFF.id === accounts.MANAGER.id) throw Error('Local order fixture owners must be distinct');
const staffOrder = orderFixture(accounts.STAFF.id);
const managerOrder = orderFixture(accounts.MANAGER.id);

for(const role of ['ADMIN','MANAGER','STAFF']) {
  const u=accounts[role];const s=await auth('token?grant_type=password',{email:u.email,password:u.password});
  if (s.user?.id !== u.id) throw Error('Local Auth account does not match the fixture identity');
  async function direct(label,path,method='GET',body,expected=[200],testBody) {
    const r=await fetch(c.SUPABASE_URL+'/rest/v1/'+path,{method,headers:{apikey:c.SUPABASE_ANON_KEY,
      Authorization:`Bearer ${s.access_token}`,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined,
      signal:AbortSignal.timeout(15000)});
    let data;try{data=await r.json();}catch{data=null;}
    const result={label:`${role} ${label}`,status:r.status,pass:expected.includes(r.status)&&(!testBody||testBody(data))};
    results.push(result);console.log(JSON.stringify(result));
  }
  async function verifyOrderScope(label, fixture, visible) {
    for (const [table, id, kind] of [
      ['warehouse_orders', fixture.orderId, 'order'],
      ['warehouse_order_items', fixture.itemId, 'order line'],
    ]) {
      await direct(`${label} ${kind} scope`, `${table}?id=eq.${id}&select=id`, 'GET', undefined, [200],
        data => Array.isArray(data) && (visible ? data.length === 1 && data[0]?.id === id : data.length === 0));
    }
  }
  await verifyOrderScope('cross-owner', role === 'MANAGER' ? staffOrder : managerOrder, role !== 'STAFF');
  if (role === 'STAFF') await verifyOrderScope('own', staffOrder, true);
  if (ordersOnly) continue;

  await direct('catalog read','products?select=id');
  await direct('product direct create forbidden','products','POST',{name:'RLS blocked',sku:'RLS-BLOCKED',barcode:'RLS-BLOCKED'},[403]);
  await direct('product direct update forbidden',`products?id=eq.${fixtures.product.id}`,'PATCH',{name:'RLS blocked'},[403]);
  await direct('product direct delete forbidden',`products?id=eq.${fixtures.product.id}`,'DELETE',undefined,[403]);
  await direct('profile own display update',`profiles?id=eq.${u.id}`,'PATCH',{phone_number:'000-test-only'},[200,204]);
  await direct('profile role escalation forbidden',`profiles?id=eq.${u.id}`,'PATCH',{role:'ADMIN'},[403]);
  await direct('internal role registry forbidden','trusted_user_roles?select=role','GET',undefined,[403]);
  await direct('legacy RPC forbidden','rpc/confirm_outbound_order','POST',{p_order_id:crypto.randomUUID()},[403]);
  const r=await fetch(c.NEST_API_BASE_URL+'/auth/me/role',{headers:{Authorization:`Bearer ${s.access_token}`}});
  results.push({label:`${role} Nest JWT/DB role`,status:r.status,pass:r.status===200&&(await r.json()).data?.role===role});
}
if (!ordersOnly) results.push({label:'denied writes left product count unchanged',pass:sql('SELECT count(*) FROM public.products')===before});
save(ordersOnly ? '.env.rls-order-scope-results.json' : '.env.rls-results.json',{observedAt:new Date().toISOString(),results});
console.log(JSON.stringify({checks:results.length,passed:results.filter(x=>x.pass).length}));
if(results.some(x=>!x.pass))process.exitCode=1;
