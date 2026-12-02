import {spawnSync,execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {parseEnv} from 'node:util';
import {createHash} from 'node:crypto';
import {root,runtime,config,assertStack,save} from './environment.mjs';
const c=config();assertStack();
const mobile=resolve(root,'../InventoryAssistant-final-release-04-mobile');
for(const path of ['lib','android','pubspec.yaml','pubspec.lock']){
 const tree=cwd=>execFileSync('git',['rev-parse','HEAD:'+path],{cwd,encoding:'utf8'}).trim();
 if(tree(mobile)!==tree(root))throw Error('Native application source differs from validation source');
}
try{execFileSync('git',['diff','--quiet','HEAD','--','lib','android','pubspec.yaml','pubspec.lock'],{cwd:mobile,stdio:'pipe'});}catch{throw Error('Native application source has uncommitted changes');}
const env=parseEnv(readFileSync(resolve(mobile,'.env'),'utf8'));
if(env.SUPABASE_URL!==c.SUPABASE_URL||env.SUPABASE_ANON_KEY!==c.SUPABASE_ANON_KEY||
 Object.keys(env).some(k=>!['SUPABASE_URL','SUPABASE_ANON_KEY'].includes(k)))throw Error('Only verified Local public client settings may be bundled');
const childEnv={...process.env};delete childEnv.DART_DEFINES;delete childEnv.FLUTTER_TARGET;
const built=spawnSync('cmd.exe',['/d','/c',process.env.FLUTTER_BIN||'flutter','build','apk','--debug','--target=lib/main.dart','--dart-define=NEST_API_BASE_URL=http://127.0.0.1:3301'],{cwd:mobile,env:childEnv,encoding:'utf8',windowsHide:true,maxBuffer:10*1024*1024});
writeFileSync(resolve(runtime,'.env.qa05-normal-build.log'),String(built.stdout??'')+String(built.stderr??''));
if(built.status!==0)throw Error('Normal Local APK build failed; private build log retained');
const apk=resolve(mobile,'build/app/outputs/flutter-apk/app-debug.apk');
const sha256=createHash('sha256').update(readFileSync(apk)).digest('hex');
save('.env.qa05-normal-build.json',{observedAt:new Date().toISOString(),sourceSha:execFileSync('git',['rev-parse','HEAD'],{cwd:mobile,encoding:'utf8'}).trim(),sha256,entryPoint:'lib/main.dart',noTestDefines:true,api:'http://127.0.0.1:3301',auth:c.SUPABASE_URL});
console.log(JSON.stringify({status:'PASS',entryPoint:'lib/main.dart',noTestDefines:true,sha256}));
