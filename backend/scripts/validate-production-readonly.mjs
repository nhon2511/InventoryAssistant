// Production smoke checks: no business writes, credential/body logging or traces.
// Credentials remain in gitignored files; results contain only status/booleans.
import { readFileSync, writeFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import { PrismaClient } from '@prisma/client';

const configRoot = process.env.VALIDATION_CONFIG_ROOT;
if (!configRoot) throw Error('VALIDATION_CONFIG_ROOT is required');
const front = parseEnv(readFileSync(`${configRoot}/.env`, 'utf8'));
const back = parseEnv(readFileSync(`${configRoot}/backend/.env`, 'utf8'));
const credentials = JSON.parse(readFileSync(`${configRoot}/backend/.env.demo.json`, 'utf8'));
const base = 'https://smart-wms-api.onrender.com/api/v1';
const paths = ['/auth/me/role', '/products', '/locations', '/inventory/stock', '/orders',
  '/warehouse/ledger', '/warehouse/reports', '/warehouse/dashboard'];
const results = [];
const record = (label, status, pass, details = {}) => {
  const result = { label, status, pass, ...details };
  results.push(result);
  console.log(JSON.stringify(result));
};
async function api(path, token, body) {
  if (!paths.includes(path) && !['/health/liveness', '/health/readiness', '/health',
    '/ai/parse-intent', '/ai/query-stock'].includes(path)) throw Error('Path not allowed');
  if (body && !['/ai/parse-intent', '/ai/query-stock'].includes(path)) throw Error('Write refused');
  const r = await fetch(base + path, {
    method: body ? 'POST' : 'GET',
    headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(45000),
  });
  return { status: r.status, body: await r.json() };
}
const db = new PrismaClient({ datasources: { db: { url: back.DATABASE_URL } }, log: [] });
try {
  for (const path of ['/health/liveness', '/health/readiness', '/health']) {
    const r = await api(path);
    record(path, r.status, r.status === 200, { database: r.body.data?.database ?? r.body.data?.services?.database });
  }
  for (const path of paths) {
    const r = await api(path);
    record(`missing JWT ${path}`, r.status, r.status === 401);
  }
  for (const token of ['not-a-jwt', 'aaa.bbb.ccc']) {
    const r = await api('/auth/me/role', token);
    record('invalid JWT', r.status, r.status === 401);
  }
  for (const role of ['ADMIN', 'MANAGER', 'STAFF']) {
    const entry = Object.entries(credentials).find(([, v]) => v.role === role);
    if (!entry) { record(`login ${role}`, null, false); continue; }
    const r = await fetch(`${back.SUPABASE_URL || front.SUPABASE_URL}/auth/v1/token?grant_type=password`, {
      method: 'POST', headers: { apikey: back.SUPABASE_ANON_KEY || front.SUPABASE_ANON_KEY,
        'Content-Type': 'application/json' },
      body: JSON.stringify({ email: entry[0], password: entry[1].password }),
      signal: AbortSignal.timeout(20000),
    });
    record(`fresh login ${role}`, r.status, r.status === 200);
    if (!r.ok) continue;
    const session = await r.json();
    const token = session.access_token;
    const responses = {};
    for (const path of paths) {
      const response = await api(path, token);
      responses[path] = response;
      record(`${role} ${path}`, response.status, response.status === 200 && response.body.success === true &&
        (path !== '/auth/me/role' || response.body.data?.role === role),
      path === '/auth/me/role' ? { resolvedRole: response.body.data?.role } :
        { rows: Array.isArray(response.body.data) ? response.body.data.length : undefined });
    }
    try {
      const assignment = await db.$transaction(async tx => {
        await tx.$executeRawUnsafe('SET TRANSACTION READ ONLY');
        return tx.trustedUserRole.findUnique({ where: { userId: session.user.id }, select: { role: true } });
      });
      record(`${role} role versus configured DB (not Render environment proof)`, null,
        assignment?.role === role && responses['/auth/me/role'].body.data?.role === assignment?.role);
    } catch { record(`${role} DB role comparison unavailable`, null, false); }
    const report = responses['/warehouse/reports'].body.data;
    const dashboard = responses['/warehouse/dashboard'].body.data;
    if (Array.isArray(report) && dashboard) {
      record(`${role} report/dashboard consistency`, null,
        dashboard.totalProducts === report.length &&
        dashboard.totalStockQuantity === report.reduce((n, x) => n + x.totalOnHand, 0) &&
        dashboard.totalReserved === report.reduce((n, x) => n + x.totalReserved, 0));
    }
    const stockRows = responses['/inventory/stock'].body.data;
    if (Array.isArray(stockRows) && stockRows.length) {
      const sku = stockRows[0].product.sku;
      const expected = stockRows.filter(x => x.product.sku === sku)
        .reduce((n, x) => n + x.quantityOnHand - x.quantityReserved, 0);
      const response = await api('/ai/query-stock', token, { sku });
      const items = response.body.data?.items;
      record(`${role} AI available quantity versus REST stock`, response.status,
        response.status === 200 && Array.isArray(items) && items.length > 0 &&
        items.every(x => x.sku === sku) && items.reduce((n, x) => n + x.quantity, 0) === expected);
    }
    for (const [text, expected] of [
      ['Trong kho còn bao nhiêu thùng mì?', 'query_stock'],
      ['Xem báo cáo tồn kho hôm nay', 'report'],
      ['Tạo phiếu xuất 5 hộp mì (chỉ phân tích ý định)', 'create_order'],
    ]) {
      const response = await api('/ai/parse-intent', token, { text });
      record(`${role} Vietnamese parse ${expected}`, response.status,
        response.status === 200 && response.body.data?.intent === expected,
        { intent: response.body.data?.intent });
    }
    const response = await api('/ai/query-stock', token, { sku: 'VALIDATION-NONEXISTENT-20261201' });
    record(`${role} AI empty stock`, response.status, response.status === 200 &&
      response.body.data?.items?.length === 0 && typeof response.body.data?.answer === 'string');
    const invalid = await api('/ai/parse-intent', token, { text: '' });
    record(`${role} invalid AI input`, invalid.status, invalid.status === 400);
  }
} catch { record('validation interrupted (sanitized)', null, false); }
finally {
  await db.$disconnect();
  writeFileSync('.env.production-validation.json', JSON.stringify({ target: base,
    observedAt: new Date().toISOString(), results }, null, 2));
}
if (results.some(r => !r.pass)) process.exitCode = 1;
