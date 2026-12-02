import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/errors/failure_state_error.dart';
import 'package:smart_wms/features/auth/presentation/controllers/auth_controller.dart';
import 'package:smart_wms/features/auth/presentation/states/auth_state.dart';
import 'package:smart_wms/features/orders/presentation/controllers/order_workspace_controller.dart';
import 'package:smart_wms/main.dart' as app;
import 'package:supabase_flutter/supabase_flutter.dart';

/// UI writes only. Authenticated HTTP GETs provide independent read assertions.
/// Host runner verifies PostgreSQL aggregates and captures credential-free screens.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  testWidgets('native three-role multi-LOT FEFO business demo', (tester) async {
    const api = String.fromEnvironment('NEST_API_BASE_URL');
    const users = {
      'ADMIN': (
        String.fromEnvironment('TEST_ADMIN_EMAIL'),
        String.fromEnvironment('TEST_ADMIN_PASSWORD'),
      ),
      'MANAGER': (
        String.fromEnvironment('TEST_MANAGER_EMAIL'),
        String.fromEnvironment('TEST_MANAGER_PASSWORD'),
      ),
      'STAFF': (
        String.fromEnvironment('TEST_STAFF_EMAIL'),
        String.fromEnvironment('TEST_STAFF_PASSWORD'),
      ),
    };
    await dotenv.load();
    if (const String.fromEnvironment('WMS_NATIVE_TEST_TARGET') !=
            'smartwms-business-e2e-01' ||
        api != 'http://127.0.0.1:3301' ||
        dotenv.env['SUPABASE_URL'] != 'http://127.0.0.1:55421' ||
        users.values.any(
          (u) => !u.$1.endsWith('@wms-test.invalid') || u.$2.isEmpty,
        )) {
      throw TestFailure('Explicit isolated native configuration required');
    }
    final prefix = 'QA05-ANDROID-${DateTime.now().millisecondsSinceEpoch}';
    Future<void> waitFor(Finder f) async {
      for (var n = 0; n < 600 && f.evaluate().isEmpty; n++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(f, findsWidgets);
    }

    Future<void> tap(Finder f) async {
      await waitFor(f);
      await tester.ensureVisible(f.last);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(f.last);
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> click(String text) => tap(find.text(text));
    Finder input(String label) => find
        .byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == label,
        )
        .last;
    Future<void> field(String label, String value) async {
      await waitFor(input(label));
      await tester.ensureVisible(input(label));
      await tester.enterText(input(label), value);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 250));
    }

    Future<void> choose(String label, [String? match]) async {
      await tap(
        find.widgetWithText(DropdownButtonFormField<String>, label).last,
      );
      final target = find.textContaining(match ?? prefix).hitTestable();
      for (var n = 0; n < 100 && target.evaluate().isEmpty; n++) {
        final scroll = find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last;
        await tester.drag(scroll, const Offset(0, -250));
        await tester.pump(const Duration(milliseconds: 150));
      }
      await waitFor(target);
      await tester.tap(target.last);
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> capture(String name) async {
      debugPrint('QA05_CAPTURE:$name');
      await tester.pump(const Duration(seconds: 2));
    }

    app.main();
    await waitFor(find.byType(Scaffold));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
      listen: false,
    );
    Future<void> waitAuth({required bool authenticated}) async {
      bool ready() => authenticated
          ? container.read(authControllerProvider) is AuthAuthenticated
          : container.read(authControllerProvider) is AuthUnauthenticated;
      for (var n = 0; n < 600 && !ready(); n++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(ready(), isTrue);
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> go(String path) async {
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> login(String role) async {
      await waitAuth(authenticated: false);
      await waitFor(find.byType(TextFormField));
      await tester.enterText(find.byType(TextFormField).at(0), users[role]!.$1);
      await tester.enterText(find.byType(TextFormField).at(1), users[role]!.$2);
      FocusManager.instance.primaryFocus?.unfocus();
      await click('Đăng nhập');
      await waitAuth(authenticated: true);
      debugPrint('QA05_PASS:login-$role');
    }

    Future<void> logout() async {
      await go('/profile');
      await click('Đăng xuất');
      await click('Xác nhận');
      await waitAuth(authenticated: false);
    }

    Future<List<Map<String, dynamic>>> getRows(String path) async {
      final response = await http.get(
        Uri.parse('$api/api/v1/$path'),
        headers: {
          'Authorization':
              'Bearer ${Supabase.instance.client.auth.currentSession!.accessToken}',
        },
      );
      expect(response.statusCode, 200);
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return (body['data'] as List<dynamic>).cast<Map<String, dynamic>>();
    }

    Future<void> balance(int hand, int reserved, int ledger) async {
      final products = await getRows('products');
      final id = products.firstWhere((p) => p['sku'] == prefix)['id'];
      final rows = await getRows('inventory/stock?productId=$id');
      expect(
        rows.fold<int>(0, (v, r) => v + (r['quantityOnHand'] as int)),
        hand,
      );
      expect(
        rows.fold<int>(0, (v, r) => v + (r['quantityReserved'] as int)),
        reserved,
      );
      debugPrint('QA05_DB:$prefix:$hand:$reserved:$ledger');
    }

    Future<String> saveDraft() async {
      await click('Xác nhận lưu nháp');
      for (var n = 0; n < 600; n++) {
        final path = GoRouter.of(tester.element(find.byType(Scaffold).first))
            .routeInformationProvider
            .value
            .uri
            .path;
        if (!path.endsWith('/new')) {
          expect(path.split('/').last.length, 36);
          return path;
        }
        await tester.pump(const Duration(milliseconds: 100));
      }
      throw TestFailure('Draft not persisted by UI');
    }

    Future<void> approve(String path) async {
      await logout();
      await login('MANAGER');
      await go(path);
      await click('Duyệt');
      await click('Xác nhận');
      await waitFor(find.textContaining('Trạng thái: Đã duyệt'));
      await logout();
      await login('STAFF');
    }

    Future<void> complete(String path, List<int> quantities) async {
      await go(path);
      await tester.pump(const Duration(seconds: 1));
      final state = container.read(
        orderDetailProvider((
          path.startsWith('/inbound/') ? OrderType.inbound : OrderType.outbound,
          path.split('/').last,
        )),
      );
      if (state.hasError) {
        final error = state.error;
        debugPrint(
          'QA05_ORDER_ERROR:${error.runtimeType}:${error is FailureStateError ? error.failure.statusCode : null}',
        );
        if (error is FailureStateError) {
          debugPrint(
            'QA05_ORDER_FLAGS:ownership=${error.failure.message.contains('quyền')}:parse=${error.failure.message.contains('hợp lệ')}:network=${error.failure.message.contains('kết nối')}',
          );
        }
      }
      for (final q in quantities) {
        final f = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              (w.decoration?.labelText?.endsWith('dự kiến $q') ?? false),
        );
        await waitFor(f);
        await tester.ensureVisible(f);
        await tester.enterText(f, '$q');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump(const Duration(milliseconds: 100));
      }
      await click('Xác nhận tồn kho');
      await click('Xác nhận');
      await waitFor(find.textContaining('Trạng thái: Hoàn tất'));
    }

    Future<void> line(String lot, int q, String date) async {
      await choose('Sản phẩm *');
      await choose('Vị trí *');
      await field('Số lượng *', '$q');
      await field('Số lô (tùy chọn)', lot);
      await tap(find.byTooltip('Chọn hạn sử dụng').last);
      await tap(find.byTooltip('Chuyển sang chế độ nhập'));
      await field('Nhập ngày', date);
      await click('OK');
    }

    for (
      var n = 0;
      n < 600 &&
          (container.read(authControllerProvider) is AuthInitial ||
              container.read(authControllerProvider) is AuthLoading);
      n++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (Supabase.instance.client.auth.currentSession != null) {
      await container.read(authControllerProvider.notifier).signOut();
    }
    await login('ADMIN');
    await go('/products');
    await click('Thêm');
    for (final entry in {
      'Tên sản phẩm': prefix,
      'SKU': prefix,
      'Mã vạch': prefix,
      'Đơn vị': 'Pcs',
    }.entries) {
      await field(entry.key, entry.value);
    }
    await click('Lưu');
    for (
      var n = 0;
      n < 600 && find.byType(AlertDialog).evaluate().isNotEmpty;
      n++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AlertDialog), findsNothing);
    await waitFor(find.text('Tra cứu SKU, mã vạch và đơn vị hàng hóa.'));
    expect((await getRows('products')).any((p) => p['sku'] == prefix), isTrue);
    await go('/locations');
    await click('Thêm');
    for (final entry in {
      'Khu (Zone)': prefix,
      'Dãy (Aisle)': 'A',
      'Kệ (Rack)': 'R',
      'Ô (Bin)': 'B',
      'Mã vạch vị trí': prefix,
    }.entries) {
      await field(entry.key, entry.value);
    }
    await click('Lưu');
    for (
      var n = 0;
      n < 600 && find.byType(AlertDialog).evaluate().isNotEmpty;
      n++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AlertDialog), findsNothing);
    await waitFor(find.text('Thêm'));
    await capture('android-catalog');
    await logout();
    await login('STAFF');
    await go('/products');
    await waitFor(find.text('Tra cứu SKU, mã vạch và đơn vị hàng hóa.'));
    expect(find.text('Thêm'), findsNothing);
    await go('/inbound/new');
    await line('$prefix-EARLY', 10, '31/01/2030');
    await click('Thêm dòng hàng');
    await line('$prefix-LATE', 20, '31/12/2030');
    final inbound = await saveDraft();
    await balance(0, 0, 0);
    await approve(inbound);
    await balance(0, 0, 0);
    await complete(inbound, [10, 20]);
    await balance(30, 0, 2);
    await capture('android-inbound');
    await go('/outbound/new');
    await choose('Sản phẩm *');
    await choose('Vị trí *');
    await tap(find.byType(SwitchListTile));
    await field('Số lượng *', '12');
    final outbound = await saveDraft();
    final orderResponse = await http.get(
      Uri.parse('$api/api/v1/orders/${outbound.split('/').last}'),
      headers: {
        'Authorization':
            'Bearer ${Supabase.instance.client.auth.currentSession!.accessToken}',
      },
    );
    expect(orderResponse.statusCode, 200);
    final body = jsonDecode(orderResponse.body) as Map<String, dynamic>;
    final order = body['data'] as Map<String, dynamic>;
    final items = (order['items'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(items.length, 2);
    expect(
      items.firstWhere(
        (r) => r['lotNumber'] == '$prefix-EARLY',
      )['expectedQuantity'],
      10,
    );
    expect(
      items.firstWhere(
        (r) => r['lotNumber'] == '$prefix-LATE',
      )['expectedQuantity'],
      2,
    );
    await balance(30, 0, 2);
    await approve(outbound);
    await balance(30, 12, 2);
    await complete(outbound, [10, 2]);
    await balance(18, 0, 4);
    await capture('android-fefo');
    await go('/outbound/new');
    await choose('Sản phẩm *');
    await choose('Vị trí *');
    await choose('Lô tồn kho *', '$prefix-LATE');
    await field('Số lượng *', '1');
    final manual = await saveDraft();
    await approve(manual);
    await complete(manual, [1]);
    await balance(17, 0, 5);
    await logout();
    await login('MANAGER');
    await go('/stocktake');
    await choose('Dòng tồn kho', '$prefix-LATE');
    await field('Lý do kiểm kê', 'QA05 synthetic count');
    await field('Số lượng đếm thực tế', '18');
    await click('Lưu kiểm kê');
    await waitFor(find.text('Đã lưu kiểm kê.'));
    await balance(18, 0, 6);
    await capture('android-stocktake');
    await go('/');
    await capture('android-dashboard');
    await go('/reports');
    await waitFor(find.text('Báo cáo kho'));
    await capture('android-reports');
    await go('/ai-chat');
    await waitFor(find.byType(TextField));
    await tester.enterText(
      find.byType(TextField).last,
      'Kho còn bao nhiêu $prefix?',
    );
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await waitFor(find.textContaining('MOCK Gemini:'));
    await capture('android-ai-mock');
    expect(tester.takeException(), isNull);
    await logout();
    debugPrint('QA05_PASS:native-business-complete');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
