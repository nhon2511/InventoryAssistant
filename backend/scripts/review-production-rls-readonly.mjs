// Explicit production READ ONLY catalog review. No business writes or RPC calls.
import { readFileSync,writeFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import { PrismaClient } from '@prisma/client';
import { createHash } from 'node:crypto';
const source=process.env.RELEASE_CONFIG_ROOT;
if(!source)throw Error('Explicit configuration directory required');
const back=parseEnv(readFileSync(`${source}/backend/.env`,'utf8'));
const front=parseEnv(readFileSync(`${source}/.env`,'utf8'));
const db=new PrismaClient({datasources:{db:{url:back.DATABASE_URL}},log:[]});
const tables=['profiles','products','locations','inventory_items','warehouse_orders','warehouse_order_items'];
let stage='catalog';
try{
  const catalog=await db.$transaction(async tx=>{
    await tx.$executeRaw`SET TRANSACTION READ ONLY`;
    await tx.$executeRaw`SET LOCAL statement_timeout='8000ms'`;
    const policies=await tx.$queryRaw`SELECT schemaname,tablename,policyname,permissive,roles,cmd,qual,with_check FROM pg_policies WHERE schemaname='public' ORDER BY tablename,policyname`;
    const grants=await tx.$queryRaw`SELECT grantee,table_name,privilege_type FROM information_schema.role_table_grants WHERE table_schema='public' AND grantee IN ('anon','authenticated','service_role') ORDER BY table_name,grantee,privilege_type`;
    const columns=await tx.$queryRaw`SELECT table_name,column_name,data_type,is_nullable FROM information_schema.columns WHERE table_schema='public' ORDER BY table_name,ordinal_position`;
    const functions=await tx.$queryRaw`SELECT p.proname,p.prosecdef,p.proconfig,pg_get_function_identity_arguments(p.oid) AS arguments,pg_get_functiondef(p.oid) AS definition FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname IN ('confirm_outbound_order','delivery_provision_signup','wms_is_inventory_manager')`;
    const rpc=await tx.$queryRaw`SELECT has_function_privilege('anon','public.confirm_outbound_order(uuid)','EXECUTE') AS anon,has_function_privilege('authenticated','public.confirm_outbound_order(uuid)','EXECUTE') AS authenticated`;
    const flags=await tx.$queryRaw`SELECT c.relname,c.relrowsecurity,c.relforcerowsecurity,pg_has_role(current_user,c.relowner,'USAGE') AS connection_is_owner FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='r' ORDER BY c.relname`;
    return {policies,grants,columns,functions,rpc,flags};
  },{timeout:20000});
  // Full DDL metadata remains private to generate an exact recovery script.
  writeFileSync('.env.production-rls-catalog.json',JSON.stringify(catalog,null,2));
  const summary={observedAt:new Date().toISOString(),readOnly:true,
    policies:catalog.policies.filter(p=>tables.includes(p.tablename)).map(p=>({table:p.tablename,name:p.policyname,roles:p.roles,command:p.cmd,
      writeAll:p.with_check==='true',readAll:p.qual==='true',definitionSha256:createHash('sha256').update(JSON.stringify(p)).digest('hex')})),
    grants:catalog.grants.filter(g=>tables.includes(g.table_name)),rpc:catalog.rpc,
    tables:catalog.flags,modelColumns:catalog.columns.length,
    functions:catalog.functions.map(f=>({name:f.proname,securityDefiner:f.prosecdef,arguments:f.arguments,
      definitionSha256:createHash('sha256').update(f.definition).digest('hex')})),
    bypassProof:{writeProbeExecuted:false}};
  const users=JSON.parse(readFileSync(`${source}/backend/.env.demo.json`));
  stage='Auth login';
  const [email,user]=Object.entries(users).find(([,v])=>v.role==='STAFF');
  const url=back.SUPABASE_URL||front.SUPABASE_URL,key=back.SUPABASE_ANON_KEY||front.SUPABASE_ANON_KEY;
  const login=await fetch(`${url}/auth/v1/token?grant_type=password`,{method:'POST',headers:{apikey:key,'Content-Type':'application/json'},body:JSON.stringify({email,password:user.password}),signal:AbortSignal.timeout(15000)});
  if(login.ok){
    const session=await login.json();
    stage='Direct API GET';
    const r=await fetch(`${url}/rest/v1/warehouse_orders?select=id&created_by=neq.${session.user.id}&limit=1`,{
      headers:{apikey:key,Authorization:`Bearer ${session.access_token}`},signal:AbortSignal.timeout(10000)});
    const data=await r.json();
    summary.bypassProof.directStaffOrderReadStatus=r.status;
    summary.bypassProof.staffCanReadOtherOwnerOrder=Array.isArray(data)&&data.length>0;
    writeFileSync('.env.production-rls-summary.json',JSON.stringify(summary,null,2));
    stage='Render role GET';
    const role=await fetch('https://smart-wms-api.onrender.com/api/v1/auth/me/role',{
      headers:{Authorization:`Bearer ${session.access_token}`},signal:AbortSignal.timeout(30000)});
    summary.bypassProof.renderRoleStatus=role.status;
    summary.bypassProof.renderResolvesStaff=(await role.json()).data?.role==='STAFF';
  }else summary.bypassProof.loginStatus=login.status;
  writeFileSync('.env.production-rls-summary.json',JSON.stringify(summary,null,2));
  console.log(JSON.stringify({readOnly:true,policies:summary.policies,legacyRpc:summary.rpc,bypassProof:summary.bypassProof}));
}catch(error){console.log(JSON.stringify({review:'FAILED',stage,code:/^P\d{4}$/.test(error?.code??'')?error.code:'UNAVAILABLE',details:'suppressed'}));process.exitCode=1;}
finally{await db.$disconnect();}
