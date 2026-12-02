import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {config,assertStack} from './environment.mjs';
config();assertStack();
const fixture=new URL('./mock-gemini.mjs',import.meta.url).href;
const source=`import assert from 'node:assert/strict';import{GoogleGenAI}from'@google/genai';
 const sdk=new GoogleGenAI();const request={contents:[{parts:[{text:'Tạo phiếu nhập 2 QA05-DESKTOP-123'}]}],config:{systemInstruction:'parse'}};
 const parsed=JSON.parse((await sdk.models.generateContent(request)).text);
 assert.equal(parsed.intent,'create_order');assert.equal(parsed.entities.sku,'QA05-DESKTOP-123');assert.equal(parsed.entities.location,'QA05-DESKTOP-123-A-R-B');
 assert.match((await sdk.models.generateContent({contents:[]})).text,/^MOCK Gemini:/);
 await assert.rejects(sdk.models.generateContent({contents:[{parts:[{text:'MOCK_RATE_LIMIT'}]}]}),error=>error.status===429);`;
for(const enabled of [false,true]){
 const env={...process.env,WMS_DEMO_GEMINI_MOCK:enabled?'smartwms-business-e2e-01':''};
 const result=spawnSync(process.execPath,['--import',fixture,'--input-type=module','--eval',source],{env,encoding:'utf8',windowsHide:true});
 assert.equal(enabled?result.status===0:result.status!==0,true,'Isolated mock contract');
 console.log(JSON.stringify({label:enabled?'deterministic Vietnamese draft/query/error fixture':'reject missing explicit mock target',status:'PASS'}));
}
