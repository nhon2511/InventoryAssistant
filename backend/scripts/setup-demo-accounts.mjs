// Explicitly limited to Owner-authorized demo identities. No credentials in output.
import { loadEnvFile } from 'node:process';
import { parseEnv } from 'node:util';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { PrismaClient } from '@prisma/client';

const backend = resolve(dirname(fileURLToPath(import.meta.url)), '..');
loadEnvFile(resolve(backend, '.env'));
const frontend = parseEnv(readFileSync(resolve(backend, '../.env'), 'utf8'));
const url = process.env.SUPABASE_URL;
if (!url || url !== frontend.SUPABASE_URL) throw Error('Project configuration mismatch');
const key = process.env.SUPABASE_ANON_KEY || frontend.SUPABASE_ANON_KEY;
if (!key) throw Error('Public Auth configuration missing');
const credentialPath = resolve(backend, '.env.demo.json');
execFileSync('git', ['check-ignore', '--quiet', credentialPath], { cwd: backend, stdio: 'ignore' });
const saved = existsSync(credentialPath) ? JSON.parse(readFileSync(credentialPath, 'utf8')) : {};
const db = new PrismaClient({ log: [] });
try {
  for (const role of ['ADMIN', 'MANAGER', 'STAFF']) {
    const email = `${role.toLowerCase()}@smartwms.example.com`;
    const existing = await db.$queryRaw`SELECT id FROM auth.users WHERE email=${email}`;
    if (existing.length && !saved[email]) {
      console.log(JSON.stringify({ email, status: 'EXISTS_NO_LOCAL_CREDENTIALS; unchanged' }));
      continue;
    }
    if (!saved[email]) saved[email] = { password: randomBytes(32).toString('base64url'), role };
    writeFileSync(credentialPath, JSON.stringify(saved, null, 2), { mode: 0o600 });
    if (process.platform === 'win32') {
      const account = `${process.env.USERDOMAIN}\\${process.env.USERNAME}`;
      execFileSync('icacls', [credentialPath, '/inheritance:r', '/grant:r', `${account}:F`], { stdio: 'ignore' });
    }
    if (existing.length) {
      console.log(JSON.stringify({ email, status: 'EXISTS_LOCAL_CREDENTIALS; password unchanged' }));
      continue;
    }
    const response = await fetch(`${url}/auth/v1/signup`, {
      method: 'POST', headers: { apikey: key, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password: saved[email].password,
        data: { full_name: `Smart WMS Demo ${role}` } }), signal: AbortSignal.timeout(15000),
    });
    const body = await response.json();
    console.log(JSON.stringify({ email, http: response.status,
      status: response.ok ? (body.access_token ? 'CREATED_SESSION_AVAILABLE' : 'CREATED_CONFIRMATION_REQUIRED') : 'SIGNUP_REJECTED',
      errorCode: typeof body.error_code === 'string' ? body.error_code : undefined }));
    if (!response.ok) break;
  }
} catch {
  console.log('DEMO_SETUP_FAILED; details suppressed');
  process.exitCode = 1;
} finally { await db.$disconnect(); }
