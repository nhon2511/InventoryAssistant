import {readFileSync,writeFileSync,mkdirSync,copyFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {root,runtime,config,assertStack} from './environment.mjs';
const c=config();assertStack();
const destination=resolve(root,'docs/evidence/demo-qa-05');mkdirSync(destination,{recursive:true});
const accounts=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json')));
const privateValues=[...Object.values(accounts).flatMap(a=>[a.email,a.password]),c.DATABASE_URL,c.DIRECT_URL,c.SUPABASE_SERVICE_ROLE_KEY,c.GEMINI_API_KEY].filter(Boolean);
const load=file=>JSON.parse(readFileSync(resolve(runtime,file)));
const clean=input=>({observedAt:input.observedAt,viewport:input.viewport,prefix:input.prefix,aiMode:input.aiMode,
 results:input.results.map(r=>({label:r.label,status:typeof r.status==='string'?r.status:r.pass===true?'PASS':r.pass===false?'FAIL':undefined,
  httpStatus:typeof r.status==='number'?r.status:undefined,actual:r.actual,expected:r.expected}))});
const results={};
for(const viewport of ['desktop','laptop','tablet','mobile']){
 results['web-'+viewport]=clean(load('.env.qa05-web-'+viewport+'.json'));
 results['reconciled-'+viewport]=clean(load('.env.qa05-web-'+viewport+'-reports.json'));
}
for(const[name,file]of Object.entries({android:'.env.qa05-android.json','android-catalog':'.env.qa05-android-catalog.json','android-back':'.env.qa05-android-back.json',business:'.env.business-results.json',rls:'.env.rls-results.json','auth-session':'.env.auth-session-results.json','baseline-web':'.env.web-business-results.json'}))results[name]=clean(load(file));
for(const suite of Object.values(results))if(suite.results.some(r=>r.status==='FAIL'))throw Error('A final evidence suite still fails');
const normal=load('.env.qa05-normal-build.json'),time=load('.env.qa05-android-time.json'),safety=load('.env.qa05-final-safety.json'),scan=load('.env.qa05-apk-secret-scan.json');
const pictures=[
 ['.env.qa05-web/desktop/12-reconciled-dashboard.png','web-desktop-dashboard.png'],
 ['.env.qa05-web/laptop/10-reconciled-report.png','web-laptop-reports.png'],
 ['.env.qa05-web/tablet/13-reconciled-fefo.png','web-tablet-fefo.png'],
 ['.env.qa05-web/mobile/04-stocktake-ledger.png','web-mobile-ledger.png'],
 ['.env.qa05-android/android-stocktake.png','android-ledger.png'],
 ['.env.qa05-android/android-ai-mock.png','android-ai-mock.png'],
 ['.env.qa05-android-back/local-order-time.png','android-local-order-time.png'],
 ['.env.qa05-android-back/before.png','android-back-before.png'],
 ['.env.qa05-android-back/after.png','android-back-after.png'],
];
const images=[];for(const[source,name]of pictures){const bytes=readFileSync(resolve(runtime,source));images.push({file:name,sha256:createHash('sha256').update(bytes).digest('hex')});copyFileSync(resolve(runtime,source),resolve(destination,name));}
const output={exportedAt:new Date().toISOString(),testCodeHead:execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim(),
 provenance:{fullWorkflowAppSource:'6ecb920',localizedReadOnlyViewsAndNormalApkAppSource:normal.sourceSha,ai:'MOCK_SDK_NOT_LIVE',normalApkSha256:normal.sha256,noTestDefines:normal.noTestDefines},
 results,androidTime:time,finalSafety:safety,normalApkCredentialScan:scan,images};
const text=JSON.stringify(output,null,2)+'\n';
if(/eyJ[\w-]+\.[\w-]+\.[\w-]+|postgres(?:ql)?:\/\//.test(text)||privateValues.some(v=>text.includes(v)))throw Error('Prohibited credential content in evidence');
writeFileSync(resolve(destination,'results.json'),text);
console.log(JSON.stringify({suites:Object.keys(results).length,images:images.length,status:'PASS',credentialMatches:0}));
