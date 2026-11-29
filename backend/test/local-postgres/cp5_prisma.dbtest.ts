import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { InventoryCommandService } from '../../src/inventory-contract/inventory-command.service.js';
import { OrderConfirmationService } from '../../src/inventory-contract/order-confirmation.service.js';
import { PrismaInventoryTransactionAdapter } from '../../src/inventory-contract/prisma-inventory-transaction.adapter.js';
import { PrismaOrderConfirmationAdapter } from '../../src/inventory-contract/prisma-order-confirmation.adapter.js';
import { OrdersService } from '../../src/orders/orders.service.js';
import { admin, assertLocalPg17, backend, client } from './target.js';

const actorId = '50000000-0000-4000-8000-000000000001';
const secondActorId = '50000000-0000-4000-8000-000000000002';

const principals = {
  verifyAccessToken: async () => ({
    subjectId: actorId,
    scopeId: actorId,
    issuer: 'https://local-rehearsal.invalid/auth/v1',
    audience: 'authenticated' as const,
    authorizationSource: 'verified-jwt' as const,
    trustedRole: 'MANAGER' as const,
  }),
};

function createServices() {
  return {
    confirmation: new OrderConfirmationService(
      new PrismaOrderConfirmationAdapter(backend as never, async () => {}),
      principals,
    ),
    movement: new InventoryCommandService(
      new PrismaInventoryTransactionAdapter(backend as never, async () => {}),
      principals,
      () => new Date('2026-11-28T00:00:00.000Z'),
    ),
  };
}

async function fixture(
  options: {
    orderCount?: number;
    stock?: number;
    reserved?: number;
    lineCount?: number;
    status?: 'PENDING' | 'CONFIRMED';
  } = {},
) {
  const suffix = randomUUID().replaceAll('-', '').slice(0, 12);
  await admin.$executeRaw`
    INSERT INTO auth.users (id) VALUES (${actorId}::uuid)
    ON CONFLICT (id) DO NOTHING
  `;
  await admin.$executeRaw`
    INSERT INTO auth.users (id) VALUES (${secondActorId}::uuid)
    ON CONFLICT (id) DO NOTHING
  `;
  const product = await admin.product.create({
    data: {
      sku: `P33-${suffix}`,
      barcode: `P33-BC-${suffix}`,
      name: 'Synthetic rehearsal item',
      unit: 'ea',
    },
  });
  const location = await admin.location.create({
    data: {
      zoneCode: 'P33',
      aisleCode: suffix.slice(0, 4),
      rackCode: 'R1',
      binCode: 'B1',
      locationBarcode: `P33-LOC-${suffix}`,
    },
  });
  const inventory = await admin.inventoryItem.create({
    data: {
      productId: product.id,
      locationId: location.id,
      quantityOnHand: options.stock ?? 10,
      quantityReserved: options.reserved ?? 2,
      lotNumber: `LOT-${suffix}`,
    },
  });

  const orders = [];
  for (let n = 0; n < (options.orderCount ?? 1); n++) {
    const order = await admin.warehouseOrder.create({
      data: {
        orderCode: `P33-${suffix}-${n}`,
        type: 'OUTBOUND',
        status: options.status ?? 'CONFIRMED',
        createdBy: actorId,
      },
    });
    const lines = [];
    for (let i = 0; i < (options.lineCount ?? 1); i++) {
      const line = await admin.warehouseOrderItem.create({
        data: {
          orderId: order.id,
          productId: product.id,
          locationId: location.id,
          expectedQuantity: 6,
          actualQuantity: 0,
          lotNumber: inventory.lotNumber,
        },
      });
      lines.push(line);
    }
    orders.push({ ...order, lines });
  }
  if ((options.status ?? 'CONFIRMED') === 'CONFIRMED') {
    const reservations = orders.flatMap((order) =>
      order.lines.map((line) => ({
        orderItemId: line.id,
        inventoryItemId: inventory.id,
        quantity: line.expectedQuantity,
        status: 'ACTIVE',
      })),
    );
    await admin.orderInventoryReservation.createMany({ data: reservations });
    await admin.inventoryItem.update({
      where: { id: inventory.id },
      data: {
        quantityReserved:
          (options.reserved ?? 2) +
          reservations.reduce((sum, row) => sum + row.quantity, 0),
      },
    });
  }
  return { product, location, inventory, orders };
}

