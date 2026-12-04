import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_wms/core/di/auth_providers.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/features/inbound/domain/entities/warehouse_order.dart';
import 'package:smart_wms/features/inbound/presentation/widgets/ocr_scan_screen.dart';
import 'package:smart_wms/features/orders/data/datasources/nest_order_datasource.dart';
import 'package:smart_wms/features/orders/data/repositories/nest_order_workflow_repository.dart';
import 'package:smart_wms/features/orders/presentation/controllers/order_workspace_controller.dart';
import 'package:smart_wms/features/orders/presentation/widgets/order_form_screen.dart';

void main() {
  testWidgets('reviewed OCR stays in the target line until explicit save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final catalog = PreviewRepository();
    addTearDown(catalog.dispose);
    await catalog.signIn(email: 'admin@preview.local', password: 'test');
    final writes = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/orders/draft');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      writes.add(body);
      return http.Response(
        jsonEncode({
          'success': true,
          'data': {
            'id': 'new-ocr-draft',
            'orderCode': 'INB-TEST',
            'type': body['type'],
            'status': 'PENDING',
            'items': [
              for (final item
                  in (body['items'] as List).cast<Map<String, dynamic>>())
                {
                  'id': item['productId'],
                  'orderId': 'new-ocr-draft',
                  ...item,
                  'actualQuantity': 0,
                },
            ],
          },
        }),
        201,
      );
    });
    addTearDown(client.close);
    final repository = NestOrderWorkflowRepository(
      NestOrderDataSource(
        NestApiClient(
          client,
          () => 'fixture',
          baseUrl: 'https://api.example.test',
        ),
      ),
    );

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => OrderFormScreen(
            type: OrderType.inbound,
            initialItems: [
              WarehouseOrderItem(
                id: 'first',
                orderId: '',
                productId: 'p-1',
                locationId: 'l-1',
                expectedQuantity: 4,
                actualQuantity: 0,
                lotNumber: 'ORIGINAL',
                expiryDate: DateTime.utc(2028),
              ),
              const WarehouseOrderItem(
                id: 'second',
                orderId: '',
                productId: 'p-2',
                locationId: 'l-2',
                expectedQuantity: 2,
                actualQuantity: 0,
                lotNumber: 'OTHER-LOT',
              ),
            ],
          ),
        ),
        GoRoute(
          path: '/ocr-scan',
          builder: (context, state) => OcrScanScreen(
            onApply: state.extra == 'inbound-line' ? context.pop : null,
          ),
        ),
        GoRoute(
          path: '/inbound/:id',
          builder: (_, _) => const Scaffold(body: Text('Saved draft detail')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(catalog),
          inventoryRepositoryProvider.overrideWithValue(catalog),
          orderWorkflowRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    final launchOcr = find.text('Nhập số lô từ văn bản nhãn').first;
    Future<void> review(String raw) async {
      await tester.tap(launchOcr);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, raw);
      await tester.tap(find.text('Phân tích văn bản đã nhập'));
      await tester.pumpAndSettle();
    }

    await review('LOT: CANCELLED\nHSD: 01/01/2030');
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('ORIGINAL'), findsOneWidget);
    expect(find.text('01/01/2028'), findsOneWidget);
    expect(writes, isEmpty);

    await review(
      'SKU: UNKNOWN\nSL: 99\nVị trí: UNKNOWN\n'
      'LOT: OCR-MISREAD\nNSX: 01/01/2027\nHSD: 31/02/2028',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Số lô'),
      'OCR06D2-AB123',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Hạn sử dụng (dd/MM/yyyy)'),
      '29.02.2028',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dùng kết quả xem trước'));
    await tester.pumpAndSettle();
    expect(find.text('OCR06D2-AB123'), findsOneWidget);
    expect(find.text('29/02/2028'), findsOneWidget);
    expect(find.text('OTHER-LOT'), findsOneWidget);
    expect(writes, isEmpty);

    await tester.tap(find.text('Xác nhận lưu nháp'));
    await tester.pumpAndSettle();
    expect(find.text('Saved draft detail'), findsOneWidget);
    expect(writes.single['type'], 'INBOUND');
    expect(writes.single['items'], [
      {
        'productId': 'p-1',
        'locationId': 'l-1',
        'expectedQuantity': 4,
        'lotNumber': 'OCR06D2-AB123',
        'expiryDate': '2028-02-29',
      },
      {
        'productId': 'p-2',
        'locationId': 'l-2',
        'expectedQuantity': 2,
        'lotNumber': 'OTHER-LOT',
      },
    ]);
  });
}
