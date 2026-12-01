import { Prisma } from '@prisma/client';
import type { PrismaService } from '../prisma/prisma.service.js';
import {
  isRetryableTransactionError,
  PrismaInventoryTransactionPort,
} from './prisma-inventory-transaction.adapter.js';
import type {
  ConfirmationLine,
  ConfirmationType,
  LockedOrder,
  MatchedInventory,
  OrderConfirmationPort,
  OrderConfirmationRunner,
} from './order-confirmation.service.js';

class PrismaOrderConfirmationPort
  extends PrismaInventoryTransactionPort
  implements OrderConfirmationPort
{
  async lockOrder(id: string): Promise<LockedOrder> {
    const rows = await this.tx.$queryRaw<LockedOrder[]>`
      SELECT id, type, status, created_by AS "createdBy"
      FROM public.warehouse_orders WHERE id = ${id}::uuid FOR UPDATE
    `;
    if (rows.length !== 1) throw new Error('Order not found');
    return rows[0];
  }

  async loadLines(orderId: string): Promise<ConfirmationLine[]> {
    return this.tx.$queryRaw<ConfirmationLine[]>`
      SELECT id, product_id AS "productId", location_id AS "locationId",
             lot_number AS "lotNumber", expiry_date AS "expiryDate",
             expected_quantity AS "expectedQuantity", actual_quantity AS "actualQuantity"
      FROM public.warehouse_order_items WHERE order_id = ${orderId}::uuid
      ORDER BY id FOR UPDATE
    `;
  }

  async updateActualQuantity(
    orderId: string,
    lineId: string,
    quantity: number,
  ): Promise<void> {
    const result = await this.tx.warehouseOrderItem.updateMany({
      where: { id: lineId, orderId, order: { status: 'CONFIRMED' } },
      data: { actualQuantity: quantity },
    });
    if (result.count !== 1) throw new Error('Order line state changed');
  }

  async createInboundInventory(input: { productId: string; locationId: string;
    lotNumber: string | null; expiryDate: Date | null }): Promise<MatchedInventory> {
    const rows = await this.tx.$queryRaw<MatchedInventory[]>`
      INSERT INTO public.inventory_items(product_id,location_id,lot_number,expiry_date)
      VALUES (${input.productId}::uuid,${input.locationId}::uuid,${input.lotNumber},${input.expiryDate})
      RETURNING id,product_id AS "productId",location_id AS "locationId",lot_number AS "lotNumber",
        expiry_date AS "expiryDate",quantity_on_hand AS "quantityOnHand",quantity_reserved AS "quantityReserved"`;
    if (rows.length !== 1) throw new Error('Inventory creation failed');
    return rows[0];
  }

  async lockInventoryByIdentity(
    productId: string,
    locationId: string,
    lotNumber: string | null,
  ): Promise<MatchedInventory[]> {
    await this.tx.$queryRaw`SELECT pg_advisory_xact_lock(hashtextextended(
      ${`${productId}:${locationId}`}, 0))::text`;
    return this.tx.$queryRaw<MatchedInventory[]>`
      SELECT id, product_id AS "productId", location_id AS "locationId",
             lot_number AS "lotNumber", expiry_date AS "expiryDate",
             quantity_on_hand AS "quantityOnHand", quantity_reserved AS "quantityReserved"
      FROM public.inventory_items
      WHERE product_id = ${productId}::uuid AND location_id = ${locationId}::uuid
        AND lot_number IS NOT DISTINCT FROM ${lotNumber}
      ORDER BY id FOR UPDATE
    `;
  }

  async lockReservation(lineId: string): Promise<{
    inventoryItemId: string;
    quantity: number;
    status: string;
  } | null> {
    const rows = await this.tx.$queryRaw<Array<{
      inventoryItemId: string;
      quantity: number;
      status: string;
    }>>`
      SELECT inventory_item_id AS "inventoryItemId", quantity, status
      FROM public.order_inventory_reservations
      WHERE order_item_id = ${lineId}::uuid
      FOR UPDATE
    `;
    return rows[0] ?? null;
  }

  async updateReserved(itemId: string, quantity: number): Promise<void> {
    const result = await this.tx.inventoryItem.updateMany({
      where: { id: itemId },
      data: { quantityReserved: quantity },
    });
    if (result.count !== 1) throw new Error('Reservation balance update count changed');
  }

  async markReservation(lineId: string, status: 'CONSUMED'): Promise<void> {
    const result = await this.tx.orderInventoryReservation.updateMany({
      where: { orderItemId: lineId, status: 'ACTIVE' },
      data: { status },
    });
    if (result.count !== 1) throw new Error('Reservation state changed');
  }

  async appendAdminOverrideAudit(input: {
    orderId: string;
    actorId: string;
    reason: string;
  }): Promise<void> {
    await this.tx.orderAdminOverrideAudit.create({
      data: {
        orderId: input.orderId,
        actorId: input.actorId,
        action: 'COMPLETE',
        reason: input.reason,
      },
    });
  }

  async completeOrder(
    id: string,
    type: ConfirmationType,
    actorId: string,
    completedAt: Date,
  ): Promise<void> {
    const result = await this.tx.warehouseOrder.updateMany({
      where: { id, type, status: 'CONFIRMED' },
      data: { status: 'COMPLETED', completedBy: actorId, completedAt },
    });
    if (result.count !== 1) throw new Error('Order state changed');
  }
}

// Registered through OrdersModule; requires compatible deployed tables and DB role.
export class PrismaOrderConfirmationAdapter implements OrderConfirmationRunner {
  constructor(
    private readonly prisma: PrismaService,
    private readonly sleep: (ms: number) => Promise<void> = (ms) =>
      new Promise((resolve) => setTimeout(resolve, ms)),
  ) {}

  async transaction<T>(
    work: (tx: OrderConfirmationPort) => Promise<T>,
  ): Promise<T> {
    for (let attempt = 1; attempt <= 3; attempt++) {
      try {
        return await this.prisma.$transaction(
          async (tx) => {
            await tx.$queryRaw`SELECT set_config('lock_timeout', '3s', true)`;
            return work(new PrismaOrderConfirmationPort(tx));
          },
          {
            maxWait: 2_000,
            timeout: 10_000,
            isolationLevel: Prisma.TransactionIsolationLevel.Serializable,
          },
        );
      } catch (error) {
        if (attempt === 3 || !isRetryableTransactionError(error)) throw error;
        await this.sleep(25 * attempt);
      }
    }
    throw new Error('Unreachable transaction retry state');
  }
}
