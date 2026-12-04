import { readFileSync, mkdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { resolve } from 'node:path';
import { root,runtime,config,assertStack,docker,dbName,sql,save } from './environment.mjs';
export const approvedHash='0f99296bf3a6873a0c62f1a1545bb97510f9324f45c3767bc138901a5d38fba5';
config();const identity=assertStack();
if(process.env.WMS_TEST_RLS_APPROVED!==approvedHash)throw Error('Explicit approved local RLS checksum required');
const source=readFileSync(resolve(root,'backend/sql/test-environment/004_direct_api_hardening.review.sql'),'utf8').replace(/\r\n/g,'\n');
if(createHash('sha256').update(source).digest('hex')!==approvedHash)throw Error('Unapproved local RLS SQL');
if(sql("SELECT to_regprocedure('public.wms_is_inventory_manager()') IS NOT NULL")==='t')throw Error('Local RLS delta already exists; inspect instead of reapplying');
mkdirSync(resolve(runtime,'backups'),{recursive:true});
const backup=resolve(runtime,`backups/before-rls-${Date.now()}.dump`);
docker(['exec',dbName,'pg_dump','-U','postgres','-d','postgres','-Fc','-f','/tmp/wms-before-rls.dump']);
docker(['cp',`${dbName}:/tmp/wms-before-rls.dump`,backup]);
docker(['exec',dbName,'pg_restore','--list','/tmp/wms-before-rls.dump']);
sql(source);
save('.env.rls-applied.json',{sha:approvedHash,containerId:identity.Id,appliedAt:new Date().toISOString(),localOnly:true,
  backupSha256:createHash('sha256').update(readFileSync(backup)).digest('hex')});
console.log('Approved local-only RLS delta applied with verified backup');
