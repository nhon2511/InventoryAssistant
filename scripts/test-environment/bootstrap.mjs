import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { resolve } from 'node:path';
import { root, runtime, config, assertStack, sql, docker, dbName, save } from './environment.mjs';

const files = [
  ['supabase/migrations/20261128100000_baseline_public_app.sql','478276f3c5bff94320b2130dffe3a1c0dc589bfc079b0b7d9e77e416c6fb62ef'],
  ['backend/sql/delivery/001_complete_backend_schema.sql','3fece3e0535563a5ffcb6f05f730ef43a4c63606836d205dbbba1015129a1a4c'],
  ['backend/sql/delivery/002_order_override_audit_review.sql','6e92dd3769aa126154e3784b563b1e4a8132b41ce1dbA9f516d12130d915e447'.toLowerCase()],
  ['backend/sql/delivery/003_signup_profile_review.sql','8ba0892ac7ddb94a1178ff4e2a970b565d176b0c15f15ad27af74017d190d631'],
];
config(); assertStack();
if (sql("SELECT count(*) FROM pg_tables WHERE schemaname='public'") !== '0') throw Error('Bootstrap requires empty application schema; reset is never implicit');
const sources = files.map(([file, hash]) => {
  const source = readFileSync(resolve(root, file));
  // Git checkouts may use CRLF or LF. Validate either known Windows bytes or LF.
  const rawHash = createHash('sha256').update(source).digest('hex');
  const lfHash = createHash('sha256').update(source.toString().replace(/\r\n/g, '\n')).digest('hex');
  const approvedLfHash = file.includes('baseline_public_app')
    ? '792152e23d5190708c504d51c508cfb4c25ca07465988b069c61eb9e68dd9d5e' : hash;
  if (rawHash !== hash && lfHash !== approvedLfHash) throw Error(`SQL checksum mismatch: ${file}`);
  return { file, hash, source };
});
mkdirSync(resolve(runtime, 'backups'), { recursive: true });
docker(['exec',dbName,'pg_dump','-U','postgres','-d','postgres','-Fc','-f','/tmp/wms-before-app.dump']);
docker(['cp',`${dbName}:/tmp/wms-before-app.dump`,resolve(runtime,'backups/before-app.dump')]);
docker(['exec',dbName,'pg_restore','--list','/tmp/wms-before-app.dump']);
save('.env.bootstrap-before.json', { identity: assertStack().Id, backupSha256:
  createHash('sha256').update(readFileSync(resolve(runtime,'backups/before-app.dump'))).digest('hex'),
  sql: sources.map(({file,hash}) => ({file,hash})) });
for (const { file, source } of sources) { sql(source.toString()); console.log(JSON.stringify({ applied: file })); }
const tableCount = Number(sql("SELECT count(*) FROM pg_tables WHERE schemaname='public'"));
if (tableCount !== 12) throw Error('Application schema table count differs');
save('.env.bootstrap-result.json', { tableCount, schemaAppliedAt: new Date().toISOString() });
console.log(JSON.stringify({ bootstrap: 'PASS', tableCount, backupVerified: true }));
