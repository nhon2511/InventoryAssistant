// Two explicitly authorized read-only AI requests; no draft/write endpoints or retries.
import {readFileSync,writeFileSync} from 'node:fs';
import {parseEnv} from 'node:util';
import {randomUUID} from 'node:crypto';
const source=process.env.RELEASE_CONFIG_ROOT;
if(!source||process.env.RELEASE_AI_READ_PROBE!=='two-read-only-requests')throw Error('Explicit limited production read probe required');
const back=parseEnv(readFileSync(`${source}/backend/.env`,'utf8'));
const front=parseEnv(readFileSync(`${source}/.env`,'utf8'));
const accounts=JSON.parse(readFileSync(`${source}/backend/.env.demo.json`));
const [email,account]=Object.entries(accounts).find(([,v])=>v.role==='STAFF');
const url=back.SUPABASE_URL||front.SUPABASE_URL;
if(!/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(url))throw Error('Unexpected production Auth host');
const key=back.SUPABASE_ANON_KEY||front.SUPABASE_ANON_KEY;
const base='https://smart-wms-api.onrender.com/api/v1';
const results=[];
try{
  const login=await fetch(url+'/auth/v1/token?grant_type=password',{method:'POST',headers:{apikey:key,'Content-Type':'application/json'},
    body:JSON.stringify({email,password:account.password}),signal:AbortSignal.timeout(15000)});
  if(!login.ok)throw Error('Auth unavailable');
  const token=(await login.json()).access_token;
  const headers={Authorization:`Bearer ${token}`,'Content-Type':'application/json'};
  const role=await fetch(base+'/auth/me/role',{headers,signal:AbortSignal.timeout(60000)});
  if(!role.ok||(await role.json()).data?.role!=='STAFF')throw Error('Trusted role verification failed');
  for(const[path,body]of [
    ['/ai/parse-intent',{text:'Kiểm tra tồn kho sản phẩm thử nghiệm không tồn tại.'}],
    ['/ai/query-stock',{sku:'RELEASE-READONLY-NONEXISTENT-'+randomUUID()}],
  ]){
    const startedAt=new Date().toISOString(),start=performance.now();
    try{
      const response=await fetch(base+path,{method:'POST',headers,body:JSON.stringify(body),signal:AbortSignal.timeout(45000)});
      const data=await response.json();
      results.push({path,startedAt,status:response.status,durationMs:Math.round(performance.now()-start),
        jsonEnvelope:data.success===true,hasNonemptyAnswer:typeof data.data?.answer==='string'&&data.data.answer.trim().length>0,
        emptyQueryItems:path==='/ai/query-stock'?Array.isArray(data.data?.items)&&data.data.items.length===0:undefined,
        understoodQueryIntent:path==='/ai/parse-intent'?data.data?.intent==='query_stock':undefined});
    }catch{results.push({path,startedAt,status:null,durationMs:Math.round(performance.now()-start),transportFailure:true});}
    if(results.length===1)await new Promise(resolve=>setTimeout(resolve,5000));
  }
}catch{results.push({stage:'setup',failed:true});process.exitCode=1;}
writeFileSync('.env.production-ai-read-probe.json',JSON.stringify({readOnly:true,automaticRetries:0,results},null,2));
console.log(JSON.stringify({readOnly:true,automaticRetries:0,results}));
