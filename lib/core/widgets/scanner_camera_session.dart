import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

/// Serializes camera ownership for widgets that supply their own controller.
class ScannerCameraSession extends ChangeNotifier {
  ScannerCameraSession(this.controller) {
    _lifecycle = AppLifecycleListener(onStateChange: _onStateChange);
  }

  final MobileScannerController controller;
  late final AppLifecycleListener _lifecycle;
  Future<void> _operation = Future.value();
  bool _foreground = true;
  bool _disposed = false;
  bool requested = false;
  bool failed = false;

  Future<void> start() {
    if (_disposed || requested) return _operation;
    requested = true;
    failed = false;
    notifyListeners();
    return _reconcile();
  }

  Future<void> stop() {
    if (_disposed || !requested) return _operation;
    requested = false;
    notifyListeners();
    return _reconcile();
  }

  void _onStateChange(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _foreground = state == AppLifecycleState.resumed;
    unawaited(_reconcile());
  }

  Future<void> _reconcile() => _operation = _operation.then((_) async {
    if (_disposed) return;
    if (!requested || !_foreground) {
      await _stopController();
      return;
    }
    try {
      await controller.start();
      // The plugin reports permission denial through state, not an exception.
      if (!controller.value.isRunning && requested) {
        requested = false;
        failed = true;
      }
    } on Exception {
      if (requested) {
        requested = false;
        failed = true;
      }
    }
    if (!_disposed) notifyListeners();
  });

  Future<void> _stopController() async {
    try {
      await controller.stop();
    } on Exception {
      // The platform may already have released the camera.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle.dispose();
    unawaited(
      _operation.then((_) async {
        await _stopController();
        await controller.dispose();
      }),
    );
    super.dispose();
  }
}

String scannerCameraErrorMessage(MobileScannerException? error) =>
    error?.errorCode == MobileScannerErrorCode.permissionDenied
    ? kIsWeb
          ? 'Quyền camera bị từ chối. Hãy cho phép camera trong cài đặt trang rồi thử lại.'
          : 'Quyền camera bị từ chối. Nếu không còn hộp thoại xin quyền, hãy cấp quyền trong cài đặt ứng dụng.'
    : kIsWeb
    ? 'Không mở được camera. Kiểm tra thiết bị và dùng HTTPS hoặc localhost.'
    : 'Không mở được camera. Kiểm tra thiết bị hoặc dùng nhập mã thủ công.';

bool canOpenCameraSettings(MobileScannerException? error) =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    error?.errorCode == MobileScannerErrorCode.permissionDenied;

Future<void> openCameraSettings() async {
  await openAppSettings();
}
