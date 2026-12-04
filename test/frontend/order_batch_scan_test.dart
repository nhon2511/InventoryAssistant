import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wms/core/di/auth_providers.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/features/inbound/domain/entities/warehouse_order.dart';
import 'package:smart_wms/features/inbound/presentation/widgets/batch_scan_screen.dart';
import 'package:smart_wms/features/orders/presentation/controllers/order_workspace_controller.dart';
import 'package:smart_wms/features/orders/presentation/widgets/order_form_screen.dart';

void main() {
  Future<void> openForm(
    WidgetTester tester,
    OrderType orderType, {
    List<WarehouseOrderItem> lines = const [],
  }) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = PreviewRepository();
    addTearDown(repository.dispose);
    await repository.signIn(email: 'admin@preview.local', password: 'test');
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              OrderFormScreen(type: orderType, initialItems: lines),
        ),
        GoRoute(
          path: '/batch-scan',
          builder: (context, state) => BatchScanScreen(
            onApply: state.extra == 'order-scan' ? context.pop : null,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
          inventoryRepositoryProvider.overrideWithValue(repository),
          orderWorkflowRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> record(WidgetTester tester, String code) async {
    await tester.enterText(find.byType(TextField), code);
    await tester.tap(find.text('Ghi nhận'));
    await tester.pumpAndSettle();
  }

  List<String> quantities(WidgetTester tester) => tester
      .widgetList<TextField>(find.byType(TextField))
      .where((field) => field.decoration?.labelText == 'Số lượng *')
      .map((field) => field.controller!.text)
      .toList();

  for (final type in OrderType.values) {
    testWidgets('batch handoff fills the first empty ${type.name} line', (
      tester,
    ) async {
      await openForm(tester, type);
      await tester.tap(find.text('Quét mã'));
      await tester.pumpAndSettle();
      await record(tester, '893000000001');
      await record(tester, '893000000001');
      await record(tester, 'UNKNOWN');
      await tester.tap(find.text('Đưa mã vào phiếu'));
      await tester.pumpAndSettle();
      expect(find.text('Dòng 1'), findsOneWidget);
      expect(find.text('Dòng 2'), findsNothing);
      expect(find.textContaining('Găng tay bảo hộ'), findsWidgets);
      expect(quantities(tester), ['2']);
      expect(find.textContaining('Mã UNKNOWN không có'), findsOneWidget);

      await tester.tap(find.text('Quét mã'));
      await tester.pumpAndSettle();
      await record(tester, '893000000002');
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(quantities(tester), ['2']);
      expect(find.text('Dòng 2'), findsNothing);
    });
  }

  testWidgets('batch cannot silently add to one of two matching LOT lines', (
    tester,
  ) async {
    await openForm(
      tester,
      OrderType.inbound,
      lines: [
        for (final (id, count) in [('a', 3), ('b', 4)])
          WarehouseOrderItem(
            id: id,
            orderId: '',
            productId: 'p-1',
            expectedQuantity: count,
            actualQuantity: 0,
            lotNumber: 'LOT-$id',
          ),
      ],
    );
    await tester.tap(find.text('Quét mã'));
    await tester.pumpAndSettle();
    await record(tester, '893000000001');
    await tester.tap(find.text('Đưa mã vào phiếu'));
    await tester.pumpAndSettle();
    expect(quantities(tester), ['3', '4']);
    expect(find.textContaining('có nhiều dòng'), findsOneWidget);
  });
}
