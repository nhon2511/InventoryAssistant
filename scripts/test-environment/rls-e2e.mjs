import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { config, assertStack, runtime, auth, sql, literal, save } from './environment.mjs';
const c=config();assertStack();
const accounts=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json')));
const fixtures=JSON.parse(readFileSync(resolve(runtime,'.env.business-fixtures.json')));
const results=[];
const before=sql('SELECT count(*) FROM public.products');
for(const role of ['ADMIN','MANAGER','STAFF']) {
  const u=accounts[role];const s=await auth('token?grant_type=password',{email:u.email,password:u.password});
  async function direct(label,path,method='GET',body,expected=[200],testBody) {
    const r=await fetch(c.SUPABASE_URL+'/rest/v1/'+path,{method,headers:{apikey:c.SUPABASE_ANON_KEY,
      Authorization:`Bearer ${s.access_token}`,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined});
    let data;try{data=await r.json();}catch{data=null;}
    const result={label:`${role} ${label}`,status:r.status,pass:expected.includes(r.status)&&(!testBody||testBody(data))};
    results.push(result);console.log(JSON.stringify(result));
  }
  await direct('catalog read','products?select=id');
  await direct('product direct create forbidden','products','POST',{name:'RLS blocked',sku:'RLS-BLOCKED',barcode:'RLS-BLOCKED'},[403]);
  await direct('product direct update forbidden',`products?id=eq.${fixtures.product.id}`,'PATCH',{name:'RLS blocked'},[403]);
  await direct('product direct delete forbidden',`products?id=eq.${fixtures.product.id}`,'DELETE',undefined,[403]);
  await direct('profile own display update',`profiles?id=eq.${u.id}`,'PATCH',{phone_number:'000-test-only'},[200,204]);
  await direct('profile role escalation forbidden',`profiles?id=eq.${u.id}`,'PATCH',{role:'ADMIN'},[403]);
  await direct('internal role registry forbidden','trusted_user_roles?select=role','GET',undefined,[403]);
  await direct('legacy RPC forbidden','rpc/confirm_outbound_order','POST',{p_order_id:crypto.randomUUID()},[403]);
  const other=sql(`SELECT id FROM public.warehouse_orders WHERE created_by=${literal(accounts.MANAGER.id)}::uuid LIMIT 1`);
  await direct('cross-owner order scope',`warehouse_orders?id=eq.${other}&select=id`,'GET',undefined,[200],
    data=>Array.isArray(data)&&data.length===(role==='STAFF'?0:1));
  const r=await fetch(c.NEST_API_BASE_URL+'/auth/me/role',{headers:{Authorization:`Bearer ${s.access_token}`}});
  results.push({label:`${role} Nest JWT/DB role`,status:r.status,pass:r.status===200&&(await r.json()).data?.role===role});
}
results.push({label:'denied writes left product count unchanged',pass:sql('SELECT count(*) FROM public.products')===before});
save('.env.rls-results.json',{observedAt:new Date().toISOString(),results});
console.log(JSON.stringify({checks:results.length,passed:results.filter(x=>x.pass).length}));
if(results.some(x=>!x.pass))process.exitCode=1;
