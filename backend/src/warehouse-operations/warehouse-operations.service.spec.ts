import {
  countDelta,
  WarehouseOperationsService,
} from './warehouse-operations.service.js';

describe('stocktake and reporting', () => {
  it('calculates count corrections and unchanged counts', () => {
    expect(countDelta(10, 2, 10, 7)).toBe(-3);
    expect(countDelta(10, 2, 10, 12)).toBe(2);
    expect(countDelta(10, 2, 10, 10)).toBe(0);
  });
  it('rejects stale stock snapshots', () => {
    expect(() => countDelta(11, 0, 10, 12)).toThrow('Stock changed');
  });
  it('protects reservations and integer range', () => {
    for (const count of [-1, 1, 2.5, 2147483648])
      expect(() => countDelta(10, 2, 10, count)).toThrow();
  });
  it('serializes report bigint quantities', async () => {
    const service = new WarehouseOperationsService({
      $queryRaw: vi
        .fn()
        .mockResolvedValue([
          { totalOnHand: 12n, totalReserved: 3n, minSafetyStock: 10 },
        ]),
    } as never);
    expect(await service.dashboard()).toEqual({
      totalProducts: 1,
      totalStockQuantity: 12,
      totalReserved: 3,
      outOfStockCount: 0,
      lowStockCount: 1,
    });
  });
});
