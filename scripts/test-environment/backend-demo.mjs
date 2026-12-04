import {spawn} from 'node:child_process';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {config,assertStack,root} from './environment.mjs';
const c=config();assertStack();
console.log(JSON.stringify({demoAi:'MOCK_SDK',production:false,project:c.WMS_TEST_PROJECT_ID}));
const child=spawn(process.execPath,['--import',pathToFileURL(resolve(root,'scripts/test-environment/mock-gemini.mjs')).href,resolve(root,'backend/dist/main.js')],{
  cwd:resolve(root,'backend'),env:{...process.env,...c,GEMINI_API_KEY:'synthetic-demo-fixture',WMS_DEMO_GEMINI_MOCK:'smartwms-business-e2e-01'},stdio:'inherit'});
process.on('SIGINT',()=>child.kill('SIGINT'));child.on('exit',code=>process.exitCode=code??1);
