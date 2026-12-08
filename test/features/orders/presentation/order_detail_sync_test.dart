import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/enums/order_status.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/enums/user_role.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:smart_wms/features/auth/domain/entities/profile.dart';
import 'package:smart_wms/features/auth/presentation/controllers/auth_controller.dart';
import 'package:smart_wms/features/auth/presentation/states/auth_state.dart';
import 'package:smart_wms/features/inventory/data/datasources/inventory_remote_datasource.dart';
import 'package:smart_wms/features/orders/presentation/controllers/order_workspace_controller.dart';
import 'package:smart_wms/features/orders/presentation/widgets/order_detail_screen.dart';

void main() {
  testWidgets('unchanged pending polls do not restart an in-flight list', (
    tester,
  ) async {
    final demo = await _Demo.start(tester, OrderType.inbound);
    final list = ordersProvider(demo.type);
    final previous = Completer<void>();
    demo.listDelay = previous;
    final subscription = demo.container.listen(list, (_, _) {});
    addTearDown(subscription.close);
    await tester.pump();

    final replacement = Completer<void>();
    demo.listDelay = replacement;
    await demo.open(tester);
    expect(demo.listRequests[demo.type.dbValue], 2);
    for (var tick = 0; tick < 2; tick++) {
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }
    expect(demo.detailRequests, 3);
    expect(demo.listRequests[demo.type.dbValue], 2);

    replacement.complete();
    previous.complete();
    await tester.pumpAndSettle();
    expect(
      (await demo.container.read(list.future)).single.status,
      OrderStatus.pending,
    );
    expect(demo.listRequests[demo.type.dbValue], 2);
  });

  for (final type in OrderType.values) {
    testWidgets(
      '${type.name} keeps the newest list across out-of-order refreshes',
      (tester) async {
        final demo = await _Demo.start(tester, type);
        final list = ordersProvider(type);
        final seenAfterApproval = <OrderStatus>[];
        final subscription = demo.container.listen(list, (_, next) {
          if (next.asData case final data? when demo.approved) {
            seenAfterApproval.add(data.value.single.status);
          }
        });
        addTearDown(subscription.close);
        final cached = await demo.container.read(list.future);
        expect(cached.single.status, OrderStatus.pending);
        await demo.open(tester);
        expect(demo.listRequests[type.dbValue], 1);

        final older = Completer<void>();
        demo.listDelay = older;
        demo.container.invalidate(list);
        await tester.pump();
        expect(demo.listRequests[type.dbValue], 2);
        expect(
          demo.container.read(list).value!.single.status,
          OrderStatus.pending,
        );

        final replacement = Completer<void>();
        demo
          ..approved = true
          ..listDelay = replacement;
        await tester.tap(find.text('Làm mới'));
        await tester.pumpAndSettle();
        expect(find.text('Xác nhận tồn kho'), findsOneWidget);
        expect(demo.listRequests[type.dbValue], 3);

        final newest = await demo.container.refresh(list.future);
        expect(newest.single.status, OrderStatus.confirmed);
        replacement.complete();
        older.complete();
        await tester.pumpAndSettle();
        expect(
          (await demo.container.read(list.future)).single.status,
          OrderStatus.confirmed,
        );
        expect(seenAfterApproval, [OrderStatus.confirmed]);
        await tester.pump(const Duration(seconds: 20));
        expect(demo.listRequests[type.dbValue], 4);
        expect(demo.detailRequests, 2);
      },
    );
  }

  testWidgets('opening detail does not fetch a list that has not been opened', (
    tester,
  ) async {
    final demo = await _Demo.start(tester, OrderType.inbound)
      ..approved = true;
    final list = ordersProvider(demo.type);
    expect(demo.container.exists(list), isFalse);
    await demo.open(tester);
    expect(demo.listRequests, isEmpty);
    expect(find.text('Xác nhận tồn kho'), findsOneWidget);
    final first = await demo.container.read(list.future);
    expect(first.single.status, OrderStatus.confirmed);
    expect(demo.listRequests[demo.type.dbValue], 1);
  });

  for (final type in OrderType.values) {
    testWidgets(
      '${type.name} ignores a late first list response after approval',
      (tester) async {
        final demo = await _Demo.start(tester, type);
        final list = ordersProvider(type);
        final oldList = Completer<void>();
        demo.listDelay = oldList;
        final subscription = demo.container.listen(list, (_, _) {});
        addTearDown(subscription.close);
        await tester.pump();
        expect(demo.listRequests[type.dbValue], 1);
        expect(demo.container.read(list).hasValue, isFalse);

        demo.approved = true;
        await demo.open(tester);
        expect(find.textContaining('Trạng thái: Đã duyệt'), findsOneWidget);
        expect(find.text('Xác nhận tồn kho'), findsOneWidget);
        oldList.complete();
        await tester.pumpAndSettle();

        expect(
          (await demo.container.read(list.future)).single.status,
          OrderStatus.confirmed,
        );
        expect(demo.listRequests[type.dbValue], 2);
        await tester.pump(const Duration(seconds: 20));
        expect(demo.listRequests[type.dbValue], 2);
        expect(demo.detailRequests, 1);
      },
    );
  }

  for (final type in OrderType.values) {
    testWidgets('${type.name} reopens with the approval seen in the list', (
      tester,
    ) async {
      final demo = await _Demo.start(tester, type);
      await demo.open(tester);
      expect(find.textContaining('Trạng thái: Chờ duyệt'), findsOneWidget);
      expect(find.textContaining('Người duyệt: Chưa có'), findsOneWidget);
      expect(find.text('Xác nhận tồn kho'), findsNothing);

      demo.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      demo.approved = true;
      final list = await demo.container.refresh(ordersProvider(type).future);
      expect(list.single.status, OrderStatus.confirmed);
      expect(list.single.approvedBy, 'admin');
      expect(list.single.approvedAt, DateTime.utc(2026, 12, 8, 5));

      await demo.open(tester);
      expect(demo.detailRequests, 2);
      expect(find.textContaining('Trạng thái: Đã duyệt'), findsOneWidget);
      expect(find.textContaining('Người duyệt: admin'), findsOneWidget);
      expect(find.textContaining('Thời gian duyệt:'), findsOneWidget);
      expect(find.text('Xác nhận tồn kho'), findsOneWidget);
    });
  }
  for (final type in OrderType.values) {
    testWidgets(
      '${type.name} polls and reloads only its own list after approval',
      (tester) async {
        final demo = await _Demo.start(tester, type);
        final list = ordersProvider(type);
        final other = ordersProvider(
          type == OrderType.inbound ? OrderType.outbound : OrderType.inbound,
        );
        final currentSubscription = demo.container.listen(list, (_, _) {});
        final otherSubscription = demo.container.listen(other, (_, _) {});
        addTearDown(currentSubscription.close);
        addTearDown(otherSubscription.close);
        await demo.container.read(list.future);
        await demo.container.read(other.future);
        await demo.open(tester);
        demo.approved = true;
        await tester.pump(const Duration(seconds: 4));
        expect(demo.detailRequests, 1);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.textContaining('Người duyệt: admin'), findsOneWidget);
        expect(find.text('Xác nhận tồn kho'), findsOneWidget);
        expect(
          (await demo.container.read(list.future)).single.status,
          OrderStatus.confirmed,
        );
        expect(demo.listRequests[type.dbValue], 2);
        expect(demo.listRequests.values.reduce((a, b) => a + b), 3);
        await tester.pump(const Duration(seconds: 30));
        expect(demo.detailRequests, 2);
      },
    );
  }

  testWidgets('poll pauses in background and refreshes on resume', (
    tester,
  ) async {
    final demo = await _Demo.start(tester, OrderType.inbound);
    await demo.open(tester);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 20));
    expect(demo.detailRequests, 1);
    demo.approved = true;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(demo.detailRequests, 2);
    expect(find.textContaining('Trạng thái: Đã duyệt'), findsOneWidget);
  });

  testWidgets(
    'poll pauses when covered, resumes on reveal and stops on logout',
    (tester) async {
      final demo = await _Demo.start(tester, OrderType.inbound);
      await demo.open(tester);
      demo.navigator.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Other screen')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 20));
      expect(demo.detailRequests, 1);
      demo.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(demo.detailRequests, 2);
      (demo.container.read(authControllerProvider.notifier) as _Staff).logout();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 20));
      expect(demo.detailRequests, 2);
      expect(find.textContaining('Trạng thái: Chờ duyệt'), findsNothing);
      demo.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 20));
      expect(demo.detailRequests, 2);
    },
  );

  testWidgets(
    'slow poll and failed request never overlap, then retry with backoff',
    (tester) async {
      final demo = await _Demo.start(tester, OrderType.outbound);
      await demo.open(tester);
      final delayed = Completer<void>();
      demo
        ..detailDelay = delayed
        ..detailStatus = 503;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(demo.detailRequests, 2);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.textContaining('Trạng thái: Chờ duyệt'), findsOneWidget);
      final button = find.widgetWithText(TextButton, 'Làm mới');
      expect(tester.widget<TextButton>(button).onPressed, isNull);
      await tester.pump(const Duration(seconds: 6));
      expect(demo.detailRequests, 2);
      delayed.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa làm mới được phiếu'), findsOneWidget);
      demo
        ..detailStatus = 200
        ..approved = true;
      await tester.pump(const Duration(seconds: 6));
      expect(demo.detailRequests, 2);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(demo.detailRequests, 3);
      expect(find.textContaining('Trạng thái: Đã duyệt'), findsOneWidget);
    },
  );

  testWidgets('manual refresh preserves quantities, barcode and scan undo', (
    tester,
  ) async {
    final demo = await _Demo.start(tester, OrderType.inbound)
      ..approved = true;
    await demo.open(tester);
    final quantity = find.widgetWithText(TextField, 'Mì demo · dự kiến 20');
    final barcode = find.widgetWithText(TextField, 'Mã vạch');
    await tester.enterText(quantity, '7');
    await tester.enterText(barcode, '12345');
    await tester.tap(find.byTooltip('Đối soát mã'));
    await tester.pump();
    expect(tester.widget<TextField>(quantity).controller!.text, '8');
    await tester.enterText(barcode, 'đang nhập');

    final delayed = Completer<void>();
    demo.detailDelay = delayed;
    await tester.tap(find.text('Làm mới'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.widget<TextField>(quantity).controller!.text, '8');
    expect(tester.widget<TextField>(barcode).controller!.text, 'đang nhập');
    delayed.complete();
    await tester.pumpAndSettle();
    expect(demo.detailRequests, 2);
    expect(tester.widget<TextField>(quantity).controller!.text, '8');
    expect(tester.widget<TextField>(barcode).controller!.text, 'đang nhập');
    await tester.tap(find.text('Hoàn tác quét'));
    await tester.pump();
    expect(tester.widget<TextField>(quantity).controller!.text, '7');
  });

  testWidgets('STAFF cannot confirm an approved order owned by someone else', (
    tester,
  ) async {
    final demo = await _Demo.start(tester, OrderType.outbound)
      ..approved = true
      ..owner = 'other-staff';
    await demo.open(tester);
    expect(find.text('Xác nhận tồn kho'), findsNothing);
    expect(find.textContaining('Bạn không có quyền'), findsOneWidget);
  });
  testWidgets('leaving pending detail disposes its scheduled poll', (
    tester,
  ) async {
    final demo = await _Demo.start(tester, OrderType.outbound);
    await demo.open(tester);
    demo.navigator.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));
    expect(demo.detailRequests, 1);
  });

  testWidgets('permission failure discards stale approved content', (
    tester,
  ) async {
    final demo = await _Demo.start(tester, OrderType.outbound)
      ..approved = true;
    await demo.open(tester);
    expect(find.text('Xác nhận tồn kho'), findsOneWidget);
    demo.detailStatus = 403;
    await tester.tap(find.text('Làm mới'));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận tồn kho'), findsNothing);
    expect(find.textContaining('Người duyệt: admin'), findsNothing);
    expect(find.textContaining('Bạn không có quyền'), findsOneWidget);
  });
  testWidgets('a closed detail cannot overwrite a fresh reopened detail', (
    tester,
  ) async {
    final demo = await _Demo.start(tester, OrderType.inbound);
    await demo.open(tester);
    final old = Completer<void>();
    demo.detailDelay = old;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(demo.detailRequests, 2);
    demo.navigator.currentState!.pop();
    await tester.pumpAndSettle();

    demo.approved = true;
    await demo.open(tester);
    expect(demo.detailRequests, 3);
    expect(find.textContaining('Trạng thái: Đã duyệt'), findsOneWidget);

    old.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Trạng thái: Đã duyệt'), findsOneWidget);
    expect(find.text('Xác nhận tồn kho'), findsOneWidget);
  });
}

