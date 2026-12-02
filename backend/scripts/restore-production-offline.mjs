// Never connects to a source DB. Execute only after Owner approval of the review package.
import {readFileSync,writeFileSync,existsSync} from 'node:fs';
import {resolve} from 'node:path';
import {execFileSync} from 'node:child_process';
import {createHash,randomBytes} from 'node:crypto';
import {RESTORE04 as p,assertRestore04Approval,assertRestore04Container} from '../../scripts/release/restore-target-guard.mjs';
const backup=resolve('D:/secure-review/final-release-04-20261202');
const sql=readFileSync('sql/release/final04_restore_prerequisites.review.sql','utf8');
const sha=value=>createHash('sha256').update(value).digest('hex');
assertRestore04Approval(process.env.WMS_RESTORE04_APPROVED,{sql:sha(Buffer.from(sql)),archive:sha(readFileSync(resolve(backup,'public-auth.dump'))),schema:sha(readFileSync(resolve(backup,'schema-verification.sql')))});
const docker=(args,input)=>execFileSync('docker',args,{input,encoding:'utf8',stdio:['pipe','pipe','pipe'],maxBuffer:32*1024*1024,timeout:120000});
const names=args=>docker(args).trim().split('\n');
if(names(['ps','-a','--format','{{.Names}}']).includes(p.name)||names(['volume','ls','--format','{{.Name}}']).includes(p.volume)||existsSync(resolve(backup,'.env.restore-password')))throw Error('Recovery resources already exist; preserve and review');
const exec=(args,input)=>docker(['exec','-i','-u','postgres','-e','PGOPTIONS=-c wms.restore_target='+p.name,p.name,...args],input);
let id;
const inspect=()=>JSON.parse(docker(['inspect',p.name]))[0];
const verify=()=>assertRestore04Container(inspect(),id,backup);
try{
  // Parent directory already has a private Windows ACL from backup creation.
  writeFileSync(resolve(backup,'.env.restore-password'),randomBytes(32).toString('base64url'),{mode:0o600,flag:'wx'});
  docker(['volume','create','--label','codex.task=final-release-04-restore',p.volume]);
  id=docker(['run','-d','--name',p.name,'--network','none','--label','codex.task=final-release-04-restore',
    '--mount',`type=volume,source=${p.volume},target=/var/lib/postgresql/data`,
    '--mount',`type=bind,source=${backup},target=/review,readonly`,
    '-e','POSTGRES_DB='+p.database,'-e','POSTGRES_PASSWORD_FILE=/review/.env.restore-password',p.image]).trim();
  verify();
  let ready=false;
  for(let n=0;n<40;n++){try{exec(['pg_isready','-q','-d',p.database]);ready=true;break;}catch{await new Promise(r=>setTimeout(r,500));}}
  if(!ready)throw Error('Recovery PostgreSQL unavailable');
  verify();exec(['psql','-d',p.database,'--set','ON_ERROR_STOP=1'],sql);
  verify();exec(['pg_restore','--exit-on-error','--no-owner','--no-privileges','--dbname='+p.database,'/review/public-auth.dump']);
  exec(['pg_restore','--data-only','--no-owner','--no-privileges','--file=/tmp/expected-data.sql','/review/public-auth.dump']);
  const expected=exec(['cat','/tmp/expected-data.sql']);
  const actual=exec(['pg_dump','-d',p.database,'--data-only','--no-owner','--no-privileges','--schema=public','--schema=auth']);
  function copies(source){
    const map=new Map();let key=null,rows=[];
    for(const line of source.split('\n')){
      if(line.startsWith('COPY ')&&line.endsWith(' FROM stdin;')){if(key)throw Error('Invalid COPY archive');key=line;rows=[];}
      else if(key&&line==='\\.'){map.set(key,{count:rows.length,hash:sha(JSON.stringify(rows.sort()))});key=null;}
      else if(key)rows.push(line);
    }
    if(key||map.size<12)throw Error('Incomplete COPY archive');return map;
  }
  const before=copies(expected),after=copies(actual);
  const rowsMatch=before.size===after.size&&[...before].every(([k,v])=>v.count===after.get(k)?.count&&v.hash===after.get(k)?.hash);
  if(!rowsMatch)throw Error('Restored row multiset mismatch');
  const counts=JSON.parse(exec(['psql','-d',p.database,'-At','-c',`SELECT json_build_object('businessTables',(SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),'triggers',(SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('public','auth') AND NOT t.tgisinternal),'unvalidatedConstraints',(SELECT count(*) FROM pg_constraint c JOIN pg_namespace n ON n.oid=c.connamespace WHERE n.nspname IN ('public','auth') AND NOT c.convalidated))`]));
  const result={observedAt:new Date().toISOString(),target:p.name,network:'none',publishedPorts:0,archiveSha256:p.archiveHash,
    sqlSha256:p.sqlHash,tablesRoundTripped:before.size,rowMultisetsMatch:true,...counts,ownerAclRestored:false,productionModified:false};
  writeFileSync('.env.restore04-result.json',JSON.stringify(result,null,2));console.log(JSON.stringify(result));
}catch(error){
  writeFileSync(resolve(backup,'.env.restore-error.log'),String(error.stderr??error.stack??'Recovery failure'));
  console.log(JSON.stringify({restore:'FAILED',privateArtifactsRetained:true}));process.exitCode=1;
}finally{
  if(id){verify();docker(['stop',id]);}
}
