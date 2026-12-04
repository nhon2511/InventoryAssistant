import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:smart_wms/core/di/stocktake_providers.dart';
import 'package:smart_wms/core/enums/order_status.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/core/utils/typedefs.dart';
import 'package:smart_wms/features/inbound/domain/entities/warehouse_order.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/inventory_workspace_controller.dart';
import 'package:smart_wms/features/orders/presentation/widgets/order_detail_screen.dart';
import 'package:smart_wms/features/stocktake/domain/stocktake_repository.dart';
import 'package:smart_wms/features/stocktake/presentation/stocktake_screen.dart';

import 'frontend_widgets_test.dart' show harness;

class _ChangingStock extends PreviewRepository implements StocktakeRepository {
  _ChangingStock() {
    stock.clear();
    update(30, 0);
    orders.add(
      const WarehouseOrder(
        id: 'reservation',
        orderCode: 'TEST-OUT',
        type: OrderType.outbound,
        status: OrderStatus.pending,
        createdBy: 'preview-staff',
        items: [
          WarehouseOrderItem(
            id: 'line',
            orderId: 'reservation',
            productId: 'p-1',
            locationId: 'l-1',
            expectedQuantity: 12,
            actualQuantity: 0,
          ),
        ],
      ),
    );
  }
  void update(int hand, int reserved) {
    stock
      ..clear()
      ..add(
        InventoryItem(
          id: 'stock',
          productId: 'p-1',
          locationId: 'l-1',
          quantityOnHand: hand,
          quantityReserved: reserved,
        ),
      );
  }

  @override
  FutureEither<List<InventoryItem>> getAllInventoryItems() async =>
      Right(List.of(stock));
  @override
  FutureEither<WarehouseOrder> review({
    required String orderId,
    required OrderStatus expectedStatus,
    required bool approve,
    required String reviewerId,
    required String idempotencyKey,
  }) async {
    final result = await super.review(
      orderId: orderId,
      expectedStatus: expectedStatus,
      approve: approve,
      reviewerId: reviewerId,
      idempotencyKey: idempotencyKey,
    );
    if (result.isRight()) update(30, 12);
    return result;
  }

  @override
  FutureVoid count(CountRequest request) async {
    update(request.countedQuantity, 0);
    return const Right(null);
  }

  @override
  FutureEither<List<LedgerEvent>> history(String id) async => const Right([]);
}

void main() {
  testWidgets(
    'review refreshes cached product reservations and order-form stock',
    (tester) async {
      final repository = _ChangingStock();
      addTearDown(repository.dispose);
      await repository.signIn(email: 'manager@preview.local', password: 'test');
      await tester.pumpWidget(
        harness(
          repository,
          const OrderDetailScreen(
            type: OrderType.outbound,
            orderId: 'reservation',
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(OrderDetailScreen)),
        listen: false,
      );
      expect(
        (await container.read(productStockProvider('p-1').future))
            .single
            .quantityReserved,
        0,
      );
      expect(
        (await container.read(stockSnapshotProvider.future))
            .single
            .quantityReserved,
        0,
      );
      await tester.ensureVisible(find.text('Duyệt'));
      await tester.tap(find.text('Duyệt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(
        (await container.read(productStockProvider('p-1').future))
            .single
            .quantityReserved,
        12,
      );
      expect(
        (await container.read(stockSnapshotProvider.future))
            .single
            .quantityReserved,
        12,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('count refreshes cached product balances and order-form stock', (
    tester,
  ) async {
    final repository = _ChangingStock();
    addTearDown(repository.dispose);
    await repository.signIn(email: 'manager@preview.local', password: 'test');
    final shell = harness(repository, const StocktakeScreen()) as ProviderScope;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...shell.overrides,
          stocktakeRepositoryProvider.overrideWithValue(repository),
        ],
        child: shell.child,
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StocktakeScreen)),
      listen: false,
    );
    expect(
      (await container.read(productStockProvider('p-1').future))
          .single
          .quantityOnHand,
      30,
    );
    expect(
      (await container.read(stockSnapshotProvider.future))
          .single
          .quantityOnHand,
      30,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Găng tay bảo hộ').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (w) =>
            w is TextField && w.decoration?.labelText == 'Số lượng đếm thực tế',
      ),
      '31',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Lý do kiểm kê',
      ),
      'Synthetic recount',
    );
    await tester.ensureVisible(find.text('Lưu kiểm kê'));
    await tester.tap(find.text('Lưu kiểm kê'));
    await tester.pumpAndSettle();
    expect(find.text('Đã lưu kiểm kê.'), findsOneWidget);
    expect(
      (await container.read(productStockProvider('p-1').future))
          .single
          .quantityOnHand,
      31,
    );
    expect(
      (await container.read(stockSnapshotProvider.future))
          .single
          .quantityOnHand,
      31,
    );
    expect(tester.takeException(), isNull);
  });
}
