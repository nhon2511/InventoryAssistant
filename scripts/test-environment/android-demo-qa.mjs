import {spawn,execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync,mkdirSync,appendFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {parseEnv} from 'node:util';
import {config,assertStack,runtime,root,sql,literal,save} from './environment.mjs';
const c=config();assertStack();
const mobile=resolve(root,'../InventoryAssistant-final-release-04-mobile');
const adb=resolve(process.env.ANDROID_HOME,'platform-tools/adb.exe');
const defines=resolve(runtime,'.env.native-defines.json');
const d=JSON.parse(readFileSync(defines));
const mobileEnv=parseEnv(readFileSync(resolve(mobile,'.env'),'utf8'));
if(d.WMS_NATIVE_TEST_TARGET!=='smartwms-business-e2e-01'||d.NEST_API_BASE_URL!=='http://127.0.0.1:3301'||
 mobileEnv.SUPABASE_URL!==c.SUPABASE_URL||mobileEnv.SUPABASE_ANON_KEY!==c.SUPABASE_ANON_KEY)throw Error('Native Local target mismatch');
const evidence=resolve(runtime,'.env.qa05-android');mkdirSync(evidence,{recursive:true});
const log=resolve(runtime,'.env.qa05-android.log');writeFileSync(log,'');
const secrets=Object.entries(d).filter(([k])=>/PASSWORD|EMAIL/.test(k)).map(([,v])=>v);
function redacted(line){for(const s of secrets)line=line.replaceAll(s,'[REDACTED]');return line.replace(/eyJ[\w-]+\.[\w-]+\.[\w-]+/g,'[REDACTED_JWT]');}
const results=[];let captured=0;
const child=spawn('cmd.exe',['/d','/c','D:\\flutter\\bin\\flutter.bat','test','integration_test/local_business_demo_test.dart','-d','emulator-5554','--dart-define-from-file='+defines],{cwd:mobile,stdio:['ignore','pipe','pipe'],windowsHide:true});
let buffer='';
function consume(chunk){buffer+=chunk.toString();const lines=buffer.split(/[\r\n]+/);buffer=lines.pop();for(let line of lines){line=redacted(line);appendFileSync(log,line+'\n');
 const marker=line.match(/QA05_DB:(QA05-ANDROID-\d+):(\d+):(\d+):(\d+)/);
 if(marker){const [,prefix,hand,reserved,ledger]=marker;
   const actual=JSON.parse(sql(`SELECT json_build_object('hand',coalesce(sum(i.quantity_on_hand),0),'reserved',coalesce(sum(i.quantity_reserved),0),'ledger',(SELECT count(*) FROM public.stock_ledger l JOIN public.products p ON p.id=l.product_id WHERE p.sku=${literal(prefix)})) FROM public.inventory_items i JOIN public.products p ON p.id=i.product_id WHERE p.sku=${literal(prefix)}`));
   results.push({label:'UI/API/PostgreSQL balance',prefix,expected:{hand:+hand,reserved:+reserved,ledger:+ledger},actual,status:actual.hand===+hand&&actual.reserved===+reserved&&actual.ledger===+ledger?'PASS':'FAIL'});
 }
 const shot=line.match(/QA05_CAPTURE:([a-z-]+)/);if(shot){writeFileSync(resolve(evidence,shot[1]+'.png'),execFileSync(adb,['-s','emulator-5554','exec-out','screencap','-p'],{maxBuffer:10*1024*1024}));captured++;}
 if(/QA05_PASS:/.test(line))console.log(line.match(/QA05_PASS:.*/)[0]);
 }}
child.stdout.on('data',consume);child.stderr.on('data',consume);
const code=await new Promise(r=>child.once('exit',r));
const content=readFileSync(log,'utf8');
results.push({label:'native Flutter UI integration',status:code===0&&content.includes('QA05_PASS:native-business-complete')?'PASS':'FAIL',exitCode:code});
results.push({label:'Flutter overflow / runtime diagnostic',status:/RenderFlex overflowed|EXCEPTION CAUGHT BY|FATAL EXCEPTION/.test(content)?'FAIL':'PASS'});
save('.env.qa05-android.json',{observedAt:new Date().toISOString(),aiMode:'MOCK_SDK_NOT_LIVE',captured,results,evidenceDirectory:evidence});
console.log(JSON.stringify({exitCode:code,captured,results}));if(results.some(r=>r.status==='FAIL'))process.exitCode=1;
