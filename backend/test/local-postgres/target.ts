import { PrismaClient } from '@prisma/client';

function localUrl(
  value: string | undefined,
  username: string,
  database: string,
  port: string,
): string {
  if (!value) throw new Error('Local PostgreSQL rehearsal target is not configured');
  let parsed: URL;
  try {
    parsed = new URL(value);
  } catch {
    throw new Error('Local PostgreSQL rehearsal URL is invalid');
  }
  if (
    !['postgres:', 'postgresql:'].includes(parsed.protocol) ||
    !['127.0.0.1', 'localhost'].includes(parsed.hostname) ||
    parsed.port !== port || parsed.pathname !== `/${database}` ||
    decodeURIComponent(parsed.username) !== username || parsed.hash
  ) {
    throw new Error('Local PostgreSQL rehearsal target failed loopback guard');
  }
  return value;
}

if (process.env.PHASE33_LOCAL_PG_APPROVED !== 'YES') {
  throw new Error('Explicit local PostgreSQL rehearsal flag is required');
}
const localClientUser = process.env.PHASE33_LOCAL_CLIENT_USER ?? 'authenticated';

export const admin = new PrismaClient({
  datasources: { db: { url: localUrl(
    process.env.PHASE33_LOCAL_ADMIN_URL,
    process.env.PHASE33_LOCAL_ADMIN_USER ?? 'postgres',
    process.env.PHASE33_LOCAL_PG_DATABASE ?? 'postgres',
    process.env.PHASE33_LOCAL_PG_PORT ?? '55432',
  ) } },
  log: [],
});
export const backend = new PrismaClient({
  datasources: { db: { url: localUrl(
    process.env.PHASE33_LOCAL_BACKEND_URL,
    'wms_backend',
    process.env.PHASE33_LOCAL_PG_DATABASE ?? 'postgres',
    process.env.PHASE33_LOCAL_PG_PORT ?? '55432',
  ) } },
  log: [],
});
export const client = new PrismaClient({
  datasources: { db: { url: localUrl(
    process.env.PHASE33_LOCAL_CLIENT_URL,
    localClientUser,
    process.env.PHASE33_LOCAL_PG_DATABASE ?? 'postgres',
    process.env.PHASE33_LOCAL_PG_PORT ?? '55432',
  ) } },
  log: [],
});

export async function assertLocalPg17(): Promise<void> {
  const rows = await admin.$queryRaw<Array<{ role_name: string; version_num: string }>>`
    SELECT current_user AS role_name, current_setting('server_version_num') AS version_num
  `;
  if (
    rows[0]?.role_name !== (process.env.PHASE33_LOCAL_ADMIN_USER ?? 'postgres') ||
    Math.floor(Number(rows[0]?.version_num) / 10000) !== 17
  ) {
    throw new Error('Isolated PostgreSQL 17 preflight failed');
  }
  const role = await backend.$queryRaw<Array<{ role_name: string }>>`
    SELECT current_user AS role_name
  `;
  if (role[0]?.role_name !== 'wms_backend') {
    throw new Error('Isolated restricted backend role preflight failed');
  }
  const clientRole = await client.$queryRaw<Array<{ role_name: string }>>`
    SELECT current_user AS role_name
  `;
  if (clientRole[0]?.role_name !== localClientUser) {
    throw new Error('Isolated client role preflight failed');
  }
}
