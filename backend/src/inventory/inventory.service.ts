import {
  ConflictException,
  Injectable,
  NotFoundException,
  UnprocessableEntityException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import type { MovementResult } from '../inventory-contract/inventory-command.contract.js';
import { InventoryCommandService } from '../inventory-contract/inventory-command.service.js';
import { PrismaService } from '../prisma/prisma.service.js';
import type {
  InventoryStockQueryDto,
  ReceiveInventoryDto,
  ShipInventoryDto,
} from './dto/inventory-movement.dto.js';

@Injectable()
export class InventoryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly movements: InventoryCommandService,
  ) {}

  async receive(dto: ReceiveInventoryDto, token: string): Promise<MovementResult> {
    return this.executeMovement(() => this.movements.receive(token, dto));
  }

  async ship(dto: ShipInventoryDto, token: string): Promise<MovementResult> {
    return this.executeMovement(() => this.movements.ship(token, dto));
  }

  private async executeMovement(
    operation: () => Promise<MovementResult>,
  ): Promise<MovementResult> {
    try {
      const result = await operation();
      if (['conflict', 'expired', 'in_progress'].includes(result.kind)) {
        throw new ConflictException('Idempotency key cannot be replayed for this request');
      }
      return result;
    } catch (error) {
      if (!(error instanceof Error)) throw error;
      if (error.message === 'Inventory item not found') {
        throw new NotFoundException('Inventory item not found for product at specified location');
      }
      if (error.message === 'Product or location not found') {
        throw new NotFoundException('Product or location not found');
      }
      if (
        error.message.includes('ambiguous') ||
        error.message.includes('identity mismatch') ||
        error.message.includes('item/product/location mismatch')
      ) {
        throw new ConflictException('Inventory identity must be unique and match the request');
      }
      if (
        error.message.includes('Insufficient') ||
        error.message.includes('over-reserve') ||
        error.message.includes('outside PostgreSQL int4 range')
      ) {
        throw new UnprocessableEntityException('Inventory quantity is unavailable or outside the supported range');
      }
      throw error;
    }
  }

  async getStock(query: InventoryStockQueryDto) {
    const where: Prisma.InventoryItemWhereInput = {};
    if (query.productId) {
      where.productId = query.productId;
    }
    if (query.locationId) {
      where.locationId = query.locationId;
    }

    return this.prisma.inventoryItem.findMany({
      where,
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
      orderBy: { updatedAt: 'desc' },
    });
  }
}
