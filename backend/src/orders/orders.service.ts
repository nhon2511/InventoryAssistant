import {
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service.js';
import { OrderTypeEnum, type OrderQueryDto } from './dto/order-query.dto.js';
import type { CreateOrderDraftDto } from './dto/create-order-draft.dto.js';
import { PrismaInventoryTransactionPort, isRetryableTransactionError } from '../inventory-contract/prisma-inventory-transaction.adapter.js';
import { decideClaim, requestFingerprint, type JsonValue } from '../inventory-contract/inventory-command.contract.js';
import { expandFefoLines, expiredLot, warehouseDate, type FefoStock } from '../inventory-contract/fefo-allocation.js';

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class OrdersService {
  constructor(private readonly prisma: PrismaService) {}

  async findAll(query: OrderQueryDto, actorId?: string, role?: string) {
    const where: Prisma.WarehouseOrderWhereInput = {};

    if (query.type) {
      where.type = query.type;
    }
    if (query.status) {
      where.status = query.status;
    }
    if (role === 'STAFF') where.createdBy = actorId;
    else if (query.createdBy) where.createdBy = query.createdBy;
    if (query.search) {
      where.OR = [
        { orderCode: { contains: query.search, mode: 'insensitive' } },
        { note: { contains: query.search, mode: 'insensitive' } },
      ];
    }

    return this.prisma.warehouseOrder.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      include: {
        items: { include: { product: true, location: true } },
        _count: {
          select: { items: true },
        },
      },
    });
  }

  async findById(id: string, actorId?: string, role?: string) {
    const where = UUID_RE.test(id) ? { id } : { orderCode: id };

    const order = await this.prisma.warehouseOrder.findUnique({
      where,
      include: {
        items: {
          include: {
            product: {
              select: {
                id: true,
                name: true,
                sku: true,
                barcode: true,
                unit: true,
              },
            },
            location: {
              select: {
                id: true,
                locationBarcode: true,
                zoneCode: true,
                aisleCode: true,
                rackCode: true,
                binCode: true,
              },
            },
          },
        },
      },
    });

    if (!order || (role === 'STAFF' && order.createdBy !== actorId)) {
      throw new NotFoundException(`Order not found: ${id}`);
    }

    return order;
  }

  async createDraft(dto: CreateOrderDraftDto, actorId: string | null) {
    if (!actorId) throw new ConflictException('Verified actor required');
    const usesFefo = dto.items.some(item => item.allocationMode === 'FEFO');
    if (usesFefo && dto.type !== OrderTypeEnum.OUTBOUND)
      throw new ConflictException('FEFO is only available for outbound requests');
    const existing = await this.prisma.warehouseOrder.findUnique({
      where: { id: dto.requestId },
      include: { items: true },
    });
    if (existing) return this.replayDraft(dto, actorId);
    try {
      return await this.prisma.$transaction(async (tx) => {
        // 1. Verify that all products exist
        const productIds = [...new Set(dto.items.map((i) => i.productId))];
        const products = await tx.product.findMany({
          where: { id: { in: productIds } },
          select: { id: true },
        });
        const existingProductIds = new Set(products.map((p) => p.id));
        for (const pid of productIds) {
          if (!existingProductIds.has(pid)) {
            throw new NotFoundException(`Product not found: ${pid}`);
          }
        }

        // 2. Verify that all specified locations exist
        const locationIds = [
          ...new Set(
            dto.items
              .map((i) => i.locationId)
              .filter((lid): lid is string => Boolean(lid)),
          ),
        ];
        if (locationIds.length > 0) {
          const locations = await tx.location.findMany({
            where: { id: { in: locationIds } },
            select: { id: true },
          });
          const existingLocationIds = new Set(locations.map((l) => l.id));
          for (const lid of locationIds) {
            if (!existingLocationIds.has(lid)) {
              throw new NotFoundException(`Location not found: ${lid}`);
            }
          }
        }

        const allocatedItems = usesFefo ? await this.expandFefoDraft(tx, dto) : dto.items;
        // 3. Generate standard orderCode: INB-YYYYMM-XXXX or OUTB-YYYYMM-XXXX
        const now = new Date();
        const prefix = `${dto.type === OrderTypeEnum.INBOUND ? 'INB' : 'OUTB'}-${now.getFullYear()}${String(now.getMonth() + 1).padStart(2, '0')}`;
        // Different FEFO stock pools can draft concurrently. Serialize the shared
        // monthly number before reading it so distinct requests cannot collide.
        await tx.$queryRaw`SELECT pg_advisory_xact_lock(hashtextextended(${`warehouse-order-code:${prefix}`},0))::text`;
        const lastOrder = await tx.warehouseOrder.findFirst({
          where: { orderCode: { startsWith: prefix } },
          orderBy: { orderCode: 'desc' },
          select: { orderCode: true },
        });

        let nextSeq = 1;
        if (lastOrder) {
          const parts = lastOrder.orderCode.split('-');
          const lastSeq = parseInt(parts[parts.length - 1], 10);
          if (!isNaN(lastSeq)) {
            nextSeq = lastSeq + 1;
          }
        }
        const orderCode = `${prefix}-${String(nextSeq).padStart(4, '0')}`;

        // 4. Create the draft order and its line items atomically
        const order = await tx.warehouseOrder.create({
          data: {
            id: dto.requestId,
            orderCode,
            type: dto.type,
            status: 'PENDING',
            createdBy: actorId,
            note: dto.note ?? null,
            items: {
              create: allocatedItems.map((item) => ({
                productId: item.productId,
                locationId: item.locationId ?? null,
                expectedQuantity: item.expectedQuantity,
                actualQuantity: 0,
                lotNumber: item.lotNumber ?? null,
                expiryDate: item.expiryDate ? new Date(item.expiryDate) : null,
              })),
            },
          },
          include: {
            items: {
              include: {
                product: {
                  select: {
                    id: true,
                    name: true,
                    sku: true,
                    barcode: true,
                    unit: true,
                  },
                },
                location: {
                  select: {
                    id: true,
                    locationBarcode: true,
                    zoneCode: true,
                    aisleCode: true,
                    rackCode: true,
                    binCode: true,
                  },
                },
              },
            },
          },
        });
        if (usesFefo) {
          await tx.idempotencyKey.create({ data: {
            scopeId: actorId, key: `fefo-draft:${dto.requestId}`, httpMethod: 'POST', requestPath: '/orders/draft/fefo',
            requestHash: this.draftHash(dto), processingStatus: 'completed', statusCode: 201,
            response: { orderId: order.id }, expiresAt: new Date(Date.now() + 86400000),
          } });
        }
        return order;
      });
    } catch (error) {
      if (
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === 'P2002'
      ) {
        const sameRequest = await this.prisma.warehouseOrder.findUnique({
          where: { id: dto.requestId },
        });
        if (sameRequest) return this.replayDraft(dto, actorId);
      }
      throw error;
    }
  }

  private async replayDraft(dto: CreateOrderDraftDto, actorId: string) {
    const order = await this.findById(dto.requestId);
    const allocationClaim = await this.prisma.idempotencyKey.findUnique({
      where: { scopeId_key: { scopeId: actorId, key: `fefo-draft:${dto.requestId}` } },
    });
    if (allocationClaim || dto.items.some(item => item.allocationMode === 'FEFO')) {
      if (!allocationClaim || order.createdBy !== actorId || allocationClaim.requestHash !== this.draftHash(dto))
        throw new ConflictException('Request ID already used for a different draft');
      return order;
    }
    const normalize = (
      items: Array<{
        productId: string;
        locationId?: string | null;
        expectedQuantity: number;
        lotNumber?: string | null;
        expiryDate?: Date | string | null;
      }>,
    ) =>
      items
        .map((item) =>
          JSON.stringify([
            item.productId,
            item.locationId ?? null,
            item.expectedQuantity,
            item.lotNumber ?? null,
            item.expiryDate
              ? new Date(item.expiryDate).toISOString().slice(0, 10)
              : null,
          ]),
        )
        .sort();
    if (
      order.createdBy !== actorId ||
      order.type !== dto.type ||
      (order.note ?? null) !== (dto.note ?? null) ||
      JSON.stringify(normalize(order.items)) !==
        JSON.stringify(normalize(dto.items))
    ) {
      throw new ConflictException(
        'Request ID already used for a different draft',
      );
    }
    return order;
  }

  private draftHash(dto: CreateOrderDraftDto): string {
    return requestFingerprint('POST', '/orders/draft/fefo', {
      type: dto.type, note: dto.note ?? null,
      items: dto.items.map(item => JSON.stringify([item.productId,item.locationId ?? null,
        item.expectedQuantity,item.allocationMode ?? 'MANUAL',item.lotNumber ?? null,
        item.expiryDate ? new Date(item.expiryDate).toISOString().slice(0,10) : null])).sort(),
    });
  }

  private async expandFefoDraft(tx: Prisma.TransactionClient, dto: CreateOrderDraftDto) {
    const pairs = [...new Map(dto.items.filter(item => item.allocationMode === 'FEFO')
      .map(item => [`${item.productId}:${item.locationId}`, item] as const)).entries()]
      .sort(([a],[b]) => a < b ? -1 : a > b ? 1 : 0);
    const stocks: FefoStock[] = [];
    for (const [, item] of pairs) {
      if (!item.locationId) throw new ConflictException('FEFO requires a warehouse location');
      // Same advisory key as movements/confirmation; no SKIP LOCKED, which could
      // otherwise choose a later LOT merely because an earlier LOT is locked.
      await tx.$queryRaw`SELECT pg_advisory_xact_lock(hashtextextended(${`${item.productId}:${item.locationId}`},0))::text`;
      stocks.push(...await tx.$queryRaw<FefoStock[]>`
        SELECT id,product_id AS "productId",location_id AS "locationId",lot_number AS "lotNumber",
          expiry_date AS "expiryDate",quantity_on_hand AS "quantityOnHand",quantity_reserved AS "quantityReserved"
        FROM public.inventory_items WHERE product_id=${item.productId}::uuid AND location_id=${item.locationId}::uuid
        ORDER BY id FOR UPDATE`);
    }
    try { return expandFefoLines(dto.items,stocks,warehouseDate(new Date())); }
    catch (error) { throw new ConflictException(error instanceof Error ? error.message : 'FEFO allocation failed'); }
  }

  async reviewOrder(id: string, approve: boolean, actorId: string, idempotencyKey: string) {
    const orderId = await this.runIdempotentTransition(
      id, actorId, idempotencyKey, 'review', { approve },
      async (tx, order) => {
        if (order.status !== 'PENDING') {
          throw new ConflictException('Only PENDING orders can be reviewed.');
        }
        if (approve && order.type === 'OUTBOUND') {
          const lines = await tx.$queryRaw<Array<{
            id: string; productId: string; locationId: string | null;
            lotNumber: string | null; expiryDate: Date | null; quantity: number;
          }>>`
            SELECT id, product_id AS "productId", location_id AS "locationId",
                   lot_number AS "lotNumber", expiry_date AS "expiryDate",
                   expected_quantity AS quantity
            FROM public.warehouse_order_items WHERE order_id=${order.id}::uuid
            ORDER BY product_id, location_id, lot_number, id FOR UPDATE
          `;
          if (!lines.length) throw new ConflictException('Order has no lines.');
          for (const line of lines) {
            if (!line.locationId || line.quantity < 1) {
              throw new ConflictException('Outbound line is missing location or quantity.');
            }
            const inventory = await tx.$queryRaw<Array<{
              id: string; quantityOnHand: number; quantityReserved: number;
              expiryDate: Date | null;
            }>>`
              SELECT id, quantity_on_hand AS "quantityOnHand",
                     quantity_reserved AS "quantityReserved", expiry_date AS "expiryDate"
              FROM public.inventory_items
              WHERE product_id=${line.productId}::uuid AND location_id=${line.locationId}::uuid
                AND lot_number IS NOT DISTINCT FROM ${line.lotNumber}
              ORDER BY id FOR UPDATE
            `;
            if (inventory.length !== 1 ||
                inventory[0].expiryDate?.toISOString().slice(0, 10) !==
                  line.expiryDate?.toISOString().slice(0, 10)) {
              throw new ConflictException('Inventory identity is missing or ambiguous.');
            }
            const item = inventory[0];
            if (expiredLot(item.expiryDate,warehouseDate(new Date())))
              throw new ConflictException('Expired LOT cannot be reserved');
            const nextReserved = item.quantityReserved + line.quantity;
            if (nextReserved > item.quantityOnHand || nextReserved > 2147483647) {
              throw new ConflictException('Insufficient available stock to reserve order.');
            }
            await tx.inventoryItem.update({
              where: { id: item.id }, data: { quantityReserved: nextReserved },
            });
            await tx.orderInventoryReservation.create({ data: {
              orderItemId: line.id, inventoryItemId: item.id, quantity: line.quantity,
            } });
          }
          const reservationCheck = await tx.$queryRaw<Array<{ valid: boolean }>>`
            SELECT NOT EXISTS (
              SELECT 1 FROM public.warehouse_order_items i
              LEFT JOIN public.order_inventory_reservations r ON r.order_item_id=i.id
              WHERE i.order_id=${order.id}::uuid
                AND (r.status IS DISTINCT FROM 'ACTIVE' OR r.quantity IS DISTINCT FROM i.expected_quantity)
            ) AS valid
          `;
          if (!reservationCheck[0]?.valid) {
            throw new ConflictException('Outbound reservations failed consistency validation.');
          }
        }
        const changed = await tx.warehouseOrder.updateMany({
          where: { id: order.id, status: 'PENDING' },
          data: {
            status: approve ? 'CONFIRMED' : 'CANCELLED',
            approvedBy: approve ? actorId : null,
            approvedAt: approve ? new Date() : null,
          },
        });
        if (changed.count !== 1) throw new ConflictException('Order state changed.');
      },
    );
    return this.findById(orderId);
  }

  async cancelConfirmed(id: string, actorId: string, idempotencyKey: string) {
    const orderId = await this.runIdempotentTransition(
      id, actorId, idempotencyKey, 'cancel', {},
      async (tx, order) => {
        if (order.type !== 'OUTBOUND' || order.status !== 'CONFIRMED') {
          throw new ConflictException('Only CONFIRMED outbound orders can be cancelled.');
        }
        const reservations = await tx.$queryRaw<Array<{
          orderItemId: string; inventoryItemId: string; quantity: number; status: string;
        }>>`
          SELECT r.order_item_id AS "orderItemId", r.inventory_item_id AS "inventoryItemId",
                 r.quantity, r.status
          FROM public.order_inventory_reservations r
          JOIN public.warehouse_order_items i ON i.id=r.order_item_id
          WHERE i.order_id=${order.id}::uuid ORDER BY r.inventory_item_id, r.order_item_id FOR UPDATE
        `;
        const lines = await tx.warehouseOrderItem.count({ where: { orderId: order.id } });
        if (lines === 0 || reservations.length !== lines ||
            reservations.some((r) => r.status !== 'ACTIVE')) {
          throw new ConflictException('Active reservations are incomplete.');
        }
        for (const reservation of reservations) {
          const result = await tx.inventoryItem.updateMany({
            where: { id: reservation.inventoryItemId, quantityReserved: { gte: reservation.quantity } },
            data: { quantityReserved: { decrement: reservation.quantity } },
          });
          if (result.count !== 1) throw new ConflictException('Reservation balance changed.');
          await tx.orderInventoryReservation.update({
            where: { orderItemId: reservation.orderItemId }, data: { status: 'RELEASED' },
          });
        }
        const changed = await tx.warehouseOrder.updateMany({
          where: { id: order.id, status: 'CONFIRMED' }, data: { status: 'CANCELLED' },
        });
        if (changed.count !== 1) throw new ConflictException('Order state changed.');
      },
    );
    return this.findById(orderId);
  }

  private async runIdempotentTransition(
    identifier: string,
    actorId: string,
    key: string,
    action: 'review' | 'cancel',
    body: JsonValue,
    operation: (
      tx: Prisma.TransactionClient,
      order: { id: string; type: string; status: string },
    ) => Promise<void>,
  ): Promise<string> {
    if (!key || key.length > 200) throw new ConflictException('Invalid idempotency key.');
    const path = `/backend/orders/${identifier}/${action}`;
    const hash = requestFingerprint('POST', path, { body, identifier, action });
    return this.prisma.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT set_config('lock_timeout', '3s', true)`;
      const idempotency = new PrismaInventoryTransactionPort(tx);
      const now = new Date();
      const existing = await idempotency.claimOrLock({
        scopeId: actorId, key, method: 'POST', path, hash, now,
        expiresAt: new Date(now.getTime() + 24 * 60 * 60 * 1000),
      });
      const decision = decideClaim(existing, { method: 'POST', path, hash }, now);
      if (decision.kind === 'conflict' || decision.kind === 'expired' || decision.kind === 'in_progress') {
        throw new ConflictException(`Idempotency ${decision.kind}.`);
      }
      if (decision.kind === 'replay') {
        const response = decision.response;
        if (!response || typeof response !== 'object' || Array.isArray(response) ||
            typeof response.orderId !== 'string') throw new ConflictException('Invalid idempotency response.');
        return response.orderId;
      }
      const rows = UUID_RE.test(identifier)
        ? await tx.$queryRaw<Array<{ id: string; type: string; status: string }>>`
            SELECT id, type, status FROM public.warehouse_orders WHERE id=${identifier}::uuid FOR UPDATE`
        : await tx.$queryRaw<Array<{ id: string; type: string; status: string }>>`
            SELECT id, type, status FROM public.warehouse_orders WHERE order_code=${identifier} FOR UPDATE`;
      if (rows.length !== 1) throw new NotFoundException(`Order not found: ${identifier}`);
      const order = rows[0];
      await operation(tx, order);
      await idempotency.completeClaim({
        scopeId: actorId, key, statusCode: 200,
        response: { orderId: order.id, action } as JsonValue,
      });
      return order.id;
    }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable, maxWait: 2000, timeout: 10000 }).catch((error: unknown) => {
      if (isRetryableTransactionError(error))
        throw new ConflictException('Concurrent order state changed; retry with the same idempotency key');
      throw error;
    });
  }
}
