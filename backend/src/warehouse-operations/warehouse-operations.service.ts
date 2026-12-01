import {
  ConflictException,
  Injectable,
  NotFoundException,
  UnprocessableEntityException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service.js';
import {
  decideClaim,
  requestFingerprint,
} from '../inventory-contract/inventory-command.contract.js';
import { PrismaInventoryTransactionPort } from '../inventory-contract/prisma-inventory-transaction.adapter.js';
import {
  CountInventoryDto,
  LedgerQueryDto,
} from './warehouse-operations.dto.js';

export function countDelta(
  current: number,
  reserved: number,
  expected: number,
  counted: number,
) {
  if (current !== expected)
    throw new ConflictException('Stock changed; reload before counting.');
  if (
    !Number.isInteger(counted) ||
    counted < reserved ||
    counted < 0 ||
    counted > 2147483647
  )
    throw new UnprocessableEntityException(
      'Count cannot be negative, below reservations or outside int4.',
    );
  return counted - current;
}

@Injectable()
export class WarehouseOperationsService {
  constructor(private readonly prisma: PrismaService) {}

  async count(dto: CountInventoryDto, actorId: string) {
    if (!dto.reason.trim())
      throw new UnprocessableEntityException('A count reason is required.');
    return this.prisma
      .$transaction(
        async (tx) => {
          await tx.$executeRaw`SET LOCAL lock_timeout='3s'`;
          const port = new PrismaInventoryTransactionPort(tx);
          const now = new Date();
          const path = '/warehouse/counts';
          const hash = requestFingerprint('POST', path, {
            inventoryItemId: dto.inventoryItemId,
            expectedOnHand: dto.expectedOnHand,
            countedQuantity: dto.countedQuantity,
            reason: dto.reason.trim(),
          });
          const existing = await port.claimOrLock({
            scopeId: actorId,
            key: dto.idempotencyKey,
            method: 'POST',
            path,
            hash,
            now,
            expiresAt: new Date(now.getTime() + 86400000),
          });
          const decision = decideClaim(
            existing,
            { method: 'POST', path, hash },
            now,
          );
          if (decision.kind === 'replay') return decision.response;
          if (decision.kind !== 'claimed')
            throw new ConflictException('Idempotency key conflict or expired.');
          const rows = await tx.$queryRaw<
            Array<{
              id: string;
              product_id: string;
              location_id: string;
              quantity_on_hand: number;
              quantity_reserved: number;
            }>
          >`
        SELECT id,product_id,location_id,quantity_on_hand,quantity_reserved FROM public.inventory_items
        WHERE id=${dto.inventoryItemId}::uuid FOR UPDATE`;
          if (!rows[0])
            throw new NotFoundException('Inventory item not found.');
          const item = rows[0];
          const delta = countDelta(
            item.quantity_on_hand,
            item.quantity_reserved,
            dto.expectedOnHand,
            dto.countedQuantity,
          );
          if (delta !== 0) {
            await tx.inventoryItem.update({
              where: { id: item.id },
              data: { quantityOnHand: dto.countedQuantity },
            });
            await tx.stockLedger.create({
              data: {
                inventoryItemId: item.id,
                productId: item.product_id,
                locationId: item.location_id,
                transactionType: 'ADJUSTMENT',
                delta,
                balance: dto.countedQuantity,
                createdBy: actorId,
                note: `STOCKTAKE: ${dto.reason.trim()}`,
              },
            });
          }
          const result = {
            inventoryItemId: item.id,
            previousQuantity: item.quantity_on_hand,
            countedQuantity: dto.countedQuantity,
            delta,
            reason: dto.reason.trim(),
          };
          await port.completeClaim({
            scopeId: actorId,
            key: dto.idempotencyKey,
            statusCode: 200,
            response: result,
          });
          return result;
        },
        { isolationLevel: 'Serializable', timeout: 10000 },
      )
      .catch((error: unknown) => {
        if (
          error instanceof Prisma.PrismaClientKnownRequestError &&
          error.code === 'P2034'
        )
          throw new ConflictException(
            'Concurrent stock update; retry with the same idempotency key.',
          );
        throw error;
      });
  }

  ledger(query: LedgerQueryDto) {
    return this.prisma.stockLedger.findMany({
      where: {
        inventoryItemId: query.inventoryItemId,
        productId: query.productId,
        orderId: query.orderId,
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: query.limit,
    });
  }

  async report() {
    const rows = await this.prisma.$queryRaw<
      Array<{
        productId: string;
        sku: string;
        productName: string;
        category: string;
        minSafetyStock: number;
        totalOnHand: bigint;
        totalReserved: bigint;
        locationLabel: string;
      }>
    >`
      SELECT p.id AS "productId",p.sku,p.name AS "productName",p.unit AS category,
        p.min_safety_stock AS "minSafetyStock",coalesce(sum(i.quantity_on_hand),0)::bigint AS "totalOnHand",
        coalesce(sum(i.quantity_reserved),0)::bigint AS "totalReserved",
        coalesce(string_agg(DISTINCT l.location_barcode,', ' ORDER BY l.location_barcode),'N/A') AS "locationLabel"
      FROM public.products p LEFT JOIN public.inventory_items i ON i.product_id=p.id
      LEFT JOIN public.locations l ON l.id=i.location_id
      GROUP BY p.id,p.sku,p.name,p.unit,p.min_safety_stock ORDER BY p.name,p.id`;
    return rows.map((row) => ({
      ...row,
      totalOnHand: Number(row.totalOnHand),
      totalReserved: Number(row.totalReserved),
    }));
  }

  async dashboard() {
    const rows = await this.report();
    return {
      totalProducts: rows.length,
      totalStockQuantity: rows.reduce((sum, r) => sum + r.totalOnHand, 0),
      totalReserved: rows.reduce((sum, r) => sum + r.totalReserved, 0),
      outOfStockCount: rows.filter((r) => r.totalOnHand - r.totalReserved <= 0)
        .length,
      lowStockCount: rows.filter(
        (r) =>
          r.totalOnHand - r.totalReserved > 0 &&
          r.totalOnHand - r.totalReserved < r.minSafetyStock,
      ).length,
    };
  }
}