function command(
  order: { id: string; lines: Array<{ id: string }> },
  key = `p33-${randomUUID()}`,
) {
  return {
    orderId: order.id,
    type: 'OUTBOUND' as const,
    idempotencyKey: key,
    lines: order.lines.map((line) => ({ lineId: line.id, actualQuantity: 3 })),
  };
}

beforeAll(async () => {
  await assertLocalPg17();
});

afterAll(async () => {
  // The runner targets a dedicated disposable database/container. Ledger
  // append-only triggers intentionally prohibit per-row cleanup between runs.
  await Promise.all([
    admin.$disconnect(),
    backend.$disconnect(),
    client.$disconnect(),
  ]);
});

describe('CP5 with real Prisma interactive transactions on isolated PostgreSQL 17', () => {
  it('requires a reason for ADMIN completion override and commits its audit atomically', async () => {
    const f = await fixture();
    await admin.trustedUserRole.upsert({
      where: { userId: secondActorId },
      create: {
        userId: secondActorId,
        role: 'ADMIN',
        grantedBy: actorId,
        assignmentSource: 'ADMIN',
      },
      update: { role: 'ADMIN', grantedBy: actorId, assignmentSource: 'ADMIN' },
    });
    const adminPrincipals = {
      verifyAccessToken: async () => {
        const principal = await principals.verifyAccessToken();
        return {
          ...principal,
          subjectId: secondActorId,
          scopeId: secondActorId,
          trustedRole: 'ADMIN' as const,
        };
      },
    };
    const service = new OrderConfirmationService(
      new PrismaOrderConfirmationAdapter(backend as never, async () => {}),
      adminPrincipals,
    );
    const input = command(f.orders[0]);
    await expect(service.confirm('synthetic-jwt', input)).rejects.toThrow(
      'Admin override reason is required',
    );
    expect(
      await admin.orderAdminOverrideAudit.count({
        where: { orderId: f.orders[0].id },
      }),
    ).toBe(0);

    await expect(
      service.confirm('synthetic-jwt', {
        ...input,
        adminOverrideReason: 'Operational exception approved by administrator',
      }),
    ).resolves.toMatchObject({ kind: 'applied' });
    const audit = await admin.orderAdminOverrideAudit.findFirstOrThrow({
      where: { orderId: f.orders[0].id },
    });
    expect(audit).toMatchObject({
      actorId: secondActorId,
      action: 'COMPLETE',
      reason: 'Operational exception approved by administrator',
    });
  });

  it('rolls back ADMIN override audit when the real Prisma transaction fails later', async () => {
    const f = await fixture();
    await admin.trustedUserRole.upsert({
      where: { userId: secondActorId },
      create: {
        userId: secondActorId,
        role: 'ADMIN',
        grantedBy: actorId,
        assignmentSource: 'ADMIN',
      },
      update: { role: 'ADMIN', grantedBy: actorId, assignmentSource: 'ADMIN' },
    });
    const otherProduct = await admin.product.create({
      data: {
        sku: `P37-ROLLBACK-${randomUUID().slice(0, 8)}`,
        barcode: `P37-ROLLBACK-${randomUUID().slice(0, 8)}`,
        name: 'Synthetic rollback product',
      },
    });
    await admin.warehouseOrderItem.update({
      where: { id: f.orders[0].lines[0].id },
      data: { productId: otherProduct.id },
    });
    const adminPrincipals = {
      verifyAccessToken: async () => ({
        ...(await principals.verifyAccessToken()),
        subjectId: secondActorId,
        scopeId: secondActorId,
        trustedRole: 'ADMIN' as const,
      }),
    };
    const service = new OrderConfirmationService(
      new PrismaOrderConfirmationAdapter(backend as never, async () => {}),
      adminPrincipals,
    );
    await expect(
      service.confirm('synthetic-jwt', {
        ...command(f.orders[0]),
        adminOverrideReason: 'Synthetic rollback verification',
      }),
    ).rejects.toThrow('Missing or ambiguous');
    expect(
      await admin.orderAdminOverrideAudit.count({
        where: { orderId: f.orders[0].id },
      }),
    ).toBe(0);
    expect(
      (
        await admin.warehouseOrder.findUniqueOrThrow({
          where: { id: f.orders[0].id },
        })
      ).status,
    ).toBe('CONFIRMED');
  });

  it('commits one order line and ledger event, replays the same key, and rejects a changed payload', async () => {
    const f = await fixture();
    const services = createServices();
    const input = command(f.orders[0]);
    await expect(
      services.confirmation.confirm('synthetic-jwt', input),
    ).resolves.toMatchObject({ kind: 'applied', movements: 1 });
    await expect(
      services.confirmation.confirm('synthetic-jwt', input),
    ).resolves.toMatchObject({ kind: 'replay', movements: 1 });
    await expect(
      services.confirmation.confirm('synthetic-jwt', {
        ...input,
        lines: [{ lineId: f.orders[0].lines[0].id, actualQuantity: 2 }],
      }),
    ).resolves.toMatchObject({ kind: 'conflict' });
    await expect(
      services.confirmation.confirm(
        'synthetic-jwt',
        command(f.orders[0], `p33-new-key-${randomUUID()}`),
      ),
    ).rejects.toThrow(/Order cannot be confirmed|Order not found/);
    const item = await admin.inventoryItem.findUniqueOrThrow({
      where: { id: f.inventory.id },
    });
    const order = await admin.warehouseOrder.findUniqueOrThrow({
      where: { id: f.orders[0].id },
    });
    const ledger = await admin.stockLedger.findMany({
      where: { orderId: f.orders[0].id },
    });
    expect(item.quantityOnHand).toBe(7);
    expect(order.status).toBe('COMPLETED');
    expect(ledger).toHaveLength(1);
    expect(ledger[0].orderItemId).toBe(f.orders[0].lines[0].id);
  });

  it('rolls back earlier line and claim when a later line has no matching inventory', async () => {
    const f = await fixture({ lineCount: 2, stock: 20, reserved: 0 });
    await admin.warehouseOrderItem
      .update({
        where: { id: f.orders[0].lines[1].id },
        data: { productId: randomUUID() },
      })
      .catch(async () => {
        const other = await admin.product.create({
          data: {
            sku: `P33-MISS-${randomUUID().slice(0, 8)}`,
            barcode: `P33-MISS-BC-${randomUUID().slice(0, 8)}`,
            name: 'Synthetic missing stock product',
            unit: 'ea',
          },
        });
        await admin.warehouseOrderItem.update({
          where: { id: f.orders[0].lines[1].id },
          data: { productId: other.id },
        });
      });
    const services = createServices();
    const input = command(f.orders[0]);
    await expect(
      services.confirmation.confirm('synthetic-jwt', input),
    ).rejects.toThrow();
    expect(
      (
        await admin.inventoryItem.findUniqueOrThrow({
          where: { id: f.inventory.id },
        })
      ).quantityOnHand,
    ).toBe(20);
    expect(
      await admin.stockLedger.count({ where: { orderId: f.orders[0].id } }),
    ).toBe(0);
    expect(
      await admin.idempotencyKey.count({
        where: { scopeId: actorId, key: input.idempotencyKey },
      }),
    ).toBe(0);
    expect(
      (
        await admin.warehouseOrder.findUniqueOrThrow({
          where: { id: f.orders[0].id },
        })
      ).status,
    ).toBe('CONFIRMED');
  });

  it('serializes concurrent approvals competing for the same available inventory', async () => {
    const f = await fixture({
      orderCount: 2,
      stock: 10,
      reserved: 2,
      status: 'PENDING',
    });
    const workflow = new OrdersService(backend as never);
    const results = await Promise.allSettled(
      f.orders.map((order) =>
        workflow.reviewOrder(
          order.id,
          true,
          actorId,
          `p33-approve-${randomUUID()}`,
        ),
      ),
    );
    expect(
      results.filter((result) => result.status === 'fulfilled'),
    ).toHaveLength(1);
    expect(
      results.filter((result) => result.status === 'rejected'),
    ).toHaveLength(1);
    const item = await admin.inventoryItem.findUniqueOrThrow({
      where: { id: f.inventory.id },
    });
    expect(item.quantityOnHand).toBe(10);
    expect(item.quantityReserved).toBe(8);
    expect(
      await admin.orderInventoryReservation.count({
        where: { inventoryItemId: item.id, status: 'ACTIVE' },
      }),
    ).toBe(1);
    expect(
      await admin.stockLedger.count({ where: { inventoryItemId: item.id } }),
    ).toBe(0);
  });

  it('approves with an atomic reservation, replays the key, then cancels and releases it idempotently', async () => {
    const f = await fixture({ status: 'PENDING', stock: 12, reserved: 2 });
    const workflow = new OrdersService(backend as never);
    const order = f.orders[0];
    const approveKey = `p33-review-${randomUUID()}`;
    await workflow.reviewOrder(order.id, true, actorId, approveKey);
    await workflow.reviewOrder(order.id, true, actorId, approveKey);
    let item = await admin.inventoryItem.findUniqueOrThrow({
      where: { id: f.inventory.id },
    });
    expect(item.quantityReserved).toBe(8);
    expect(
      await admin.orderInventoryReservation.count({
        where: { orderItemId: order.lines[0].id, status: 'ACTIVE' },
      }),
    ).toBe(1);
    expect(
      await admin.idempotencyKey.count({
        where: { scopeId: actorId, key: approveKey },
      }),
    ).toBe(1);

    const cancelKey = `p33-cancel-${randomUUID()}`;
    await workflow.cancelConfirmed(order.id, actorId, cancelKey);
    await workflow.cancelConfirmed(order.id, actorId, cancelKey);
    item = await admin.inventoryItem.findUniqueOrThrow({
      where: { id: f.inventory.id },
    });
    expect(item.quantityReserved).toBe(2);
    expect(
      (
        await admin.warehouseOrder.findUniqueOrThrow({
          where: { id: order.id },
        })
      ).status,
    ).toBe('CANCELLED');
    expect(
      await admin.orderInventoryReservation.count({
        where: { orderItemId: order.lines[0].id, status: 'RELEASED' },
      }),
    ).toBe(1);
    expect(
      await admin.idempotencyKey.count({
        where: { scopeId: actorId, key: cancelKey },
      }),
    ).toBe(1);
  });

  it('replays concurrent use of one key and records exactly one movement', async () => {
    const f = await fixture();
    const service = createServices().confirmation;
    const input = command(f.orders[0]);
    const results = await Promise.all([
      service.confirm('synthetic-jwt', input),
      service.confirm('synthetic-jwt', input),
    ]);
    expect(results.map((result) => result.kind).sort()).toEqual([
      'applied',
      'replay',
    ]);
    expect(
      await admin.stockLedger.count({ where: { orderId: f.orders[0].id } }),
    ).toBe(1);
    expect(
      await admin.idempotencyKey.count({
        where: { scopeId: actorId, key: input.idempotencyKey },
      }),
    ).toBe(1);
  });

  it('routes standalone receive/ship through the same adapter, supports new rows, and enforces reserved stock', async () => {
    const suffix = randomUUID().replaceAll('-', '').slice(0, 12);
    await admin.$executeRaw`
      INSERT INTO auth.users (id) VALUES (${actorId}::uuid)
      ON CONFLICT (id) DO NOTHING
    `;
    const product = await admin.product.create({
      data: {
        sku: `P33-MOVE-${suffix}`,
        barcode: `P33-MOVE-BC-${suffix}`,
        name: 'Synthetic movement',
        unit: 'ea',
      },
    });
    const location = await admin.location.create({
      data: {
        zoneCode: 'P33',
        aisleCode: 'NEW',
        rackCode: 'R1',
        binCode: 'B1',
        locationBarcode: `P33-MOVE-LOC-${suffix}`,
      },
    });
    const service = createServices().movement;
    const key = `p33-receive-${randomUUID()}`;
    const input = {
      idempotencyKey: key,
      productId: product.id,
      locationId: location.id,
      quantity: 5,
    };
    const received = await service.receive('synthetic-jwt', input);
    expect(received.kind).toBe('applied');
    await expect(
      service.receive('synthetic-jwt', input),
    ).resolves.toMatchObject({ kind: 'replay' });
    if (received.kind !== 'applied')
      throw new Error('Expected applied receipt');
    await admin.inventoryItem.update({
      where: { id: received.inventoryItemId },
      data: { quantityReserved: 1 },
    });
    const shipKey = `p33-ship-${randomUUID()}`;
    await expect(
      service.ship('synthetic-jwt', {
        ...input,
        idempotencyKey: shipKey,
        quantity: 4,
      }),
    ).resolves.toMatchObject({ kind: 'applied', balance: 1 });
    const overShipKey = `p33-ship-over-${randomUUID()}`;
    await expect(
      service.ship('synthetic-jwt', {
        ...input,
        idempotencyKey: overShipKey,
        quantity: 1,
      }),
    ).rejects.toThrow('over-reserve');
    expect(
      (
        await admin.inventoryItem.findUniqueOrThrow({
          where: { id: received.inventoryItemId },
        })
      ).quantityOnHand,
    ).toBe(1);
    expect(
      await admin.stockLedger.count({
        where: { inventoryItemId: received.inventoryItemId },
      }),
    ).toBe(2);
  });

  it('confirms the gated MVP ACL, Nest grants, service_role cutback and disabled legacy RPC', async () => {
    const rows = await admin.$queryRaw<
      Array<{
        client_ledger: boolean;
        client_inventory_update: boolean;
        client_order_insert: boolean;
        client_profile_select: boolean;
        client_profile_insert: boolean;
        client_profile_update: boolean;
        client_profile_role_write: boolean;
        client_product_select: boolean;
        backend_ledger_insert: boolean;
        backend_stock_update: boolean;
        service_role_legacy_stock: boolean;
        service_role_ledger: boolean;
        rpc_authenticated: boolean;
        rpc_anon: boolean;
        legacy_rpc_fail_closed: boolean;
        anon_trigger_helpers_execute: boolean;
        service_role_trigger_helpers_execute: boolean;
        forced_rls: boolean;
      }>
    >`
      SELECT has_table_privilege('authenticated','public.stock_ledger','SELECT') AS client_ledger,
             has_table_privilege('authenticated','public.inventory_items','UPDATE') AS client_inventory_update,
             has_table_privilege('authenticated','public.warehouse_orders','INSERT') AS client_order_insert,
             has_table_privilege('authenticated','public.profiles','SELECT') AS client_profile_select,
             has_column_privilege('authenticated','public.profiles','id','INSERT') OR
               has_column_privilege('authenticated','public.profiles','full_name','INSERT') OR
               has_column_privilege('authenticated','public.profiles','phone_number','INSERT') AS client_profile_insert,
             has_column_privilege('authenticated','public.profiles','full_name','UPDATE') OR
               has_column_privilege('authenticated','public.profiles','phone_number','UPDATE') AS client_profile_update,
             has_column_privilege('authenticated','public.profiles','role','INSERT') OR
               has_column_privilege('authenticated','public.profiles','role','UPDATE') AS client_profile_role_write,
             has_table_privilege('authenticated','public.products','SELECT') AS client_product_select,
             has_table_privilege('wms_backend','public.stock_ledger','INSERT') AS backend_ledger_insert,
             has_column_privilege('wms_backend','public.inventory_items','quantity_on_hand','UPDATE') AS backend_stock_update,
             has_table_privilege('service_role','public.inventory_items','UPDATE') AS service_role_legacy_stock,
             has_table_privilege('service_role','public.stock_ledger','SELECT') AS service_role_ledger,
             has_function_privilege('authenticated','public.confirm_outbound_order(uuid)','EXECUTE') AS rpc_authenticated,
             has_function_privilege('anon','public.confirm_outbound_order(uuid)','EXECUTE') AS rpc_anon,
             position('Legacy RPC disabled' in pg_get_functiondef('public.confirm_outbound_order(uuid)'::regprocedure)) > 0 AS legacy_rpc_fail_closed,
             (has_function_privilege('anon','public.update_updated_at_column()','EXECUTE') OR
              has_function_privilege('anon','public.reject_append_only_mutation()','EXECUTE') OR
              has_function_privilege('anon','public.enforce_warehouse_order_transition()','EXECUTE')) AS anon_trigger_helpers_execute,
             (has_function_privilege('service_role','public.update_updated_at_column()','EXECUTE') OR
              has_function_privilege('service_role','public.reject_append_only_mutation()','EXECUTE') OR
              has_function_privilege('service_role','public.enforce_warehouse_order_transition()','EXECUTE')) AS service_role_trigger_helpers_execute,
             (SELECT relrowsecurity AND relforcerowsecurity FROM pg_class
              WHERE oid='public.stock_ledger'::regclass) AS forced_rls
    `;
    expect(rows[0]).toEqual({
      client_ledger: false,
      client_inventory_update: false,
      client_order_insert: false,
      backend_ledger_insert: true,
      client_profile_select: true,
      client_profile_insert: false,
      client_profile_update: false,
      client_profile_role_write: false,
      client_product_select: false,
      backend_stock_update: true,
      service_role_legacy_stock: false,
      service_role_ledger: false,
      rpc_authenticated: false,
      rpc_anon: false,
      legacy_rpc_fail_closed: true,
      anon_trigger_helpers_execute: false,
      service_role_trigger_helpers_execute: false,
      forced_rls: true,
    });
    await expect(
      client.$queryRaw`SELECT count(*) FROM public.stock_ledger`,
    ).rejects.toThrow();
    await expect(
      client.$queryRaw`SELECT public.confirm_outbound_order(${randomUUID()}::uuid)`,
    ).rejects.toThrow();
  });

  it('denies direct client order reads even when JWT claims say ADMIN', async () => {
    const rlsActor = randomUUID();
    const rlsOther = randomUUID();
    await admin.$executeRaw`
      INSERT INTO auth.users (id) VALUES (${rlsActor}::uuid), (${rlsOther}::uuid)
      ON CONFLICT (id) DO NOTHING
    `;
    await admin.warehouseOrder.createMany({
      data: [
        {
          orderCode: `P33-RLS-${randomUUID().slice(0, 8)}`,
          type: 'OUTBOUND',
          status: 'CONFIRMED',
          createdBy: rlsActor,
        },
        {
          orderCode: `P33-RLS-${randomUUID().slice(0, 8)}`,
          type: 'OUTBOUND',
          status: 'CONFIRMED',
          createdBy: rlsOther,
        },
      ],
    });
    class RlsProbeRollback extends Error {
      constructor(readonly visibleOrders: number) {
        super('Roll back the temporary local RLS probe grant.');
      }
    }
    const visibleOrdersWithStaleAdminClaim = async () => {
      try {
        await admin.$transaction(async (tx) => {
          // Keep the final MVP ACL Nest-only. This transaction-local grant
          // makes the RLS predicate itself observable, then the sentinel error
          // rolls the temporary privilege back with the transaction.
          await tx.$executeRaw`GRANT SELECT ON public.warehouse_orders TO authenticated`;
          await tx.$executeRaw`SET LOCAL ROLE authenticated`;
          await tx.$executeRaw`
          SELECT set_config('request.jwt.claim.sub', ${rlsActor}, true)
        `;
          await tx.$executeRaw`
          SELECT set_config('request.jwt.claims', ${JSON.stringify({
            sub: rlsActor,
            role: 'authenticated',
            app_metadata: { wms_role: 'ADMIN' },
          })}, true)
        `;
          const rows = await tx.$queryRaw<Array<{ visible_orders: bigint }>>`
          SELECT count(*) AS visible_orders FROM public.warehouse_orders
        `;
          throw new RlsProbeRollback(Number(rows[0].visible_orders));
        });
      } catch (error) {
        if (error instanceof RlsProbeRollback) return error.visibleOrders;
        throw error;
      }
      throw new Error('The RLS probe transaction unexpectedly committed.');
    };
    expect(await visibleOrdersWithStaleAdminClaim()).toBe(0);
    await admin.trustedUserRole.update({
      where: { userId: rlsActor },
      data: {
        role: 'MANAGER',
        grantedBy: secondActorId,
        assignmentSource: 'ADMIN',
      },
    });
    expect(await visibleOrdersWithStaleAdminClaim()).toBe(0);
    await admin.trustedUserRole.delete({ where: { userId: rlsActor } });
    expect(await visibleOrdersWithStaleAdminClaim()).toBe(0);
    const finalClientGrant = await admin.$queryRaw<Array<{ allowed: boolean }>>`
      SELECT has_table_privilege('authenticated','public.warehouse_orders','SELECT') AS allowed
    `;
    expect(finalClientGrant[0].allowed).toBe(false);
  });

  it('enforces the reserved-within-on-hand CHECK on new inventory writes', async () => {
    const f = await fixture();
    await expect(
      admin.inventoryItem.create({
        data: {
          productId: f.product.id,
          locationId: f.location.id,
          quantityOnHand: 1,
          quantityReserved: 2,
          lotNumber: `P33-INVALID-${randomUUID().slice(0, 8)}`,
        },
      }),
    ).rejects.toThrow();
  });
});
