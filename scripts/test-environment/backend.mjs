import { spawn } from 'node:child_process';
import { resolve } from 'node:path';
import { root, config, assertStack } from './environment.mjs';
const c = config(); assertStack();
const child = spawn(process.execPath, [resolve(root,'backend/dist/main.js')], {
  cwd: resolve(root,'backend'), env: { ...process.env, ...c, GEMINI_API_KEY: c.GEMINI_API_KEY ?? '' }, stdio: 'inherit' });
for (const signal of ['SIGINT','SIGTERM']) process.on(signal, () => child.kill(signal));
child.on('exit', code => { process.exitCode = code ?? 1; });
