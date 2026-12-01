import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { root,runtime } from './environment.mjs';
const destination=resolve(root,'test-environment/evidence');mkdirSync(destination,{recursive:true});
for(const [source,target] of [['.env.business-results.json','business.json'],['.env.rls-results.json','rls.json'],['.env.web-business-results.json','web.json']]) {
  if(!existsSync(resolve(runtime,source)))continue;
  const input=JSON.parse(readFileSync(resolve(runtime,source)));
  const output={observedAt:input.observedAt,results:input.results.map(({label,pass,status,statuses,blocked,reason})=>({label,pass,status,statuses,blocked,reason}))};
  const text=JSON.stringify(output,null,2);
  if(/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/.test(text)||/postgres(?:ql)?:\/\//.test(text))throw Error('Evidence contains prohibited credential-shaped content');
  writeFileSync(resolve(destination,target),text+'\n');
}
console.log('Exported only allowlisted test results; private runtime files excluded');
