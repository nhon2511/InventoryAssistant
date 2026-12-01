// Live checks restricted to newly created, uniquely labelled demo records.
import { loadEnvFile } from 'node:process';
import { parseEnv } from 'node:util';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
loadEnvFile('.env');
const f = parseEnv(readFileSync('../.env', 'utf8'));
const credentials = JSON.parse(readFileSync('.env.demo.json', 'utf8'));
const sessions = {};
const db = new PrismaClient({ log: [] });
const prefix = 'WMS-DEMO-COUNT-' + Date.now();
async function call(role, method, path, body, expected = [200]) {
  const r = await fetch('http://localhost:3000/api/v1' + path, { method,
    headers: { Authorization: 'Bearer ' + sessions[role], 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(15000) });
  console.log(JSON.stringify({ method, path: path.split('?')[0].replace(/[0-9a-f]{8}-[0-9a-f-]{27}/g, ':id'),
    status: r.status, pass: expected.includes(r.status) }));
  if (!expected.includes(r.status)) throw Error('Unexpected API status');
  return r.status === 204 ? null : (await r.json()).data;
}
try {
  let ready = false;
  for (let attempt = 0; attempt < 20 && !ready; attempt++) {
    try { ready = (await fetch('http://localhost:3000/api/v1/health/readiness')).ok; } catch { /* starting */ }
    if (!ready) await new Promise(resolve => setTimeout(resolve, 500));
  }
  if (!ready) throw Error('Backend not ready');
  for (const [email, c] of Object.entries(credentials)) {
    const r = await fetch(process.env.SUPABASE_URL + '/auth/v1/token?grant_type=password', {
      method: 'POST', headers: { apikey: f.SUPABASE_ANON_KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password: c.password }) });
    if (!r.ok) throw Error('Login failed');
    sessions[c.role] = (await r.json()).access_token;
  }
  const product = await call('ADMIN', 'POST', '/products', { name: prefix, sku: prefix, barcode: prefix }, [201]);
  const location = await call('ADMIN', 'POST', '/locations', { zoneCode: 'DEMO', aisleCode: 'A',
    rackCode: 'R', binCode: 'B', locationBarcode: prefix }, [201]);
  const firstInbound = await call('STAFF', 'POST', '/orders/draft', { type: 'INBOUND', requestId: randomUUID(),
    note: prefix, items: [{ productId: product.id, locationId: location.id, lotNumber: prefix, expectedQuantity: 10 }] }, [201]);
  const firstApproved = await call('MANAGER', 'POST', `/orders/${firstInbound.id}/review`,
    { approve: true, idempotencyKey: randomUUID() }, [200,201]);
  await call('STAFF', 'POST', `/orders/${firstInbound.id}/confirm`, { type: 'INBOUND', idempotencyKey: randomUUID(),
    lines: firstApproved.items.map(line => ({ lineId: line.id, actualQuantity: 10 })) });
  const item = await db.inventoryItem.findFirst({ where: { productId: product.id, lotNumber: prefix } });
  const count = { inventoryItemId: item.id, expectedOnHand: 10, countedQuantity: 8,
    reason: 'Demo physical count', idempotencyKey: randomUUID() };
  await call('STAFF', 'POST', '/warehouse/counts', count, [403]);
  await call('MANAGER', 'POST', '/warehouse/counts', count);
  await call('MANAGER', 'POST', '/warehouse/counts', count);
  await call('MANAGER', 'POST', '/warehouse/counts', { ...count, idempotencyKey: randomUUID() }, [409]);
  const order = await call('STAFF', 'POST', '/orders/draft', { type: 'INBOUND', requestId: randomUUID(),
    note: prefix, items: [{ productId: product.id, locationId: location.id, lotNumber: prefix, expectedQuantity: 2 }] }, [201]);
  const approved = await call('MANAGER', 'POST', `/orders/${order.id}/review`,
    { approve: true, idempotencyKey: randomUUID() }, [201, 200]);
  await call('ADMIN', 'POST', `/orders/${order.id}/confirm`, { type: 'INBOUND', idempotencyKey: randomUUID(),
    adminOverrideReason: 'Demo admin completion on behalf of creator',
    lines: approved.items.map(line => ({ lineId: line.id, actualQuantity: 2 })) });
  const auditCount = await db.orderAdminOverrideAudit.count({ where: { orderId: order.id } });
  const history = await call('STAFF', 'GET', `/warehouse/ledger?inventoryItemId=${item.id}`);
  const report = await call('STAFF', 'GET', '/warehouse/reports');
  await call('STAFF', 'GET', '/warehouse/dashboard');
  const pass = auditCount === 1 && history.length === 3 &&
    history.some(event => event.transactionType === 'ADJUSTMENT' && event.delta === -2) &&
    report.find(row => row.productId === product.id)?.totalOnHand === 10;
  console.log(JSON.stringify({ auditAndStocktakeReportConsistent: pass }));
  if (!pass) throw Error('Consistency failure');
  const outbound = await call('STAFF', 'POST', '/orders/draft', { type: 'OUTBOUND', requestId: randomUUID(),
    note: prefix, items: [{ productId: product.id, locationId: location.id, lotNumber: prefix, expectedQuantity: 3 }] }, [201]);
  await call('MANAGER', 'POST', `/orders/${outbound.id}/review`, { approve: true, idempotencyKey: randomUUID() }, [200,201]);
  await call('MANAGER', 'POST', '/warehouse/counts', { inventoryItemId: item.id, expectedOnHand: 10,
    countedQuantity: 2, reason: 'Demo must protect reservations', idempotencyKey: randomUUID() }, [422]);
  await call('MANAGER', 'POST', `/orders/${outbound.id}/cancel`, { idempotencyKey: randomUUID() });
} catch { console.log('WAREHOUSE_TEST_FAILED; details suppressed'); process.exitCode = 1; }
finally { await db.$disconnect(); }
