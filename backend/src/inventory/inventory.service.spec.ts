import { ConflictException, UnprocessableEntityException } from '@nestjs/common';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { InventoryCommandService } from '../inventory-contract/inventory-command.service.js';
import { InventoryService } from './inventory.service.js';

describe('InventoryService movement routing', () => {
  let service: InventoryService;
  let prisma: { inventoryItem: { findMany: ReturnType<typeof vi.fn>; create: ReturnType<typeof vi.fn>; update: ReturnType<typeof vi.fn> } };
  let movements: { receive: ReturnType<typeof vi.fn>; ship: ReturnType<typeof vi.fn> };

  beforeEach(() => {
    prisma = { inventoryItem: { findMany: vi.fn(), create: vi.fn(), update: vi.fn() } };
    movements = { receive: vi.fn(), ship: vi.fn() };
    service = new InventoryService(prisma as never, movements as unknown as InventoryCommandService);
  });

  it('routes receive and ship through the shared movement/idempotency contract', async () => {
    const dto = {
      productId: '550e8400-e29b-41d4-a716-446655440001',
      locationId: '660e8400-e29b-41d4-a716-446655440001',
      quantity: 3,
      idempotencyKey: 'movement-key',
    };
    const result = { kind: 'applied' as const, inventoryItemId: 'aa0e8400-e29b-41d4-a716-446655440001', balance: 8 };
    movements.receive.mockResolvedValue(result);
    movements.ship.mockResolvedValue(result);

    await expect(service.receive(dto, 'verified-token')).resolves.toEqual(result);
    await expect(service.ship(dto, 'verified-token')).resolves.toEqual(result);
    expect(movements.receive).toHaveBeenCalledWith('verified-token', dto);
    expect(movements.ship).toHaveBeenCalledWith('verified-token', dto);
    expect(prisma.inventoryItem.create).not.toHaveBeenCalled();
    expect(prisma.inventoryItem.update).not.toHaveBeenCalled();
  });

  it('maps reused idempotency keys to conflict and inventory limits to 422', async () => {
    movements.receive.mockResolvedValue({ kind: 'conflict' });
    await expect(service.receive({} as never, 'token')).rejects.toBeInstanceOf(ConflictException);
    movements.ship.mockRejectedValue(new Error('Movement would over-reserve inventory'));
    await expect(service.ship({} as never, 'token')).rejects.toBeInstanceOf(UnprocessableEntityException);
  });

  it('retains the read-only stock lookup', async () => {
    prisma.inventoryItem.findMany.mockResolvedValue([]);
    await expect(service.getStock({})).resolves.toEqual([]);
    expect(prisma.inventoryItem.findMany).toHaveBeenCalledOnce();
  });
});