class _UnusedDirectInventory extends Mock
    implements InventoryRemoteDataSource {}

class _Staff extends AuthController {
  void logout() => state = const AuthUnauthenticated();

  @override
  AuthState build() => const AuthAuthenticated(
    Profile(id: 'staff', fullName: 'Staff', role: UserRole.staff),
  );
}

class _Demo {
  _Demo(this.type);

  final OrderType type;
  final navigator = GlobalKey<NavigatorState>();
  late final ProviderContainer container;
  bool approved = false;
  int detailRequests = 0;
  final listRequests = <String, int>{};
  String owner = 'staff';
  int detailStatus = 200;
  Completer<void>? detailDelay;
  Completer<void>? listDelay;

  static Future<_Demo> start(WidgetTester tester, OrderType type) async {
    final demo = _Demo(type);
    final client = MockClient(demo.respond);
    addTearDown(client.close);
    await tester.binding.setSurfaceSize(const Size(1000, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Staff.new),
          inventoryRemoteDataSourceProvider.overrideWithValue(
            _UnusedDirectInventory(),
          ),
          nestApiClientProvider.overrideWithValue(
            NestApiClient(
              client,
              () => 'synthetic-session',
              baseUrl: 'https://api.example.test',
            ),
          ),
        ],
        child: Builder(
          builder: (context) {
            demo.container = ProviderScope.containerOf(context, listen: false);
            return MaterialApp(
              navigatorKey: demo.navigator,
              home: const Scaffold(body: Text('Danh sách thử nghiệm')),
            );
          },
        ),
      ),
    );
    return demo;
  }

  Future<void> open(WidgetTester tester) async {
    navigator.currentState!.push<void>(
      MaterialPageRoute(
        builder: (_) => OrderDetailScreen(type: type, orderId: 'demo-order'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<http.Response> respond(http.Request request) async {
    final path = request.url.path;
    final order = {
      'id': 'demo-order',
      'orderCode': 'DEMO-ORDER',
      'type': type.dbValue,
      'status': approved ? 'CONFIRMED' : 'PENDING',
      'createdBy': owner,
      'approvedBy': approved ? 'admin' : null,
      'approvedAt': approved ? '2026-12-08T05:00:00Z' : null,
      'items': [
        {
          'id': 'line',
          'orderId': 'demo-order',
          'productId': 'product',
          'locationId': 'location',
          'expectedQuantity': 20,
          'actualQuantity': 0,
          'product': {'name': 'Mì demo'},
        },
      ],
    };
    final Object data;
    if (path == '/api/v1/orders/demo-order') {
      detailRequests++;
      final delay = detailDelay;
      detailDelay = null;
      if (delay != null) await delay.future;
      if (detailStatus != 200) return http.Response('{}', detailStatus);
      data = order;
    } else if (path == '/api/v1/orders') {
      final filter = request.url.queryParameters['type']!;
      listRequests.update(filter, (count) => count + 1, ifAbsent: () => 1);
      final delay = listDelay;
      listDelay = null;
      if (delay != null) await delay.future;
      data = filter == type.dbValue ? [order] : <Object>[];
    } else if (path == '/api/v1/products') {
      data = [
        {
          'id': 'product',
          'sku': 'MI-1',
          'name': 'Mì demo',
          'barcode': '12345',
          'unit': 'gói',
          'minSafetyStock': 0,
        },
      ];
    } else {
      data = <Object>[];
    }
    return http.Response(jsonEncode({'success': true, 'data': data}), 200);
  }
}
