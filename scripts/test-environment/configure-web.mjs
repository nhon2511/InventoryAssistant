import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { execFileSync } from 'node:child_process';
import { config, assertStack } from './environment.mjs';
const c=config();assertStack();
if(!process.argv[2])throw Error('A separate Flutter worktree path is required');
const target=resolve(process.argv[2]);
if(resolve(execFileSync('git',['rev-parse','--show-toplevel'],{cwd:target,encoding:'utf8'}).trim())!==target)
  throw Error('Flutter target must be a worktree root');
const file=resolve(target,'.env');
const source=`SUPABASE_URL=${c.SUPABASE_URL}\nSUPABASE_ANON_KEY=${c.SUPABASE_ANON_KEY}`;
if(existsSync(file)&&readFileSync(file,'utf8')!==source)throw Error('Existing frontend env preserved; choose a fresh worktree');
writeFileSync(file,source);
console.log('Separate Flutter worktree uses only local public Auth settings');
