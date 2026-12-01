import { Prisma } from '@prisma/client';
import { describe, expect, it, vi } from 'vitest';
import type { PrismaService } from '../prisma/prisma.service.js';
import { PrismaOrderConfirmationAdapter } from './prisma-order-confirmation.adapter.js';

const actor = '00000000-0000-4000-8000-000000000001';
const orderId = '00000000-0000-4000-8000-000000000002';
const product = '00000000-0000-4000-8000-000000000003';
const location = '00000000-0000-4000-8000-000000000004';
const itemId = '00000000-0000-4000-8000-000000000005';

function fixture() {
  const sql: string[] = [];
  const raw = vi.fn(async (parts: TemplateStringsArray) => {
    const statement = parts.join('?');
    sql.push(statement);
    if (statement.includes('set_config')) return [{}];
    if (statement.includes('INSERT INTO public.idempotency_keys'))
      return [{ scope_id: actor }];
    if (statement.includes('FROM public.warehouse_orders'))
      return [
        {
          id: orderId,
          type: 'OUTBOUND',
          status: 'CONFIRMED',
          createdBy: actor,
        },
      ];
    if (statement.includes('FROM public.warehouse_order_items'))
      return [
        {
          id: '00000000-0000-4000-8000-000000000006',
          productId: product,
          locationId: location,
          lotNumber: null,
          expiryDate: null,
          expectedQuantity: 2,
          actualQuantity: 2,
        },
      ];
    if (statement.includes('FROM public.order_inventory_reservations'))
      return [{ inventoryItemId: itemId, quantity: 2, status: 'ACTIVE' }];
    if (statement.includes('FROM public.inventory_items'))
      return [
        {
          id: itemId,
          productId: product,
          locationId: location,
          lotNumber: null,
          expiryDate: null,
          quantityOnHand: 5,
          quantityReserved: 1,
        },
      ];
    if (statement.includes('pg_advisory_xact_lock')) return [];
    throw new Error('Unexpected SQL');
  });
  const updateStock = vi.fn(async () => ({ count: 1 }));
  const updateLine = vi.fn(async () => ({ count: 1 }));
  const ledger = vi.fn(async () => ({ id: 'ledger' }));
  const updateOrder = vi.fn(async () => ({ count: 1 }));
  const completeKey = vi.fn(async () => ({ count: 1 }));
  const updateReservation = vi.fn(async () => ({ count: 1 }));
  const overrideAudit = vi.fn(async () => ({ id: 'override-audit' }));
  const tx = {
    $queryRaw: raw,
    inventoryItem: { updateMany: updateStock },
    warehouseOrderItem: { updateMany: updateLine },
    stockLedger: { create: ledger },
    warehouseOrder: { updateMany: updateOrder },
    idempotencyKey: { updateMany: completeKey },
    orderInventoryReservation: { updateMany: updateReservation },
    orderAdminOverrideAudit: { create: overrideAudit },
  };
  const run = vi.fn(
    async (work: (client: typeof tx) => Promise<unknown>, _options?: unknown) =>
      work(tx),
  );
  const adapter = new PrismaOrderConfirmationAdapter(
    { $transaction: run } as unknown as PrismaService,
    async () => {},
  );
  return {
    adapter,
    run,
    raw,
    sql,
    updateStock,
    updateLine,
    ledger,
    updateOrder,
    completeKey,
    updateReservation,
    overrideAudit,
  };
}

