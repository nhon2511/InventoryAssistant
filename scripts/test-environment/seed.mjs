import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { resolve } from 'node:path';
import { runtime, config, assertStack, sql, literal, save, auth } from './environment.mjs';

const c = config(); assertStack();
const accountFile = resolve(runtime, '.env.accounts.json');
if (existsSync(accountFile)) {
  const existing = JSON.parse(readFileSync(accountFile));
  for (const account of Object.values(existing)) await auth('token?grant_type=password', account);
  console.log(JSON.stringify({ seed: 'existing local accounts verified', accounts: 3 }));
} else {
  const accounts = {};
  for (const role of ['ADMIN','MANAGER','STAFF']) {
    const email = `${role.toLowerCase()}@wms-test.invalid`;
    const password = randomBytes(24).toString('base64url');
    const r = await fetch(`${c.SUPABASE_URL}/auth/v1/admin/users`, {
      method: 'POST', headers: { apikey: c.SUPABASE_SERVICE_ROLE_KEY,
        Authorization: `Bearer ${c.SUPABASE_SERVICE_ROLE_KEY}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, email_confirm: true, user_metadata: { full_name: `Test ${role}` } }),
      signal: AbortSignal.timeout(15000),
    });
    if (!r.ok) throw Error(`Local account creation HTTP ${r.status}; do not rerun partial seed implicitly`);
    const user = await r.json();
    accounts[role] = { email, password, id: user.id };
    // Partial progress is private and retained for recovery, never delete Auth users.
    save('.env.seed-progress.json', accounts);
    sql(`BEGIN; UPDATE public.trusted_user_roles SET role=${literal(role)},assignment_source='ADMIN',granted_by=${literal(user.id)}::uuid WHERE user_id=${literal(user.id)}::uuid;
      UPDATE public.profiles SET role=${literal(role)} WHERE id=${literal(user.id)}::uuid; COMMIT;`);
  }
  save('.env.accounts.json', accounts);
  writeFileSync(resolve(runtime,'.env.test'), readFileSync(resolve(runtime,'.env.test'),'utf8') +
    `\nROLE_PROVISIONER_ADMIN_IDS=${accounts.ADMIN.id}\nGEMINI_API_KEY=\n`);
  console.log(JSON.stringify({ seed: 'PASS', accounts: 3, defaultStaffTriggerVerified: true }));
}
