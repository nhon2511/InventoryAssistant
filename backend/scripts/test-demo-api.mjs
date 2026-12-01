// Live demo test: only creates/changes its own uniquely prefixed demo records.
import { loadEnvFile } from 'node:process';
import { parseEnv } from 'node:util';
import { readFileSync, writeFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
loadEnvFile('.env');
const frontend = parseEnv(readFileSync('../.env', 'utf8'));
const credentials = JSON.parse(readFileSync('.env.demo.json', 'utf8'));
const key = process.env.SUPABASE_ANON_KEY || frontend.SUPABASE_ANON_KEY;
const base = 'http://localhost:3000/api/v1';
const prefix = `WMS-DEMO-${Date.now()}`;
const results = [];
const sessions = {};
const db = new PrismaClient({ log: [] });
async function auth(path, body, token) {
  const r = await fetch(`${process.env.SUPABASE_URL}/auth/v1/${path}`, {
    method: 'POST', headers: { apikey: key, 'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(15000),
  });
  const data = r.status === 204 ? {} : await r.json();
  if (!r.ok) throw Error(`Auth ${path.split('?')[0]} HTTP ${r.status}`);
  return data;
}
async function api(label, role, method, path, body, expected) {
  const r = await fetch(base + path, { method, headers: { 'Content-Type': 'application/json',
    Authorization: `Bearer ${sessions[role].access_token}` },
    body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(15000) });
  const b = r.status === 204 ? {} : await r.json();
  const pass = expected.includes(r.status);
  results.push({ label, status: r.status, pass });
  console.log(JSON.stringify(results.at(-1)));
  if (!pass) throw Error(`Unexpected HTTP status in ${label}`);
  return b.data;
}
try {
  for (const [email, c] of Object.entries(credentials)) {
    sessions[c.role] = await auth('token?grant_type=password', { email, password: c.password });
    await api(`role ${c.role}`, c.role, 'GET', '/auth/me/role', null, [200]);
  }
  await api('staff cannot create product', 'STAFF', 'POST', '/products',
    { name: prefix, sku: prefix, barcode: prefix }, [403]);
  const product = await api('create product', 'MANAGER', 'POST', '/products',
    { name: prefix, sku: prefix, barcode: prefix, unit: 'Pcs' }, [201]);
  const location = await api('create location', 'MANAGER', 'POST', '/locations',
    { zoneCode: 'DEMO', aisleCode: 'A', rackCode: 'R', binCode: 'B', locationBarcode: prefix }, [201]);
  await api('update product', 'MANAGER', 'PUT', `/products/${product.id}`, { name: prefix + ' updated' }, [200]);
  await api('update location', 'MANAGER', 'PUT', `/locations/${location.id}`, { binCode: 'DEMO-B' }, [200]);
  await api('read product', 'STAFF', 'GET', `/products/${product.id}`, null, [200]);
  await api('read location', 'STAFF', 'GET', `/locations/${location.id}`, null, [200]);
  const disposable = await api('create disposable product', 'ADMIN', 'POST', '/products',
    { name: prefix + '-DELETE', sku: prefix + '-DELETE', barcode: prefix + '-DELETE' }, [201]);
  await api('manager cannot delete', 'MANAGER', 'DELETE', `/products/${disposable.id}`, null, [403]);
  await api('delete own unreferenced demo product', 'ADMIN', 'DELETE', `/products/${disposable.id}`, null, [204]);
  const disposableLocation = await api('create disposable location', 'ADMIN', 'POST', '/locations',
    { zoneCode: 'DEMO', aisleCode: 'A', rackCode: 'R', binCode: 'B', locationBarcode: prefix + '-DELETE' }, [201]);
  await api('delete own unreferenced demo location', 'ADMIN', 'DELETE', `/locations/${disposableLocation.id}`, null, [204]);
  await api('reject invalid product', 'ADMIN', 'POST', '/products', { name: '' }, [400]);
  const movement = { productId: product.id, locationId: location.id, lotNumber: prefix,
    quantity: 20, idempotencyKey: randomUUID() };
  await api('receive', 'MANAGER', 'POST', '/inventory/receive', movement, [200, 201]);
  await api('receive replay', 'MANAGER', 'POST', '/inventory/receive', movement, [200, 201]);
  await api('idempotency conflict', 'MANAGER', 'POST', '/inventory/receive', { ...movement, quantity: 21 }, [409]);
  async function order(type, quantity, cancel = false) {
    const draft = await api(`${type} draft`, 'STAFF', 'POST', '/orders/draft', {
      type, requestId: randomUUID(), note: prefix,
      items: [{ productId: product.id, locationId: location.id, lotNumber: prefix, expectedQuantity: quantity }],
    }, [201]);
    const id = draft.id;
    const review = { approve: true, idempotencyKey: randomUUID() };
    await api('staff cannot review', 'STAFF', 'POST', `/orders/${id}/review`, review, [403]);
    const approved = await api(`${type} approve`, 'MANAGER', 'POST', `/orders/${id}/review`, review, [200, 201]);
    if (cancel) { await api('cancel reservations', 'MANAGER', 'POST', `/orders/${id}/cancel`,
      { idempotencyKey: randomUUID() }, [200]); return; }
    const confirm = { type, idempotencyKey: randomUUID(),
      lines: approved.items.map(line => ({ lineId: line.id, actualQuantity: quantity })) };
    await api(`${type} complete`, 'STAFF', 'POST', `/orders/${id}/confirm`, confirm, [200]);
    await api(`${type} complete replay`, 'STAFF', 'POST', `/orders/${id}/confirm`, confirm, [200]);
  }
  await order('INBOUND', 5);
  await order('OUTBOUND', 3);
  await order('OUTBOUND', 2, true);
  await api('ship', 'MANAGER', 'POST', '/inventory/ship', { ...movement, quantity: 2, idempotencyKey: randomUUID() }, [200, 201]);
  await api('stock read', 'STAFF', 'GET', `/inventory/stock?productId=${product.id}`, null, [200]);
  await api('referenced product delete blocked', 'ADMIN', 'DELETE', `/products/${product.id}`, null, [409]);
  const item = await db.inventoryItem.findFirst({ where: { productId: product.id, locationId: location.id, lotNumber: prefix } });
  const ledgerCount = await db.stockLedger.count({ where: { productId: product.id } });
  const active = await db.orderInventoryReservation.count({ where: { inventoryItemId: item.id, status: 'ACTIVE' } });
  const consistent = item.quantityOnHand === 20 && item.quantityReserved === 0 && ledgerCount === 4 && active === 0;
  results.push({ label: 'demo balance/ledger/reservation consistency', pass: consistent });
  console.log(JSON.stringify(results.at(-1)));
  if (!consistent) throw Error('Demo consistency assertion failed');
  sessions.STAFF = await auth('token?grant_type=refresh_token', { refresh_token: sessions.STAFF.refresh_token });
  await api('refreshed session accepted', 'STAFF', 'GET', '/auth/me/role', null, [200]);
  for (const session of Object.values(sessions)) await auth('logout', undefined, session.access_token);
  results.push({ label: 'Auth refresh/logout', pass: true });
} catch (error) {
  // Only our static labels/status are exposed; never print server bodies or SDK errors.
  console.log('DEMO_API_TEST_STOPPED; inspect pass/status results above');
  process.exitCode = 1;
} finally {
  writeFileSync('.env.demo-run.json', JSON.stringify({ prefix, results }, null, 2), { mode: 0o600 });
  await db.$disconnect();
}
