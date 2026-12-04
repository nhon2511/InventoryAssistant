import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:smart_wms/core/enums/order_status.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/features/inbound/domain/entities/warehouse_order.dart';
import 'package:smart_wms/features/orders/presentation/widgets/order_detail_screen.dart';
import 'package:smart_wms/features/orders/presentation/widgets/order_list_screen.dart';
import 'package:smart_wms/features/reports/presentation/widgets/reports_screen.dart';

import 'frontend_widgets_test.dart' show harness;

void main() {
  final instant = DateTime.utc(2026, 12, 1, 23, 30);
  for (final screen in ['detail', 'list', 'reports']) {
    testWidgets('$screen displays UTC order timestamp in device local time', (
      tester,
    ) async {
      final repository = PreviewRepository();
      addTearDown(repository.dispose);
      await repository.signIn(email: 'admin@preview.local', password: 'test');
      repository.orders.clear();
      repository.orders.add(
        WarehouseOrder(
          id: 'local-time',
          orderCode: 'UTC-BOUNDARY',
          type: OrderType.inbound,
          status: OrderStatus.pending,
          createdAt: instant,
        ),
      );
      final widget = switch (screen) {
        'detail' => const OrderDetailScreen(
          type: OrderType.inbound,
          orderId: 'local-time',
        ),
        'list' => const OrderListScreen(type: OrderType.inbound),
        _ => const ReportsScreen(),
      };
      await tester.pumpWidget(harness(repository, widget));
      await tester.pumpAndSettle();
      final expected = DateFormat(
        screen == 'detail' ? 'dd/MM/yyyy HH:mm' : 'dd/MM/yyyy',
      ).format(instant.toLocal());
      if (screen == 'reports') {
        await tester.scrollUntilVisible(
          find.text('UTC-BOUNDARY'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final row = find.ancestor(
          of: find.text('UTC-BOUNDARY'),
          matching: find.byType(ListTile),
        );
        expect(
          find.descendant(of: row, matching: find.text(expected)),
          findsOneWidget,
        );
      } else {
        expect(find.textContaining(expected), findsWidgets);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
