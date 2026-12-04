import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync, renameSync } from 'node:fs';
import { createServer } from 'node:net';
import { generateKeyPairSync, randomBytes, randomUUID } from 'node:crypto';
import { resolve } from 'node:path';
import { root, runtime, dbName, docker, config, assertStack, save } from './environment.mjs';
import { TEST_PROJECT_ID } from './target-guard.mjs';
import { parseEnv } from 'node:util';

const cli = resolve(root, 'test-environment/tooling/node_modules/supabase/dist/supabase.js');
const action = process.argv[2];
const args = ['--workdir',runtime];
const privateFile = name => resolve(runtime,name);
function runCli(command) {
  const platform = JSON.parse(readFileSync(privateFile('.env.platform.json')));
  const env = { ...process.env, SUPABASE_DB_PASSWORD: platform.SUPABASE_DB_PASSWORD };
  delete env.SUPABASE_ACCESS_TOKEN; delete env.SUPABASE_PROJECT_ID;
  try { return execFileSync(process.execPath,[cli,...command,...args],{encoding:'utf8',env,stdio:['ignore','pipe','pipe'],maxBuffer:20*1024*1024}); }
  catch (error) {
    writeFileSync(privateFile('.env.cli-failure.log'),String(error.stdout ?? '')+String(error.stderr ?? ''));
    throw Error('Local Supabase command failed; private runtime log retained');
  }
}
function resources(kind) {
  const command = kind === 'containers' ? ['ps','-a'] : [kind,'ls'];
  return docker([...command,'--filter',`label=com.supabase.cli.project=${TEST_PROJECT_ID}`,'--format','{{json .}}'])
    .trim().split('\n').filter(Boolean).map(x=>JSON.parse(x));
}
function capture() {
  const c = JSON.parse(docker(['inspect',dbName]))[0];
  const volumeName = c.Mounts.find(m=>m.Destination==='/var/lib/postgresql/data')?.Name;
  if (c.Config.Labels['com.supabase.cli.project']!==TEST_PROJECT_ID ||
      resolve(c.Config.Labels['com.supabase.cli.workdir'])!==runtime || volumeName!==`supabase_db_${TEST_PROJECT_ID}`)
    throw Error('New stack identity failed');
  save('.env.identity.json',{containerId:c.Id,volumeName});
  const s=JSON.parse(runCli(['status','-o','json']));
  const previous=existsSync(privateFile('.env.test'))?parseEnv(readFileSync(privateFile('.env.test'),'utf8')):{};
  const ownedPrevious=previous.WMS_TEST_PROJECT_ID===TEST_PROJECT_ID && previous.SUPABASE_URL==='http://127.0.0.1:55421';
  const values={NODE_ENV:'test',WMS_TEST_PROJECT_ID:TEST_PROJECT_ID,ALLOW_LOCAL_AUTH_FOR_TESTS:'true',
    DATABASE_URL:s.DB_URL+'?schema=public',DIRECT_URL:s.DB_URL+'?schema=public',SUPABASE_URL:s.API_URL,
    SUPABASE_ANON_KEY:s.ANON_KEY,SUPABASE_SERVICE_ROLE_KEY:s.SERVICE_ROLE_KEY,
    NEST_API_BASE_URL:'http://127.0.0.1:3301/api/v1',WEB_BASE_URL:'http://127.0.0.1:8181',
    PORT:'3301',API_PREFIX:'/api/v1',CORS_ORIGINS:'http://127.0.0.1:8181',PRISMA_SKIP_CONNECT:'false',
    GEMINI_MODEL:ownedPrevious?(previous.GEMINI_MODEL||'gemini-3.5-flash-lite'):'gemini-3.5-flash-lite',
    GEMINI_API_KEY:ownedPrevious?(previous.GEMINI_API_KEY||''):''};
  if(existsSync(privateFile('.env.accounts.json'))) values.ROLE_PROVISIONER_ADMIN_IDS=JSON.parse(readFileSync(privateFile('.env.accounts.json'))).ADMIN.id;
  writeFileSync(privateFile('.env.test'),Object.entries(values).map(([k,v])=>k+'='+JSON.stringify(v)).join('\n'));
  config(); assertStack();
}
async function freePort(port) {
  await new Promise((resolvePromise,reject)=>{
    const server=createServer();server.once('error',()=>reject(Error(`Test port ${port} is occupied`)));
    server.listen(port,'127.0.0.1',()=>server.close(resolvePromise));
  });
}
if(action==='start') {
  mkdirSync(resolve(runtime,'supabase'),{recursive:true});
  if(existsSync(privateFile('.env.identity.json'))) {
    const volume=JSON.parse(readFileSync(privateFile('.env.identity.json'))).volumeName;
    if(volume!==`supabase_db_${TEST_PROJECT_ID}`) throw Error('Unexpected existing volume identity');
    const found=resources('volume');
    if(!found.some(v=>v.Name===volume)) throw Error('Owned test volume is missing; refusing implicit recreation');
  } else if([['ps','-a'],['volume','ls'],['network','ls']].some(command=>
    docker([...command,'--format','{{json .}}']).includes(TEST_PROJECT_ID))) {
    throw Error('Project already exists without an ownership manifest');
  }
  if(!resources('containers').some(c=>c.State==='running')) {
    for(const port of [55420,55421,55422,55423,55424]) await freePort(port);
  }
  writeFileSync(resolve(runtime,'supabase/config.jsonc'),readFileSync(resolve(root,'test-environment/config.json')));
  if(!existsSync(privateFile('.env.platform.json'))) save('.env.platform.json',{SUPABASE_DB_PASSWORD:randomBytes(24).toString('base64url')});
  const keys=resolve(runtime,'supabase/.env.signing-keys.json');
  if(!existsSync(keys)) {
    const {privateKey}=generateKeyPairSync('ec',{namedCurve:'prime256v1'});
    writeFileSync(keys,JSON.stringify([{...privateKey.export({format:'jwk'}),alg:'ES256',kid:randomUUID(),use:'sig',key_ops:['sign','verify']} ]));
  }
  runCli(['start','-x','realtime,storage-api,imgproxy,postgres-meta,studio,edge-runtime,logflare,vector,supavisor']);
  capture(); console.log('Isolated Supabase stack started; credentials remain private');
} else if(action==='stop') {
  config(); assertStack(); runCli(['stop']); console.log('Stopped only the isolated test stack; volumes retained');
} else if(action==='reset') {
  config(); assertStack();
  if(process.env.WMS_TEST_RESET!=='smartwms-business-e2e-01') throw Error('Explicit test reset identity is required');
  const stamp=Date.now();
  const hadRls=existsSync(privateFile('.env.rls-applied.json'));
  docker(['exec',dbName,'pg_dump','-U','postgres','-d','postgres','-Fc','-f','/tmp/wms-before-reset.dump']);
  mkdirSync(resolve(runtime,'backups'),{recursive:true});
  docker(['cp',`${dbName}:/tmp/wms-before-reset.dump`,resolve(runtime,`backups/before-reset-${stamp}.dump`)]);
  docker(['exec',dbName,'pg_restore','--list','/tmp/wms-before-reset.dump']);
  runCli(['db','reset','--local','--no-seed']); capture();
  for(const name of ['.env.accounts.json','.env.seed-progress.json']) if(existsSync(privateFile(name)))
    renameSync(privateFile(name),privateFile(name+`.before-${stamp}`));
  execFileSync(process.execPath,[resolve(root,'scripts/test-environment/bootstrap.mjs')],{stdio:'inherit'});
  execFileSync(process.execPath,[resolve(root,'scripts/test-environment/seed.mjs')],{stdio:'inherit'});
  if(hadRls) execFileSync(process.execPath,[resolve(root,'scripts/test-environment/apply-rls.mjs')],{
    stdio:'inherit',env:{...process.env,WMS_TEST_RLS_APPROVED:'0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5'}});
  console.log('Reset only the owned local test DB; pre-reset backup retained');
} else if(['seed','health','backend','test'].includes(action)) {
  config(); assertStack();
  const file=action==='test'?'business-e2e':action;
  execFileSync(process.execPath,[resolve(root,`scripts/test-environment/${file}.mjs`)],{stdio:'inherit'});
} else throw Error('Supported local actions: start, stop, reset, seed, health, backend, test');
