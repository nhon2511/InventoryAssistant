import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wms/core/errors/failure_state_error.dart';
import 'package:smart_wms/core/widgets/error_widget.dart';
import 'package:smart_wms/core/widgets/loading_widget.dart';
import 'package:smart_wms/features/auth/presentation/controllers/auth_controller.dart';

class AsyncPanel<T> extends StatelessWidget {
  const AsyncPanel({
    required this.value,
    required this.builder,
    required this.onRetry,
    super.key,
  });
  final AsyncValue<T> value;
  final Widget Function(T) builder;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => value.when(
    loading: () => const AppLoadingWidget(message: 'Đang tải dữ liệu...'),
    error: (error, _) {
      final code = error is FailureStateError ? error.failure.statusCode : null;
      if (code == 401) {
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AppErrorWidget(
              message: 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
            ),
            Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () async {
                  await ref.read(authControllerProvider.notifier).signOut();
                  if (context.mounted) context.go('/login');
                },
                child: const Text('Đăng nhập lại'),
              ),
            ),
          ],
        );
      }
      return AppErrorWidget(
        message: code == 403 ? 'Bạn không có quyền thực hiện thao tác này.' : 'Không tải được dữ liệu. Kiểm tra kết nối hoặc quyền truy cập rồi thử lại.',
        onRetry: onRetry,
      );
    },
    data: builder,
  );
}
