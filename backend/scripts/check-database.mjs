// Read-only connectivity and schema check. Never print connection details/errors.
import { loadEnvFile } from 'node:process';
import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { PrismaClient } from '@prisma/client';

const envFile = fileURLToPath(new URL('../.env', import.meta.url));
if (existsSync(envFile)) loadEnvFile(envFile);
const keys = ['DATABASE_URL', 'DIRECT_URL', 'SUPABASE_URL', 'SUPABASE_ANON_KEY',
  'SUPABASE_SERVICE_ROLE_KEY', 'ROLE_PROVISIONER_ADMIN_IDS'];
console.log(JSON.stringify({ configuration: Object.fromEntries(
  keys.map(key => [key, process.env[key]?.trim() ? 'present' : 'absent']),
) }));
if (!process.env.DATABASE_URL) {
  console.log('DATABASE_CHECK=BLOCKED_MISSING_DATABASE_URL');
  process.exitCode = 1;
} else {
  const prisma = new PrismaClient({ log: [] });
  try {
    const result = await prisma.$transaction(async tx => {
      await tx.$executeRaw`SET TRANSACTION READ ONLY`;
      await tx.$executeRaw`SET LOCAL statement_timeout = '8000ms'`;
      const version = await tx.$queryRaw`SELECT current_setting('server_version') AS version`;
      const columns = await tx.$queryRaw`
        SELECT table_name, column_name FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name IN
        ('profiles','products','locations','inventory_items','warehouse_orders',
         'warehouse_order_items','stock_ledger','idempotency_keys',
         'trusted_user_roles','order_inventory_reservations')
        ORDER BY table_name, ordinal_position`;
      return { version: version[0].version, columns };
    }, { maxWait: 10000, timeout: 20000 });
    console.log(JSON.stringify({ database: 'connected', ...result }));
  } catch (error) {
    const candidateCode = error?.code ?? error?.errorCode;
    const code = typeof candidateCode === 'string' && /^P\d{4}$/.test(candidateCode)
      ? candidateCode : 'UNKNOWN';
    const kind = ['PrismaClientInitializationError', 'PrismaClientKnownRequestError',
      'PrismaClientUnknownRequestError', 'PrismaClientValidationError'].includes(error?.name)
      ? error.name : 'UnknownError';
    console.log(`DATABASE_CHECK=FAILED_CONNECTION_OR_METADATA_ACCESS; code=${code}; kind=${kind}; details suppressed`);
    process.exitCode = 1;
  } finally {
    await prisma.$disconnect();
  }
}
