import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:smart_wms/core/widgets/scanner_camera_session.dart';

class _Camera extends MobileScannerController {
  _Camera() : super(autoStart: false);

  int opens = 0;
  int closes = 0;
  MobileScannerErrorCode? startError;
  bool released = false;
  Completer<void>? opening;

  @override
  Future<void> start({CameraFacing? cameraDirection}) async {
    if (value.isRunning) return;
    opens++;
    await opening?.future;
    final errorCode = startError;
    value = value.copyWith(
      isInitialized: true,
      isRunning: errorCode == null,
      error: errorCode != null
          ? MobileScannerException(errorCode: errorCode)
          : null,
    );
  }

  @override
  Future<void> stop() async {
    if (value.isRunning) closes++;
    value = value.copyWith(isRunning: false);
  }

  @override
  Future<void> dispose() async {
    released = true;
    await super.dispose();
  }
}

void main() {
  void background(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void resume(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets(
    'permission denial is not active and requires an explicit retry',
    (tester) async {
      final camera = _Camera()
        ..startError = MobileScannerErrorCode.permissionDenied;
      final session = ScannerCameraSession(camera);
      await session.start();
      expect(session.failed, isTrue);
      expect(session.requested, isFalse);
      expect(camera.value.isRunning, isFalse);
      background(tester);
      resume(tester);
      await tester.pump();
      expect(camera.opens, 1);
      camera.startError = null;
      await session.start();
      expect(camera.value.isRunning, isTrue);
      expect(session.failed, isFalse);
      session.dispose();
      await tester.pump();
      expect(camera.released, isTrue);
    },
  );

  testWidgets('unavailable camera shows a fallback and can be retried', (
    tester,
  ) async {
    final camera = _Camera()..startError = MobileScannerErrorCode.unsupported;
    final session = ScannerCameraSession(camera);
    await session.start();
    expect(session.failed, isTrue);
    expect(session.requested, isFalse);
    expect(camera.value.isRunning, isFalse);
    expect(
      scannerCameraErrorMessage(camera.value.error),
      startsWith('Không mở'),
    );
    expect(canOpenCameraSettings(camera.value.error), isFalse);

    camera.startError = null;
    await session.start();
    expect(camera.value.isRunning, isTrue);
    expect(session.failed, isFalse);
    session.dispose();
    await tester.pump();
  });

  testWidgets(
    'background releases active camera and resume reopens only a requested session',
    (tester) async {
      final camera = _Camera();
      final session = ScannerCameraSession(camera);
      await session.start();
      background(tester);
      await tester.pump();
      expect(camera.value.isRunning, isFalse);
      expect(camera.closes, 1);
      resume(tester);
      await tester.pump();
      expect(camera.opens, 2);
      await session.stop();
      background(tester);
      resume(tester);
      await tester.pump();
      expect(camera.opens, 2);
      session.dispose();
      await tester.pump();
    },
  );

  testWidgets(
    'disposal during permission/start waits for the camera before releasing it',
    (tester) async {
      final camera = _Camera()..opening = Completer<void>();
      final session = ScannerCameraSession(camera);
      final start = session.start();
      await tester.pump();
      expect(camera.opens, 1);
      session.dispose();
      expect(camera.released, isFalse);
      camera.opening!.complete();
      await start;
      await tester.pump();
      expect(camera.closes, 1);
      expect(camera.released, isTrue);
    },
  );
}
