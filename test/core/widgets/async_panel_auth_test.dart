import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/errors/failure_state_error.dart';
import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/core/widgets/async_panel.dart';

void main() {
  Widget panel(Object error, VoidCallback retry) => ProviderScope(
    child: MaterialApp(
      home: Scaffold(
        body: AsyncPanel<int>(
          value: AsyncError(error, StackTrace.empty),
          onRetry: retry,
          builder: (value) => Text('$value'),
        ),
      ),
    ),
  );
  testWidgets(
    'expired session gives explicit login action without raw detail/retry',
    (tester) async {
      var calls = 0;
      final error = FailureStateError(
        const ServerFailure(message: 'private SDK detail', statusCode: 401),
      );
      await tester.pumpWidget(panel(error, () => calls++));
      expect(
        find.text('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.'),
        findsOneWidget,
      );
      expect(find.text('Đăng nhập lại'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
      expect(find.textContaining('private'), findsNothing);
      expect(error.toString(), isNot(contains('private')));
      expect(error, isA<Error>());
      expect(calls, 0);
    },
  );
  testWidgets('forbidden stays separate from expired session', (tester) async {
    await tester.pumpWidget(
      panel(
        FailureStateError(
          const ServerFailure(message: 'private', statusCode: 403),
        ),
        () {},
      ),
    );
    expect(
      find.text('Bạn không có quyền thực hiện thao tác này.'),
      findsOneWidget,
    );
    expect(find.text('Đăng nhập lại'), findsNothing);
  });
  testWidgets('unknown failure remains sanitized and retry works', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      panel(StateError('private credential'), () => calls++),
    );
    expect(find.textContaining('private'), findsNothing);
    await tester.tap(find.text('Thử lại'));
    expect(calls, 1);
  });
}
