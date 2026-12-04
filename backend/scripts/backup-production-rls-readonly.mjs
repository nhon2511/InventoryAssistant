// Scoped production backup, never restore or mutate a database.
import { existsSync,mkdirSync,readFileSync,writeFileSync,statSync,chmodSync } from 'node:fs';
import { resolve,relative } from 'node:path';
import { execFileSync } from 'node:child_process';
import { parseEnv } from 'node:util';
import { createHash } from 'node:crypto';
const configRoot=process.env.RELEASE_CONFIG_ROOT, requested=process.env.RELEASE_BACKUP_DIRECTORY;
if(!configRoot||!requested)throw Error('Explicit config and private backup directory required');
const target=resolve(requested),repo=resolve('..');
if(!relative(repo,target).startsWith('..')||target.includes(',')||existsSync(target))throw Error('Use a new private backup directory outside the repository');
mkdirSync(target,{recursive:true,mode:0o700});
if(process.platform==='win32'){
  const sid=execFileSync('whoami',['/user','/fo','csv','/nh'],{encoding:'utf8'}).match(/S-1-[0-9-]+/)?.[0];
  if(!sid)throw Error('Cannot protect backup directory');
  execFileSync('icacls',[target,'/inheritance:r','/grant:r',`*${sid}:(OI)(CI)F`,'*S-1-5-18:(OI)(CI)F'],{stdio:'pipe'});
}else chmodSync(target,0o700);
const back=parseEnv(readFileSync(`${configRoot}/backend/.env`,'utf8'));
const url=new URL(back.DATABASE_URL);
for(const name of [...url.searchParams.keys()])if(!['sslmode','connect_timeout','application_name'].includes(name))url.searchParams.delete(name);
if(!url.hostname.endsWith('.supabase.com')&&!url.hostname.endsWith('.supabase.co'))throw Error('Unexpected configured backup host');
if(['disable','allow','prefer'].includes(url.searchParams.get('sslmode')))throw Error('Production backup requires TLS');
if(!url.searchParams.has('sslmode'))url.searchParams.set('sslmode','require');
url.searchParams.set('connect_timeout','10');
const values={host:url.hostname,port:url.port||'5432',user:decodeURIComponent(url.username),
  password:decodeURIComponent(url.password),dbname:decodeURIComponent(url.pathname.slice(1)),
  sslmode:url.searchParams.get('sslmode'),connect_timeout:'10'};
if(Object.values(values).some(v=>/[\r\n]/.test(v)))throw Error('Invalid backup service configuration');
const service='[production_readonly]\n'+Object.entries(values).map(([k,v])=>`${k}=${v}`).join('\n')+'\n';
const name=`wms-release-ro-backup-${Date.now()}`;
const script=`set -eu
umask 077
trap 'rm -f /tmp/connection' EXIT
cat > /tmp/connection
export PGSERVICEFILE=/tmp/connection
pg_dump --dbname=service=production_readonly --schema=public --schema=auth --no-owner --lock-wait-timeout=5s -Fc -f /backup/public-auth.dump
unset PGSERVICEFILE
pg_restore --list /backup/public-auth.dump > /backup/archive-list.txt
pg_restore --schema-only --file=/backup/schema-verification.sql /backup/public-auth.dump
`;
try{
  execFileSync('docker',['run','--rm','-i','--name',name,'--label','codex.task=release-hardening-03-backup',
    '--read-only','--tmpfs','/tmp:rw,nosuid,size=32m','--cap-drop','ALL',
    '--mount',`type=bind,source=${target},target=/backup`,
    '-e','PGOPTIONS=-c default_transaction_read_only=on','postgres:17.12','sh','-c',script],
    {input:service,stdio:['pipe','pipe','pipe'],timeout:120000});
  const archive=resolve(target,'public-auth.dump');
  const summary={observedAt:new Date().toISOString(),scope:['public','auth'],readOnly:true,
    archiveBytes:statSync(archive).size,archiveSha256:createHash('sha256').update(readFileSync(archive)).digest('hex'),
    archiveListed:true,schemaExtracted:statSync(resolve(target,'schema-verification.sql')).size>0,
    restoredIntoDatabase:false,privateDirectory:target};
  writeFileSync('.env.production-backup-summary.json',JSON.stringify(summary,null,2));
  console.log(JSON.stringify(summary));
}catch(error){
  const detail=String(error.stderr??error.message);
  writeFileSync(resolve(target,'.env.backup-error.log'),detail);
  const categories=[['startup_parameter',/startup parameter|default_transaction_read_only/],['local_permission',/Permission denied|permission denied/],
    ['authentication',/password authentication failed/],['connection',/connection to server|could not translate host|timeout/],
    ['version',/server version|aborting because of server version mismatch/],['docker_mount',/mount|Mount|sharing/]];
  console.log(JSON.stringify({backup:'FAILED',category:categories.find(([,pattern])=>pattern.test(detail))?.[0]??'UNCLASSIFIED',privateArtifactsRetained:true}));process.exitCode=1;
}
