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

    Future<void> sendChat(String text) async {
      await waitFor(find.byTooltip('Gửi tin nhắn'));
      final send = find.widgetWithIcon(IconButton, Icons.send);
      for (
        var n = 0;
        n < 600 && tester.widget<IconButton>(send).onPressed == null;
        n++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.widget<IconButton>(send).onPressed, isNotNull);
      await tester.enterText(find.byType(TextField).last, text);
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        text,
      );
      await tap(find.byTooltip('Gửi tin nhắn'));
      await waitFor(find.text(text));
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
        if (RegExp(r'^/(inbound|outbound)/[0-9a-f-]{36}$').hasMatch(path)) {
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
      if (state.hasError &&
          state.error is FailureStateError &&
          (state.error! as FailureStateError).failure.message.contains(
            'kết nối',
          )) {
        await capture('android-read-error');
        await click('Thử lại');
        await tester.pump(const Duration(seconds: 1));
        debugPrint('QA05_PASS:single-user-read-retry');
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
    if (const bool.fromEnvironment('WMS_NATIVE_CATALOG_ONLY')) {
      Future<void> closeEditor() async {
        for (
          var n = 0;
          n < 600 && find.byType(AlertDialog).evaluate().isNotEmpty;
          n++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(AlertDialog), findsNothing);
      }

      Future<void> removed(String path, String id) async {
        for (var n = 0; n < 50; n++) {
          if (!(await getRows(path)).any((r) => r['id'] == id)) return;
          await tester.pump(const Duration(milliseconds: 200));
        }
        throw TestFailure('UI deletion not reflected by API');
      }

      await go('/products');
      await click('Thêm');
      for (final e in {
        'Tên sản phẩm': prefix,
        'SKU': prefix,
        'Mã vạch': prefix,
        'Đơn vị': 'Pcs',
      }.entries) {
        await field(e.key, e.value);
      }
      await click('Lưu');
      await closeEditor();
      final id =
          (await getRows('products'))
                  .firstWhere((r) => r['sku'] == prefix)['id']
              as String;
      await go('/products/$id');
      await click('Sửa');
      await field('Tên sản phẩm', '$prefix-EDIT');
      await click('Lưu');
      await closeEditor();
      expect(
        (await getRows('products')).firstWhere((r) => r['id'] == id)['name'],
        '$prefix-EDIT',
      );
      await capture('android-product-edited');
      await click('Xóa');
      await click('Xác nhận');
      await removed('products', id);
      debugPrint('QA05_PASS:product-crud');
      await go('/locations');
      await click('Thêm');
      for (final e in {
        'Khu (Zone)': prefix,
        'Dãy (Aisle)': 'A',
        'Kệ (Rack)': 'R',
        'Ô (Bin)': 'B',
        'Mã vạch vị trí': prefix,
      }.entries) {
        await field(e.key, e.value);
      }
      await click('Lưu');
      await closeEditor();
      final locationId =
          (await getRows('locations'))
                  .firstWhere((r) => r['locationBarcode'] == prefix)['id']
              as String;
      await field('Tìm khu, dãy, kệ, ô hoặc mã vạch', prefix);
      await tap(find.byTooltip('Thao tác vị trí'));
      await click('Sửa');
      await field('Ô (Bin)', 'EDIT');
      await click('Lưu');
      await closeEditor();
      expect(
        (await getRows('locations'))
            .firstWhere((r) => r['id'] == locationId)['binCode'],
        'EDIT',
      );
      await capture('android-location-edited');
      await tap(find.byTooltip('Thao tác vị trí'));
      await click('Xóa');
      await click('Xác nhận');
      await removed('locations', locationId);
      debugPrint('QA05_PASS:location-crud');
      debugPrint('QA05_CATALOG:$prefix');
      await logout();
      expect(tester.takeException(), isNull);
      debugPrint('QA05_PASS:native-catalog-complete');
      return;
    }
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
    await choose('Dòng tồn kho', '$prefix-LATE');
    await waitFor(find.text('ADJUSTMENT: +1 · Tồn 18'));
    await capture('android-stocktake');
    await go('/');
    await capture('android-dashboard');
    await go('/reports');
    await waitFor(find.text('Báo cáo kho'));
    await capture('android-reports');
    await go('/ai-chat');
    await waitFor(find.byType(TextField));
    await sendChat('Kho còn bao nhiêu $prefix?');
    await waitFor(find.textContaining('MOCK Gemini:'));
    await capture('android-ai-mock');
    await sendChat('Tạo phiếu nhập 2 $prefix');
    await click('Mở form để kiểm tra');
    final aiOrder = await saveDraft();
    await balance(18, 0, 6);
    await go(aiOrder);
    await click('Duyệt');
    await click('Xác nhận');
    await waitFor(find.textContaining('Trạng thái: Đã duyệt'));
    await balance(18, 0, 6);
    await capture('android-ai-reviewed-draft');
    await go('/reports');
    await waitFor(find.text('Báo cáo kho'));
    debugPrint('QA05_HOST:background');
    await tester.pump(const Duration(seconds: 5));
    expect(Supabase.instance.client.auth.currentSession, isNotNull);
    await waitFor(find.text('Báo cáo kho'));
    debugPrint('QA05_PASS:background-resume');
    debugPrint('QA05_HOST:offline');
    await tester.pump(const Duration(seconds: 2));
    await tap(find.byTooltip('Làm mới báo cáo'));
    await waitFor(find.text('Thử lại'));
    await capture('android-network-error');
    debugPrint('QA05_HOST:online');
    await tester.pump(const Duration(seconds: 2));
    await click('Thử lại');
    await waitFor(find.text('Báo cáo kho'));
    debugPrint('QA05_PASS:network-recovery');
    await go('/profile');
    await click('Đăng xuất');
    await waitFor(find.text('Xác nhận'));
    await click('Hủy');
    expect(find.byType(AlertDialog), findsNothing);
    expect(Supabase.instance.client.auth.currentSession, isNotNull);
    debugPrint('QA05_PASS:logout-cancel-keeps-session');
    expect(tester.takeException(), isNull);
    await logout();
    const signupEmail = String.fromEnvironment('TEST_SIGNUP_EMAIL');
    const signupPassword = String.fromEnvironment('TEST_SIGNUP_PASSWORD');
    if (!signupEmail.endsWith('@wms-test.invalid') || signupPassword.isEmpty) {
      throw TestFailure('Private synthetic signup configuration required');
    }
    await go('/register');
    await click('Đăng ký');
    await waitFor(find.text('Vui lòng nhập họ và tên'));
    await field('Họ và tên', 'QA05 Native Synthetic');
    await field('Email', signupEmail);
    await field('Mật khẩu', signupPassword);
    await click('Đăng ký');
    await waitAuth(authenticated: true);
    final state = container.read(authControllerProvider) as AuthAuthenticated;
    expect(state.profile.role.name, 'staff');
    debugPrint('QA05_SIGNUP:verify-staff');
    await logout();
    debugPrint('QA05_PASS:native-signup-validation');
    debugPrint('QA05_PASS:native-business-complete');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
