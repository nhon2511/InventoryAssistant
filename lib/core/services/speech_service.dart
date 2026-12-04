import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum SpeechFailure {
  permission,
  noSpeech,
  timeout,
  network,
  language,
  unavailable,
}

class _SpeechSession {
  _SpeechSession(this.onResult, this.onDone, this.onFailure);

  final ValueChanged<SpeechRecognitionResult> onResult;
  final VoidCallback onDone;
  final ValueChanged<SpeechFailure> onFailure;
}

/// Owns the plugin's callbacks for the currently active voice session.
class SpeechService {
  SpeechService({SpeechToText? speechToText})
    : _speech = speechToText ?? SpeechToText();

  final SpeechToText _speech;
  _SpeechSession? _session;
  Future<void>? _starting;
  Future<void>? _cancelling;
  Timer? _deadline;

  Future<void> startListening({
    required ValueChanged<SpeechRecognitionResult> onResult,
    required VoidCallback onDone,
    required ValueChanged<SpeechFailure> onFailure,
    String localeId = 'vi-VN',
    Duration listenFor = const Duration(seconds: 30),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    if (_cancelling case final pending?) await pending;
    if (_starting != null || _session != null) {
      onFailure(SpeechFailure.unavailable);
      return;
    }
    final session = _SpeechSession(onResult, onDone, onFailure);
    _session = session;
    _starting = _open(session, localeId, listenFor, pauseFor);
    try {
      await _starting;
    } finally {
      _starting = null;
    }
  }

  Future<void> _open(
    _SpeechSession session,
    String localeId,
    Duration listenFor,
    Duration pauseFor,
  ) async {
    try {
      final ready = await _speech.initialize(
        options: [SpeechToText.androidNoBluetooth],
        onError: (error) => _fail(_classify(error.errorMsg)),
        onStatus: (status) {
          if (status == SpeechToText.doneStatus) _finish();
        },
      );
      if (!identical(_session, session)) return;
      if (!kIsWeb && !await _speech.hasPermission) {
        _fail(SpeechFailure.permission);
        return;
      }
      if (!identical(_session, session)) return;
      if (!ready) {
        _fail(SpeechFailure.unavailable);
        return;
      }
      await _speech
          .listen(
            onResult: (result) {
              if (identical(_session, session)) session.onResult(result);
            },
            listenOptions: SpeechListenOptions(
              localeId: localeId,
              listenFor: listenFor,
              pauseFor: pauseFor,
              listenMode: ListenMode.dictation,
            ),
          )
          .timeout(const Duration(seconds: 5));
      if (identical(_session, session)) {
        _deadline = Timer(
          listenFor + const Duration(seconds: 3),
          () => _fail(SpeechFailure.timeout),
        );
      }
    } on TimeoutException {
      if (identical(_session, session)) _fail(SpeechFailure.timeout);
    } on Object {
      if (identical(_session, session)) _fail(SpeechFailure.unavailable);
    }
  }

  Future<void> stopListening() async {
    final session = _session;
    if (session == null) return;
    if (_starting case final pending?) await pending;
    if (!identical(_session, session)) return;
    _deadline?.cancel();
    // Give the platform time to deliver a final result after stop.
    _deadline = Timer(const Duration(seconds: 3), () {
      unawaited(cancelListening());
      session.onDone();
    });
    try {
      await _speech.stop();
    } on Object {
      if (identical(_session, session)) _fail(SpeechFailure.unavailable);
    }
  }

  Future<void> cancelListening() {
    if (_cancelling case final pending?) return pending;
    if (_session == null && _starting == null) return Future.value();
    _clear();
    return _cancelling = _cancelPlatform().whenComplete(
      () => _cancelling = null,
    );
  }

  Future<void> _cancelPlatform() async {
    if (_starting case final pending?) await pending;
    try {
      await _speech.cancel();
    } on Object {
      // The engine may already have ended the session.
    }
  }

  void _finish() {
    final session = _session;
    _clear();
    session?.onDone();
  }

  void _fail(SpeechFailure failure) {
    final session = _session;
    if (session == null) return;
    unawaited(cancelListening());
    session.onFailure(failure);
  }

  void _clear() {
    _deadline?.cancel();
    _deadline = null;
    _session = null;
  }

  void dispose() => unawaited(cancelListening());

  SpeechFailure _classify(String code) => switch (code) {
    'error_permission' ||
    'not-allowed' ||
    'service-not-allowed' => SpeechFailure.permission,
    'error_no_match' ||
    'error_speech_timeout' ||
    'no-speech' ||
    'no-match' => SpeechFailure.noSpeech,
    'error_network' ||
    'error_network_timeout' ||
    'network' => SpeechFailure.network,
    'error_language_not_supported' ||
    'error_language_unavailable' ||
    'language-not-supported' => SpeechFailure.language,
    _ => SpeechFailure.unavailable,
  };
}
