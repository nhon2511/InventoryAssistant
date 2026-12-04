import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {resolve} from 'node:path';
import {createHash} from 'node:crypto';
import {config,assertStack,root,runtime,sql,save} from './environment.mjs';

let stage='target guard';
async function main(){
 const c=config();assertStack();
 const mobile=resolve(root,'../InventoryAssistant-final-release-04-mobile');
 const proof=JSON.parse(readFileSync(resolve(runtime,'.env.qa05-normal-build.json')));
 const apk=resolve(mobile,'build/app/outputs/flutter-apk/app-debug.apk');
 assert.equal(proof.entryPoint,'lib/main.dart');assert.equal(proof.noTestDefines,true);
 assert.equal(proof.api,'http://127.0.0.1:3301');assert.equal(proof.auth,c.SUPABASE_URL);
 assert.equal(createHash('sha256').update(readFileSync(apk)).digest('hex'),proof.sha256);
 const adb=resolve(process.env.ANDROID_HOME,'platform-tools/adb.exe');
 function command(args,binary=false){try{return execFileSync(adb,['-s','emulator-5554',...args],{encoding:binary?undefined:'utf8',stdio:['ignore','pipe','pipe'],timeout:15000,maxBuffer:10*1024*1024});}catch{throw Error('Owned emulator operation failed; private arguments suppressed');}}
 const installed=command(['shell','pm','path','com.smartwms.smart_wms']).trim().split('\n').find(x=>x.startsWith('package:'))?.slice(8).trim();
 assert.match(installed??'',/^\/data\/app\/.*\/base\.apk$/);
 assert.equal(command(['shell','sha256sum',installed]).trim().split(/\s+/)[0],proof.sha256);
 command(['shell','am','force-stop','com.smartwms.smart_wms']);
 command(['shell','am','start','-n','com.smartwms.smart_wms/.MainActivity']);
 const pause=ms=>new Promise(r=>setTimeout(r,ms));
 function tree(){command(['shell','uiautomator','dump','/sdcard/qa05-ui.xml']);return [...command(['exec-out','cat','/sdcard/qa05-ui.xml']).matchAll(/<node[^>]+>/g)].map(m=>m[0]);}
 const matches=(n,label)=>[...n.matchAll(/(?:text|content-desc|hint)="([^"]*)"/g)].some(m=>m[1]===label||m[1].startsWith(label+'&#10;'));
 async function wait(label){for(let n=0;n<20;n++){const nodes=tree(),node=nodes.find(x=>matches(x,label));if(node)return node;await pause(300);}throw Error('Expected native UI label unavailable');}
 function tapNode(node){const b=node.match(/bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]/)?.slice(1).map(Number);assert.equal(b?.length,4);command(['shell','input','tap',String(Math.round((b[0]+b[2])/2)),String(Math.round((b[1]+b[3])/2))]);}
 async function tap(label){tapNode(await wait(label));await pause(300);}
 await pause(2500);
 let initial=tree();for(let n=0;n<20&&!initial.some(x=>matches(x,'Menu tài khoản')||matches(x,'Đăng nhập'));n++){await pause(300);initial=tree();}
 if(!initial.some(n=>matches(n,'Menu tài khoản'))){
   stage='private Local login';
   await wait('Đăng nhập');const user=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json'))).ADMIN;
   assert.match(user.email,/^[a-zA-Z0-9@._-]+$/);assert.match(user.password,/^[a-zA-Z0-9_-]+$/);
   const inputs=tree().filter(n=>n.includes('class="android.widget.EditText"'));assert.equal(inputs.length,2);
   tapNode(inputs[0]);await pause(500);command(['shell','input','keyevent',...Array(100).fill('67')]);command(['shell','input','text',user.email]);
   const password=tree().filter(n=>n.includes('class="android.widget.EditText"'))[1];tapNode(password);await pause(500);
   command(['shell','input','keyevent',...Array(100).fill('67')]);command(['shell','input','text',user.password]);await pause(300);command(['shell','input','keyevent','66']);await tap('Đăng nhập');
 }
 stage='catalog navigation';
 await wait('Menu tài khoản');await tap('Hàng hóa');await tap('Thêm');await wait('Tên sản phẩm');
 stage='normal OS Back';
 const count=sql('SELECT count(*) FROM public.products');
 const evidence=resolve(runtime,'.env.qa05-android-back');mkdirSync(evidence,{recursive:true});
 writeFileSync(resolve(evidence,'before.png'),command(['exec-out','screencap','-p'],true));
 command(['shell','input','keyevent','4']);await pause(800);
 const after=tree(),activity=command(['shell','dumpsys','activity','activities']);
 const pid=command(['shell','pidof','com.smartwms.smart_wms']).trim();assert.match(pid,/^\d+$/);
 const logcat=command(['logcat','-d','--pid='+pid,'-v','brief']);
 const diagnostic={fatal:(logcat.match(/FATAL EXCEPTION/g)??[]).length,overflow:(logcat.match(/RenderFlex overflowed/g)??[]).length,unhandled:(logcat.match(/Unhandled Exception/g)??[]).length};
 const results=[{label:'OS KEYCODE_BACK dismisses normal APK dialog',status:!after.some(n=>matches(n,'Tên sản phẩm'))?'PASS':'FAIL'},
  {label:'normal APK remains foreground',status:/topResumedActivity.*com\.smartwms\.smart_wms/.test(activity)?'PASS':'FAIL'},
  {label:'Back creates no product',status:sql('SELECT count(*) FROM public.products')===count?'PASS':'FAIL'},
  {label:'app PID logcat diagnostics',status:Object.values(diagnostic).every(n=>n===0)?'PASS':'FAIL',actual:diagnostic}];
 writeFileSync(resolve(evidence,'after.png'),command(['exec-out','screencap','-p'],true));
 save('.env.qa05-android-back.json',{observedAt:new Date().toISOString(),sourceSha:proof.sourceSha,apkSha256:proof.sha256,normalEntryPoint:true,results,evidenceDirectory:evidence});
 console.log(JSON.stringify({results}));if(results.some(r=>r.status==='FAIL'))process.exitCode=1;
}
main().catch(()=>{console.error('Normal APK Back QA failed at '+stage+'; no private UI tree or command arguments emitted');process.exitCode=1;});
