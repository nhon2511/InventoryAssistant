import test from 'node:test';
import assert from 'node:assert/strict';
import {RESTORE04 as p,assertRestore04Approval,assertRestore04Container} from './restore-target-guard.mjs';
const backup='D:/secure-review/final-release-04-20261202';
const valid=()=>({Id:'new-id',Name:'/'+p.name,Config:{Image:p.image,Labels:{'codex.task':'final-release-04-restore'},Env:['POSTGRES_DB='+p.database,'POSTGRES_PASSWORD_FILE=/review/.env.restore-password']},
  HostConfig:{NetworkMode:'none',PortBindings:{}},NetworkSettings:{Ports:{'5432/tcp':null}},Mounts:[{Type:'volume',Name:p.volume,Destination:'/var/lib/postgresql/data'},{Type:'bind',Source:backup,Destination:'/review',RW:false}]});
test('only exact reviewed SQL/archive/schema approval is accepted',()=>{
  const hashes={sql:p.sqlHash,archive:p.archiveHash,schema:p.schemaHash};assertRestore04Approval(p.sqlHash,hashes);
  for(const flag of [undefined,'yes','production'])assert.throws(()=>assertRestore04Approval(flag,hashes));
  for(const key of ['sql','archive','schema'])assert.throws(()=>assertRestore04Approval(p.sqlHash,{...hashes,[key]:'changed'}));
});
test('new offline identity and readonly backup mount are required',()=>assertRestore04Container(valid(),'new-id',backup));
for(const prefix of ['/run/desktop/mnt/host/d/','/host_mnt/d/'])test('accepts Docker Desktop host mount '+prefix,()=>{
  const c=valid();c.Mounts[1].Source=prefix+'secure-review/final-release-04-20261202';assertRestore04Container(c,'new-id',backup);
});
for(const[reason,change]of[
  ['old container identity',c=>c.Id='old-id'],['old container name',c=>c.Name='/dev-postgres'],
  ['wrong image',c=>c.Config.Image='postgres:latest'],['missing task label',c=>c.Config.Labels={}],
  ['network access',c=>c.HostConfig.NetworkMode='bridge'],['published port',c=>c.HostConfig.PortBindings={'5432/tcp':[{}]}],
  ['runtime published port',c=>c.NetworkSettings.Ports={'5432/tcp':[{}]}],['wrong DB',c=>c.Config.Env=['POSTGRES_DB=postgres']],
  ['password in Docker environment',c=>c.Config.Env.push('POSTGRES_PASSWORD=private')],['old volume',c=>c.Mounts[0].Name='dev-postgres-data'],
  ['writable backup',c=>c.Mounts[1].RW=true],['different backup',c=>c.Mounts[1].Source='D:/other'],['extra mount',c=>c.Mounts.push({})],
])test('rejects '+reason,()=>{const c=valid();change(c);assert.throws(()=>assertRestore04Container(c,'new-id',backup),{message:'Offline recovery target rejected'});});
