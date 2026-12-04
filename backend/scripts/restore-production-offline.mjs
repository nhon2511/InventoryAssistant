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
const resume=process.env.WMS_RESTORE04_RESUME_ID;
const listHash='bf94683f3eac26d2bbd04085d667a36d4ac64228f88b5fbea54b40b719db9fc6';
const continueArchive=process.env.WMS_RESTORE04_EMPTY_SCHEMAS_APPROVED;
if(continueArchive&&(continueArchive!==listHash||!resume||sha(readFileSync(resolve(backup,'restore-existing-empty-schemas.list')))!==listHash))throw Error('Reviewed restore manifest required');
if(!resume&&(names(['ps','-a','--format','{{.Names}}']).includes(p.name)||names(['volume','ls','--format','{{.Name}}']).includes(p.volume)||existsSync(resolve(backup,'.env.restore-password'))))throw Error('Recovery resources already exist; preserve and review');
// The private archive is owned by the backup helper's root UID. Read the
// readonly mount as root; database sessions still use only local postgres.
const exec=(args,input)=>docker(['exec','-i','-e','PGUSER=postgres','-e','PGOPTIONS=-c wms.restore_target='+p.name,p.name,...args],input);
let id,stage='create_offline_target';
const inspect=()=>JSON.parse(docker(['inspect',p.name]))[0];
const verify=()=>assertRestore04Container(inspect(),id,backup);
try{
  if(resume){
    const identity=JSON.parse(readFileSync(resolve(backup,'.env.restore04-identity.json')));
    if(resume!==identity.containerId||identity.archiveHash!==p.archiveHash)throw Error('Recovery provenance mismatch');
    assertRestore04Container(inspect(),resume,backup);id=resume;docker(['start',id]);
  }else{
    // Parent directory already has a private Windows ACL from backup creation.
    writeFileSync(resolve(backup,'.env.restore-password'),randomBytes(32).toString('base64url'),{mode:0o600,flag:'wx'});
    docker(['volume','create','--label','codex.task=final-release-04-restore',p.volume]);
    id=docker(['run','-d','--name',p.name,'--network','none','--label','codex.task=final-release-04-restore',
      '--mount',`type=volume,source=${p.volume},target=/var/lib/postgresql/data`,
      '--mount',`type=bind,source=${backup},target=/review,readonly`,
      '-e','POSTGRES_DB='+p.database,'-e','POSTGRES_PASSWORD_FILE=/review/.env.restore-password',p.image]).trim();
    writeFileSync(resolve(backup,'.env.restore04-identity.json'),JSON.stringify({containerId:id,archiveHash:p.archiveHash}),{flag:'wx'});
  }
  verify();
  let ready=false;
  for(let n=0;n<40;n++){try{exec(['pg_isready','-q','-d',p.database]);ready=true;break;}catch{await new Promise(r=>setTimeout(r,500));}}
  if(!ready)throw Error('Recovery PostgreSQL unavailable');
  stage='mounted_archive_checksum';
  if(exec(['sha256sum','/review/public-auth.dump']).trim().split(/\s/)[0]!==p.archiveHash)throw Error('Mounted archive mismatch');
  stage='prerequisites';verify();
  if(continueArchive){
    const toc=exec(['pg_restore','--list','/review/public-auth.dump']).split('\n');
    const selected=toc.filter(line=>!/^\d+; \d+ \d+ SCHEMA - (auth|public) /.test(line));
    if(toc.length-selected.length!==2||selected.join('\n')!==readFileSync(resolve(backup,'restore-existing-empty-schemas.list'),'utf8'))throw Error('Manifest scope mismatch');
    if(exec(['sha256sum','/review/restore-existing-empty-schemas.list']).trim().split(/\s/)[0]!==listHash)throw Error('Mounted manifest mismatch');
    const fresh=exec(['psql','-d',p.database,'-At','-c',"SELECT (SELECT count(*) FROM pg_namespace WHERE nspname IN ('auth','public'))=2 AND (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('auth','public'))=0 AND (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('auth','public'))=0 AND (SELECT count(*) FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE n.nspname IN ('auth','public'))=0 AND (SELECT count(*) FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role') AND NOT rolcanlogin)=3"]);
    if(fresh.trim()!=='t')throw Error('Only the proven empty approved sandbox may continue');
  }else exec(['psql','-d',p.database,'--set','ON_ERROR_STOP=1'],sql);
  stage='archive_restore';
  verify();exec(['pg_restore','--exit-on-error','--no-owner','--no-privileges',...(continueArchive?['--use-list=/review/restore-existing-empty-schemas.list']:[]),'--dbname='+p.database,'/review/public-auth.dump']);
  exec(['pg_restore','--data-only','--no-owner','--no-privileges','--file=/tmp/expected-data.sql','/review/public-auth.dump']);
  stage='row_integrity';const expected=exec(['cat','/tmp/expected-data.sql']);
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
  stage='catalog_integrity';const counts=JSON.parse(exec(['psql','-d',p.database,'-At','-c',`SELECT json_build_object('businessTables',(SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),'triggers',(SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('public','auth') AND NOT t.tgisinternal),'unvalidatedConstraints',(SELECT count(*) FROM pg_constraint c JOIN pg_namespace n ON n.oid=c.connamespace WHERE n.nspname IN ('public','auth') AND NOT c.convalidated))`]));
  const result={observedAt:new Date().toISOString(),target:p.name,network:'none',publishedPorts:0,archiveSha256:p.archiveHash,
    sqlSha256:p.sqlHash,...(continueArchive?{restoreManifestSha256:listHash}:{}),tablesRoundTripped:before.size,rowMultisetsMatch:true,...counts,ownerAclRestored:false,productionModified:false};
  writeFileSync('.env.restore04-result.json',JSON.stringify(result,null,2));console.log(JSON.stringify(result));
}catch(error){
  // Even private diagnostic logs must never retain COPY rows or provider stderr.
  const category=[['duplicate_schema',/schema .+ already exists/],['missing_role',/role .+ does not exist/],['missing_extension',/extension|type .+ does not exist/],['permission',/Permission denied|permission denied/]].find(([,pattern])=>pattern.test(String(error.stderr??'')))?.[0]??'unclassified';
  const failure={restore:'FAILED',stage,category,exitCode:Number.isInteger(error.status)?error.status:null,privateArtifactsRetained:true};
  writeFileSync(resolve(backup,'.env.restore-error.log'),JSON.stringify(failure));
  console.log(JSON.stringify(failure));process.exitCode=1;
}finally{
  // id comes only from this invocation's docker run or verified private provenance.
  if(id)docker(['stop',id]);
}
