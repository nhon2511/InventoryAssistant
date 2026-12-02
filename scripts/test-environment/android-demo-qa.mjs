import {spawn,execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync,mkdirSync,appendFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {parseEnv} from 'node:util';
import {randomBytes} from 'node:crypto';
import {config,assertStack,runtime,root,sql,literal,save} from './environment.mjs';
const c=config();assertStack();
const mobile=resolve(root,'../InventoryAssistant-final-release-04-mobile');
const adb=resolve(process.env.ANDROID_HOME,'platform-tools/adb.exe');
const mode=process.argv[2]??'business';if(!['business','catalog'].includes(mode))throw Error('Known native QA mode required');
const d={...JSON.parse(readFileSync(resolve(runtime,'.env.native-defines.json'))),WMS_NATIVE_CATALOG_ONLY:mode==='catalog',TEST_SIGNUP_EMAIL:`qa05-native-${Date.now()}@wms-test.invalid`,TEST_SIGNUP_PASSWORD:randomBytes(24).toString('base64url')};
const defines=resolve(runtime,`.env.qa05-native-${mode}-defines.json`);writeFileSync(defines,JSON.stringify(d));
const mobileEnv=parseEnv(readFileSync(resolve(mobile,'.env'),'utf8'));
if(d.WMS_NATIVE_TEST_TARGET!=='smartwms-business-e2e-01'||d.NEST_API_BASE_URL!=='http://127.0.0.1:3301'||
 mobileEnv.SUPABASE_URL!==c.SUPABASE_URL||mobileEnv.SUPABASE_ANON_KEY!==c.SUPABASE_ANON_KEY)throw Error('Native Local target mismatch');
const suffix=mode==='catalog'?'-catalog':'';
const evidence=resolve(runtime,'.env.qa05-android'+suffix);mkdirSync(evidence,{recursive:true});
const log=resolve(runtime,'.env.qa05-android'+suffix+'.log');writeFileSync(log,'');
const secrets=Object.entries(d).filter(([k])=>/PASSWORD|EMAIL/.test(k)).map(([,v])=>v);
function redacted(line){for(const s of secrets)line=line.replaceAll(s,'[REDACTED]');return line.replace(/eyJ[\w-]+\.[\w-]+\.[\w-]+/g,'[REDACTED_JWT]');}
const results=[];let captured=0;
const child=spawn('cmd.exe',['/d','/c',process.env.FLUTTER_BIN||'flutter','test','integration_test/local_business_demo_test.dart','-d','emulator-5554','--dart-define-from-file='+defines],{cwd:mobile,stdio:['ignore','pipe','pipe'],windowsHide:true});
const deadline=setTimeout(()=>{results.push({label:'native runner deadline',status:'FAIL'});execFileSync(adb,['-s','emulator-5554','shell','am','force-stop','com.smartwms.smart_wms'],{stdio:'pipe',timeout:10000});},25*60*1000);
let buffer='';
function consume(chunk){buffer+=chunk.toString();const lines=buffer.split(/[\r\n]+/);buffer=lines.pop();for(let line of lines){line=redacted(line);appendFileSync(log,line+'\n');
 const marker=line.match(/QA05_DB:(QA05-ANDROID-\d+):(\d+):(\d+):(\d+)/);
 if(marker){const [,prefix,hand,reserved,ledger]=marker;
   const actual=JSON.parse(sql(`SELECT json_build_object('hand',coalesce(sum(i.quantity_on_hand),0),'reserved',coalesce(sum(i.quantity_reserved),0),'ledger',(SELECT count(*) FROM public.stock_ledger l JOIN public.products p ON p.id=l.product_id WHERE p.sku=${literal(prefix)})) FROM public.inventory_items i JOIN public.products p ON p.id=i.product_id WHERE p.sku=${literal(prefix)}`));
   results.push({label:'UI/API/PostgreSQL balance',prefix,expected:{hand:+hand,reserved:+reserved,ledger:+ledger},actual,status:actual.hand===+hand&&actual.reserved===+reserved&&actual.ledger===+ledger?'PASS':'FAIL'});
 }
 const shot=line.match(/QA05_CAPTURE:([a-z-]+)/);if(shot){writeFileSync(resolve(evidence,shot[1]+'.png'),execFileSync(adb,['-s','emulator-5554','exec-out','screencap','-p'],{maxBuffer:10*1024*1024,timeout:10000}));captured++;}
 const host=line.match(/QA05_HOST:(background|offline|online|back)/);if(host){
   const command=args=>{try{return execFileSync(adb,['-s','emulator-5554',...args],{stdio:'pipe',timeout:10000});}catch{results.push({label:'ADB '+host[1],status:'FAIL'});}};
   if(host[1]==='offline')command(['reverse','--remove','tcp:3301']);
   if(host[1]==='online')command(['reverse','tcp:3301','tcp:3301']);
   if(host[1]==='back')command(['shell','input','keyevent','4']);
   if(host[1]==='background'){command(['shell','input','keyevent','3']);setTimeout(()=>command(['shell','am','start','-n','com.smartwms.smart_wms/.MainActivity']),1200);}
 }
 if(line.includes('QA05_SIGNUP:verify-staff')){const role=sql(`SELECT role FROM public.trusted_user_roles WHERE user_id=(SELECT id FROM auth.users WHERE email=${literal(d.TEST_SIGNUP_EMAIL)})`);results.push({label:'UI native signup trusted role',status:role==='STAFF'?'PASS':'FAIL'});}
 const observed=line.match(/QA05_PASS:(single-user-read-retry|background-resume|network-recovery|logout-cancel-keeps-session|native-signup-validation|product-crud|location-crud)/);if(observed)results.push({label:observed[1],status:'PASS'});
 const catalog=line.match(/QA05_CATALOG:(QA05-ANDROID-\d+)/);if(catalog){const count=sql(`SELECT (SELECT count(*) FROM public.products WHERE sku=${literal(catalog[1])})+(SELECT count(*) FROM public.locations WHERE location_barcode=${literal(catalog[1])})`);results.push({label:'deleted native catalog versus PostgreSQL',status:count==='0'?'PASS':'FAIL'});}
 if(/QA05_PASS:/.test(line))console.log(line.match(/QA05_PASS:.*/)[0]);
 }}
child.stdout.on('data',consume);child.stderr.on('data',consume);
const code=await new Promise(r=>child.once('exit',r));
clearTimeout(deadline);execFileSync(adb,['-s','emulator-5554','reverse','tcp:3301','tcp:3301'],{stdio:'pipe',timeout:10000});
const content=readFileSync(log,'utf8');
results.push({label:'native Flutter UI integration',status:code===0&&content.includes(`QA05_PASS:native-${mode}-complete`)?'PASS':'FAIL',exitCode:code});
results.push({label:'Flutter overflow / runtime diagnostic',status:/RenderFlex overflowed|EXCEPTION CAUGHT BY|FATAL EXCEPTION/.test(content)?'FAIL':'PASS'});
save('.env.qa05-android'+suffix+'.json',{observedAt:new Date().toISOString(),aiMode:'MOCK_SDK_NOT_LIVE',captured,results,evidenceDirectory:evidence});
console.log(JSON.stringify({exitCode:code,captured,results}));if(results.some(r=>r.status==='FAIL'))process.exitCode=1;
