import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';
import { parseEnv } from 'node:util';
import { assertIsolatedTestTarget, TEST_PROJECT_ID } from './target-guard.mjs';

export const root = resolve(fileURLToPath(new URL('../../', import.meta.url)));
export const runtime = resolve(root, 'test-environment/runtime');
export const dbName = `supabase_db_${TEST_PROJECT_ID}`;
export function docker(args, input) {
  try { return execFileSync('docker', args, { input, encoding: 'utf8', stdio: ['pipe','pipe','pipe'], maxBuffer: 20 * 1024 * 1024 }); }
  catch { throw Error('Isolated Docker operation failed; inspect private local logs'); }
}
export function config() {
  const values = parseEnv(readFileSync(resolve(runtime, '.env.test'), 'utf8'));
  assertIsolatedTestTarget({ ...process.env, ...values });
  return values;
}
export function assertStack() {
  const c = JSON.parse(docker(['inspect', dbName]))[0];
  const identity = JSON.parse(readFileSync(resolve(runtime, '.env.identity.json'), 'utf8'));
  if (c.Id !== identity.containerId || c.Config.Labels['com.supabase.cli.project'] !== TEST_PROJECT_ID ||
      resolve(c.Config.Labels['com.supabase.cli.workdir']) !== runtime ||
      c.Config.Image !== 'public.ecr.aws/supabase/postgres:17.12.0.002' ||
      !c.HostConfig.PortBindings['5432/tcp'].some(p => p.HostPort === '55422') ||
      !c.Mounts.some(m => m.Name === identity.volumeName) || !c.State.Running)
    throw Error('Isolated Docker identity mismatch');
  const services=JSON.parse(docker(['inspect',`supabase_kong_${TEST_PROJECT_ID}`,`supabase_auth_${TEST_PROJECT_ID}`]));
  if(services.some(s=>s.Config.Labels['com.supabase.cli.project']!==TEST_PROJECT_ID ||
      !s.NetworkSettings.Networks[`supabase_network_${TEST_PROJECT_ID}`] || !s.State.Running) ||
      !services[0].HostConfig.PortBindings['8000/tcp']?.some(p=>p.HostPort==='55421'))
    throw Error('Isolated Auth/API identity mismatch');
  return c;
}
export function sql(text) {
  config(); assertStack();
  return docker(['exec','-i',dbName,'psql','-X','-q','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1','-At'], text).trim();
}
export function literal(value) { return "'" + String(value).replaceAll("'", "''") + "'"; }
export function save(name, value) { writeFileSync(resolve(runtime, name), JSON.stringify(value, null, 2)); }
export async function auth(path, body, token, method = 'POST') {
  const c = config(); assertStack();
  const r = await fetch(`${c.SUPABASE_URL}/auth/v1/${path}`, { method,
    headers: { apikey: c.SUPABASE_ANON_KEY, 'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(15000) });
  const data = r.status === 204 ? {} : await r.json();
  if (!r.ok) throw Error(`Local Auth HTTP ${r.status}`);
  return data;
}
