import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/services/speech_service.dart';
import 'package:smart_wms/features/ai_assistant/presentation/widgets/voice_input_composer.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

const _channel = MethodChannel('plugin.csdcorp.com/speech_to_text');
final _start = find.byTooltip('Nhập bằng giọng nói');

class _Probe {
  _Probe(this.tester);
  final WidgetTester tester;
  final calls = <MethodCall>[];
  final text = TextEditingController(text: 'Đã nhập');
  final navigator = GlobalKey<NavigatorState>();
  bool ready = true;
  bool permission = true;
  bool listenAccepted = true;
  Completer<bool>? permissionPrompt;
  int sends = 0;

  Future<void> mount() async {
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'initialize' => permissionPrompt?.future ?? ready,
          'has_permission' => permission,
          'listen' => listenAccepted,
          _ => null,
        };
      });
    final speech = SpeechService(
      speechToText: SpeechToText.withMethodChannel(),
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(_channel, null);
      text.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: Scaffold(
          body: VoiceInputComposer(
            speech: speech,
            controller: text,
            onSubmit: () => sends++,
          ),
        ),
      ),
    );
  }

  Future<void> start() async {
    await tester.tap(_start);
    await tester.pump();
    await tester.pump();
  }

  Future<void> emit(String method, Object value) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, value)),
      (_) {},
    );
    await tester.pump();
  }

  Future<void> words(String value, ResultType type) => emit(
    'textRecognition',
    jsonEncode(
      SpeechRecognitionResult([
        SpeechRecognitionWords(value, null, 1),
      ], type.value).toJson(),
    ),
  );

  Future<void> error(String code) =>
      emit('notifyError', jsonEncode({'errorMsg': code, 'permanent': true}));

  int count(String method) =>
      calls.where((call) => call.method == method).length;
}

void main() {
  testWidgets(
    'vi-VN dictation stops with the final text available for review',
    (tester) async {
      final probe = _Probe(tester);
      await probe.mount();
      await probe.start();
      final listen = probe.calls.singleWhere((call) => call.method == 'listen');
      expect(listen.arguments, containsPair('localeId', 'vi-VN'));
      expect(listen.arguments, containsPair('listenFor', 30000));
      await probe.emit('notifyStatus', 'listening');
      await probe.words('kiểm thử', ResultType.partial);
      expect(probe.text.text, 'Đã nhập kiểm thử');
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Gửi tin nhắn',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Dừng'));
      await tester.pump();
      expect(probe.count('stop'), 1);
      await probe.words('kiểm thử tiếng Việt', ResultType.finalResult);
      await probe.emit('notifyStatus', 'done');
      expect(probe.text.text, 'Đã nhập kiểm thử tiếng Việt');
      expect(
        tester.widget<TextField>(find.byType(TextField)).readOnly,
        isFalse,
      );
      await tester.enterText(find.byType(TextField), 'Nội dung đã chỉnh');
      expect(probe.text.text, 'Nội dung đã chỉnh');
      expect(probe.sends, 0);
    },
  );

  testWidgets('user cancellation restores text and discards late results', (
    tester,
  ) async {
    final probe = _Probe(tester);
    await probe.mount();
    await probe.start();
    await probe.words('dữ liệu tạm', ResultType.partial);
    await tester.tap(find.text('Hủy nghe'));
    await tester.pumpAndSettle();
    await probe.words('đến muộn', ResultType.finalResult);
    expect(probe.text.text, 'Đã nhập');
    expect(probe.count('cancel'), 1);
    expect(_start, findsOneWidget);
  });

  for (final (permission, message) in [
    (false, 'Micro chưa được cấp quyền'),
    (true, 'Dịch vụ nhận diện giọng nói không khả dụng'),
  ]) {
    testWidgets('initialize failure returns to typing: $message', (
      tester,
    ) async {
      final probe = _Probe(tester)
        ..ready = false
        ..permission = permission;
      await probe.mount();
      await probe.start();
      expect(find.textContaining(message), findsOneWidget);
      expect(probe.count('listen'), 0);
      expect(probe.text.text, 'Đã nhập');
    });
  }

  for (final (code, message) in [
    ('error_speech_timeout', 'Không nghe thấy lời nói rõ'),
    ('network', 'Kết nối nhận diện giọng nói bị gián đoạn'),
    ('not-allowed', 'Micro chưa được cấp quyền'),
    ('language-not-supported', 'chưa có nhận diện tiếng Việt'),
  ]) {
    testWidgets('platform error $code ends the session', (tester) async {
      final probe = _Probe(tester);
      await probe.mount();
      await probe.start();
      await probe.error(code);
      expect(find.textContaining(message), findsOneWidget);
      expect(_start, findsOneWidget);
      expect(probe.text.text, 'Đã nhập');
      expect(probe.count('cancel'), 1);
    });
  }

  testWidgets('missing callbacks time out and return to typing', (
    tester,
  ) async {
    final probe = _Probe(tester)..listenAccepted = false;
    await probe.mount();
    await probe.start();
    await tester.pump(const Duration(seconds: 34));
    expect(find.textContaining('Đã hết thời gian nhận diện'), findsOneWidget);
    expect(_start, findsOneWidget);
    expect(probe.count('cancel'), 1);
  });

  testWidgets(
    'background and route cover cancel without restarting on return',
    (tester) async {
      final probe = _Probe(tester);
      await probe.mount();
      await probe.start();
      await probe.words('tạm', ResultType.partial);
      final binding = tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(probe.count('cancel'), 1);
      expect(probe.text.text, 'Đã nhập');
      binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(probe.count('listen'), 1);

      await probe.start();
      unawaited(
        probe.navigator.currentState!.push<void>(
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('Another route')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(probe.count('cancel'), 2);
      probe.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(probe.count('listen'), 2);
      expect(_start, findsOneWidget);
    },
  );

  testWidgets(
    'leaving while permission is pending cannot start the microphone',
    (tester) async {
      final probe = _Probe(tester)..permissionPrompt = Completer<bool>();
      await probe.mount();
      await probe.start();
      expect(find.text('Đang mở micro...'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      probe.permissionPrompt!.complete(true);
      await tester.pump();
      expect(probe.count('listen'), 0);
      expect(probe.count('cancel'), 1);
      expect(tester.takeException(), isNull);
    },
  );
}
