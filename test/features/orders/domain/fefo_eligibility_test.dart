import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/orders/domain/usecases/order_workspace_usecase.dart';

void main() {
  InventoryItem lot(DateTime? expiry) => InventoryItem(
    id: 'stock',
    productId: 'p',
    locationId: 'l',
    quantityOnHand: 10,
    quantityReserved: 3,
    expiryDate: expiry,
  );
  test('expiry uses warehouse midnight, today remains eligible', () {
    final expiry = DateTime.utc(2026, 12, 2);
    expect(
      OrderWorkspaceUseCase.isLotEligible(
        lot(expiry),
        DateTime.utc(2026, 12, 2, 16, 59),
      ),
      isTrue,
    );
    expect(
      OrderWorkspaceUseCase.isLotEligible(
        lot(expiry),
        DateTime.utc(2026, 12, 2, 17),
      ),
      isFalse,
    );
  });
  test(
    'undated stock remains eligible and available excludes reservations',
    () {
      expect(
        OrderWorkspaceUseCase.isLotEligible(
          lot(null),
          DateTime.utc(2026, 12, 3),
        ),
        isTrue,
      );
      expect(lot(null).quantityAvailable, 7);
    },
  );
}
