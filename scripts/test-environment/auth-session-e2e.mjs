import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {config,assertStack,runtime,auth,save} from './environment.mjs';
const c=config();assertStack();
const accounts=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json')));
const results=[];
function check(label,pass,status){const r={label,pass,...(status?{status}:{})};results.push(r);console.log(JSON.stringify(r));}
try{
  for(const role of ['ADMIN','MANAGER','STAFF']) {
    const {email,password}=accounts[role];
    const session=await auth('token?grant_type=password',{email,password});
    check(role+' password session',!!session.access_token&&!!session.refresh_token);
    const refreshed=await auth('token?grant_type=refresh_token',{refresh_token:session.refresh_token});
    check(role+' refresh preserves identity',!!refreshed.access_token&&refreshed.user?.id===session.user.id);
    const r=await fetch(c.NEST_API_BASE_URL+'/auth/me/role',{headers:{Authorization:`Bearer ${refreshed.access_token}`},signal:AbortSignal.timeout(15000)});
    check(role+' refreshed JWT resolves trusted role',r.status===200&&(await r.json()).data?.role===role,r.status);
    const out=await fetch(c.SUPABASE_URL+'/auth/v1/logout?scope=local',{method:'POST',headers:{apikey:c.SUPABASE_ANON_KEY,Authorization:`Bearer ${refreshed.access_token}`},signal:AbortSignal.timeout(15000)});
    check(role+' logout succeeds',out.ok,out.status);
    const revoked=await fetch(c.SUPABASE_URL+'/auth/v1/token?grant_type=refresh_token',{method:'POST',headers:{apikey:c.SUPABASE_ANON_KEY,'Content-Type':'application/json'},body:JSON.stringify({refresh_token:refreshed.refresh_token}),signal:AbortSignal.timeout(15000)});
    check(role+' logout revokes refresh session',[400,401,403].includes(revoked.status),revoked.status);
  }
}catch{check('session workflow interrupted',false);}
save('.env.auth-session-results.json',{observedAt:new Date().toISOString(),results});
if(results.some(r=>!r.pass))process.exitCode=1;
