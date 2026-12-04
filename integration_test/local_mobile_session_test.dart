import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:smart_wms/features/auth/presentation/controllers/auth_controller.dart';
import 'package:smart_wms/features/auth/presentation/states/auth_state.dart';
import 'package:smart_wms/main.dart' as app;
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native Local auth refresh catalog and logout for three roles', (
    tester,
  ) async {
    const target = String.fromEnvironment('WMS_NATIVE_TEST_TARGET');
    const api = String.fromEnvironment('NEST_API_BASE_URL');
    const users = [
      (
        'ADMIN',
        String.fromEnvironment('TEST_ADMIN_EMAIL'),
        String.fromEnvironment('TEST_ADMIN_PASSWORD'),
        'Quản trị viên',
      ),
      (
        'MANAGER',
        String.fromEnvironment('TEST_MANAGER_EMAIL'),
        String.fromEnvironment('TEST_MANAGER_PASSWORD'),
        'Quản lý kho',
      ),
      (
        'STAFF',
        String.fromEnvironment('TEST_STAFF_EMAIL'),
        String.fromEnvironment('TEST_STAFF_PASSWORD'),
        'Nhân viên',
      ),
    ];
    await dotenv.load();
    if (target != 'smartwms-business-e2e-01' ||
        api != 'http://127.0.0.1:3301' ||
        dotenv.env['SUPABASE_URL'] != 'http://127.0.0.1:55421' ||
        users.any((u) => !u.$2.endsWith('@wms-test.invalid') || u.$3.isEmpty)) {
      throw TestFailure('Explicit isolated native test configuration required');
    }
    Future<void> waitFor(Finder finder) async {
      for (var n = 0; n < 600 && finder.evaluate().isEmpty; n++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsWidgets);
    }

    Future<void> go(String path) async {
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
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

    for (
      var n = 0;
      n < 600 &&
          (container.read(authControllerProvider) is AuthLoading ||
              container.read(authControllerProvider) is AuthInitial);
      n++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (Supabase.instance.client.auth.currentSession != null) {
      await container.read(authControllerProvider.notifier).signOut();
    }
    for (final (role, email, password, displayRole) in users) {
      await waitAuth(authenticated: false);
      await waitFor(find.byType(TextFormField));
      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.enterText(find.byType(TextFormField).at(1), password);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
      await waitAuth(authenticated: true);
      await waitFor(find.byType(NavigationBar));
      await go('/profile');
      await waitFor(find.text(displayRole));
      final before = Supabase.instance.client.auth.currentUser?.id;
      final refreshed = await Supabase.instance.client.auth.refreshSession();
      expect(before != null && refreshed.session?.user.id == before, isTrue);
      await go('/products');
      await waitFor(find.text('Tra cứu SKU, mã vạch và đơn vị hàng hóa.'));
      expect(
        find.text('Thêm'),
        role == 'STAFF' ? findsNothing : findsOneWidget,
      );
      await go('/profile');
      await waitFor(find.text('Đăng xuất'));
      await tester.ensureVisible(find.text('Đăng xuất'));
      await tester.tap(find.text('Đăng xuất'));
      await waitFor(find.text('Xác nhận'));
      await tester.tap(find.text('Xác nhận'));
      await waitAuth(authenticated: false);
      await waitFor(find.byType(TextFormField));
      expect(Supabase.instance.client.auth.currentSession, isNull);
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