describe('unwired Prisma confirmation adapter (SQL-shaped mocks)', () => {
  it('uses one serializable transaction, parameterized locks and count-checked updates', async () => {
    const f = fixture();
    await f.adapter.transaction(async (tx) => {
      await tx.claimOrLock({
        scopeId: actor,
        key: 'key',
        method: 'POST',
        path: '/orders/x',
        hash: 'a'.repeat(64),
        now: new Date(),
        expiresAt: new Date(Date.now() + 60_000),
      });
      expect(await tx.lockOrder(orderId)).toMatchObject({
        status: 'CONFIRMED',
      });
      expect(await tx.loadLines(orderId)).toHaveLength(1);
      await tx.updateActualQuantity(
        orderId,
        '00000000-0000-4000-8000-000000000006',
        2,
      );
      expect(
        await tx.lockInventoryByIdentity(product, location, null),
      ).toHaveLength(1);
      await tx.updateOnHand(itemId, 3);
      expect(await tx.lockReservation('00000000-0000-4000-8000-000000000006')).toMatchObject({ status: 'ACTIVE' });
      await tx.updateReserved(itemId, 0);
      await tx.markReservation('00000000-0000-4000-8000-000000000006', 'CONSUMED');
      await tx.appendLedger({
        transactionType: 'OUTBOUND',
        inventoryItemId: itemId,
        productId: product,
        locationId: location,
        delta: -2,
        balance: 3,
        actorId: actor,
        orderId,
        orderItemId: '00000000-0000-4000-8000-000000000006',
      });
      await tx.completeOrder(orderId, 'OUTBOUND', actor, new Date());
      await tx.completeClaim({
        scopeId: actor,
        key: 'key',
        statusCode: 200,
        response: { orderId, movements: 1 },
      });
    });
    expect(f.run).toHaveBeenCalledTimes(1);
    expect(f.run.mock.calls[0][1]).toMatchObject({
      isolationLevel: Prisma.TransactionIsolationLevel.Serializable,
      maxWait: 2000,
      timeout: 10000,
    });
    expect(
      f.sql.some(
        (s) =>
          s.includes('FROM public.warehouse_orders') &&
          s.includes('FOR UPDATE'),
      ),
    ).toBe(true);
    expect(
      f.sql.some(
        (s) =>
          s.includes('FROM public.warehouse_order_items') &&
          s.includes('ORDER BY id FOR UPDATE'),
      ),
    ).toBe(true);
    expect(
      f.sql.some(
        (s) =>
          s.includes('IS NOT DISTINCT FROM') &&
          s.includes('ORDER BY id FOR UPDATE'),
      ),
    ).toBe(true);
    expect(f.sql.join(' ')).not.toContain(orderId);
    expect(f.updateStock).toHaveBeenCalledWith({
      where: { id: itemId },
      data: { quantityOnHand: 3 },
    });
    expect(f.updateLine).toHaveBeenCalledWith({
      where: {
        id: '00000000-0000-4000-8000-000000000006',
        orderId,
        order: { status: 'CONFIRMED' },
      },
      data: { actualQuantity: 2 },
    });
    expect(f.updateOrder).toHaveBeenCalledWith({
      where: { id: orderId, type: 'OUTBOUND', status: 'CONFIRMED' },
      data: {
        status: 'COMPLETED',
        completedBy: actor,
        completedAt: expect.any(Date),
      },
    });
    expect(f.ledger).toHaveBeenCalledTimes(1);
    expect(f.ledger).toHaveBeenCalledWith({
      data: expect.objectContaining({
        orderItemId: '00000000-0000-4000-8000-000000000006',
      }),
    });
    expect(f.completeKey).toHaveBeenCalledTimes(1);
    expect(f.updateReservation).toHaveBeenCalledWith({
      where: { orderItemId: '00000000-0000-4000-8000-000000000006', status: 'ACTIVE' },
      data: { status: 'CONSUMED' },
    });
  });

  it('writes the ADMIN override audit through the active Prisma transaction', async () => {
    const f = fixture();
    await f.adapter.transaction((tx) => tx.appendAdminOverrideAudit({
      orderId,
      actorId: actor,
      reason: 'Approved exception',
    }));
    expect(f.overrideAudit).toHaveBeenCalledWith({
      data: {
        orderId,
        actorId: actor,
        action: 'COMPLETE',
        reason: 'Approved exception',
      },
    });
  });

  it('propagates state count failure before claim completion', async () => {
    const f = fixture();
    f.updateOrder.mockResolvedValueOnce({ count: 0 });
    await expect(
      f.adapter.transaction((tx) => tx.completeOrder(orderId, 'INBOUND', actor, new Date())),
    ).rejects.toThrow('Order state changed');
    expect(f.completeKey).not.toHaveBeenCalled();
  });
  it('rejects line update count drift before stock and ledger writes', async () => {
    const f = fixture();
    f.updateLine.mockResolvedValueOnce({ count: 0 });
    await expect(
      f.adapter.transaction((tx) =>
        tx.updateActualQuantity(
          orderId,
          '00000000-0000-4000-8000-000000000006',
          2,
        ),
      ),
    ).rejects.toThrow('Order line state changed');
    expect(f.updateStock).not.toHaveBeenCalled();
    expect(f.ledger).not.toHaveBeenCalled();
  });
});
