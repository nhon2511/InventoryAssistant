// Fixed read-only business paths; production Auth login only, never mutation/RPC/AI drafts.
import {readFileSync,writeFileSync} from 'node:fs';
import {parseEnv} from 'node:util';
const source=process.env.RELEASE_CONFIG_ROOT;
if(!source||process.env.RELEASE_PRODUCTION_SMOKE!=='read-only')throw Error('Explicit read-only production smoke required');
const back=parseEnv(readFileSync(`${source}/backend/.env`,'utf8')),front=parseEnv(readFileSync(`${source}/.env`,'utf8'));
const accounts=JSON.parse(readFileSync(`${source}/backend/.env.demo.json`));
const url=back.SUPABASE_URL||front.SUPABASE_URL,key=back.SUPABASE_ANON_KEY||front.SUPABASE_ANON_KEY;
if(!/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(url))throw Error('Unexpected production Auth host');
const base='https://smart-wms-api.onrender.com/api/v1',results=[];
function check(label,status,pass){const r={label,status,pass};results.push(r);console.log(JSON.stringify(r));}
async function get(path,token){return fetch(base+path,{headers:token?{Authorization:`Bearer ${token}`}:{},signal:AbortSignal.timeout(60000)});}
try{
  for(const path of ['/health/liveness','/health/readiness']){const r=await get(path);check(path,r.status,r.status===200);await r.body?.cancel();}
  for(const[label,token]of [['missing',null],['invalid','synthetic.invalid.token']]){const r=await get('/products',token);check(label+' token rejected',r.status,r.status===401);await r.body?.cancel();}
  for(const role of ['ADMIN','MANAGER','STAFF']){
    const pair=Object.entries(accounts).find(([,v])=>v.role===role);if(!pair)throw Error('Dedicated account missing');
    const[email,account]=pair;
    const login=await fetch(url+'/auth/v1/token?grant_type=password',{method:'POST',headers:{apikey:key,'Content-Type':'application/json'},body:JSON.stringify({email,password:account.password}),signal:AbortSignal.timeout(15000)});
    if(!login.ok)throw Error('Authentication unavailable');const session=await login.json();
    const current=await get('/auth/me/role',session.access_token);check(role+' trusted role',current.status,current.status===200&&(await current.json()).data?.role===role);
    for(const path of ['/products','/locations','/inventory/stock','/orders','/warehouse/ledger','/warehouse/reports','/warehouse/dashboard']){
      const r=await get(path,session.access_token);check(role+' GET '+path,r.status,r.status===200);await r.body?.cancel();
    }
    if(role==='STAFF'){
      const r=await fetch(url+`/rest/v1/warehouse_orders?select=id&created_by=neq.${session.user.id}&limit=1`,{headers:{apikey:key,Authorization:`Bearer ${session.access_token}`},signal:AbortSignal.timeout(15000)});
      const rows=await r.json();check('STAFF Direct API excludes other owners',r.status,r.status===200&&Array.isArray(rows)&&rows.length===0);
    }
  }
}catch{check('read-only smoke interrupted',null,false);}
const report={observedAt:new Date().toISOString(),readOnly:true,productionBusinessWrites:0,results};
writeFileSync('.env.release-smoke-readonly.json',JSON.stringify(report,null,2));
if(results.some(r=>!r.pass))process.exitCode=1;
