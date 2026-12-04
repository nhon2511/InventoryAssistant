import 'dart:async';

import 'package:flutter/material.dart';
import 'package:smart_wms/core/services/speech_service.dart';

enum _VoicePhase { idle, starting, listening, stopping }

/// Adds dictated text to the editable field. Submission remains a user action.
class VoiceInputComposer extends StatefulWidget {
  const VoiceInputComposer({
    required this.speech,
    required this.controller,
    required this.onSubmit,
    this.onRestoreFailedText,
    this.canSubmit = true,
    super.key,
  });

  final SpeechService speech;
  final TextEditingController controller;
  final VoidCallback onSubmit;
  final VoidCallback? onRestoreFailedText;
  final bool canSubmit;

  @override
  State<VoiceInputComposer> createState() => _VoiceInputComposerState();
}

class _VoiceInputComposerState extends State<VoiceInputComposer> {
  late final AppLifecycleListener _lifecycle;
  _VoicePhase _phase = _VoicePhase.idle;
  TextEditingValue _beforeVoice = TextEditingValue.empty;
  int _generation = 0;
  String? _message;
  bool _heardWords = false;

  bool get _active => _phase != _VoicePhase.idle;
  bool get _canSend => widget.canSubmit && !_active;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: _cancel,
      onPause: _cancel,
      onDetach: _cancel,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) == false && _active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.isCurrentOf(context) == false) _cancel();
      });
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    if (_active) unawaited(widget.speech.cancelListening());
    super.dispose();
  }

  Future<void> _start() async {
    if (_active) return;
    final generation = ++_generation;
    _beforeVoice = widget.controller.value;
    _heardWords = false;
    setState(() {
      _phase = _VoicePhase.starting;
      _message = null;
    });
    await widget.speech.startListening(
      onResult: (result) {
        if (!mounted || generation != _generation || !_active) return;
        final words = result.recognizedWords.trim();
        if (words.isEmpty) return;
        _heardWords = true;
        final prefix = _beforeVoice.text.trimRight();
        final text = prefix.isEmpty ? words : '$prefix $words';
        widget.controller.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      },
      onDone: () =>
          _finish(generation, _heardWords ? null : SpeechFailure.noSpeech),
      onFailure: (failure) => _finish(generation, failure),
    );
    if (mounted &&
        generation == _generation &&
        _phase == _VoicePhase.starting) {
      setState(() => _phase = _VoicePhase.listening);
    }
  }

  void _finish(int generation, SpeechFailure? failure) {
    if (!mounted || generation != _generation || !_active) return;
    setState(() {
      _phase = _VoicePhase.idle;
      _message = switch (failure) {
        SpeechFailure.permission => 'Micro chưa được cấp quyền. Kiểm tra cài đặt quyền hoặc nhập văn bản.',
        SpeechFailure.noSpeech => 'Không nghe thấy lời nói rõ. Hãy thử lại.',
        SpeechFailure.timeout => 'Đã hết thời gian nhận diện. Hãy thử lại.',
        SpeechFailure.network => 'Kết nối nhận diện giọng nói bị gián đoạn. Kiểm tra mạng rồi thử lại.',
        SpeechFailure.language =>
          'Thiết bị hoặc trình duyệt chưa có nhận diện tiếng Việt.',
        SpeechFailure.unavailable => 'Dịch vụ nhận diện giọng nói không khả dụng. Bạn vẫn có thể nhập văn bản.',
        null => null,
      };
    });
  }

  void _stop() {
    if (_phase != _VoicePhase.listening) return;
    setState(() => _phase = _VoicePhase.stopping);
    unawaited(widget.speech.stopListening());
  }

  void _cancel() {
    if (!_active) return;
    _generation++;
    widget.controller.value = _beforeVoice;
    setState(() => _phase = _VoicePhase.idle);
    unawaited(widget.speech.cancelListening());
  }

  void _submit() {
    if (_canSend) widget.onSubmit();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.onRestoreFailedText case final restore?)
          TextButton(
            onPressed: _canSend
                ? () {
                    if (_canSend) restore();
                  }
                : null,
            child: const Text('Điền lại câu hỏi vừa lỗi'),
          ),
        if (_active)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(switch (_phase) {
                      _VoicePhase.starting => 'Đang mở micro...',
                      _VoicePhase.stopping => 'Đang hoàn tất nhận diện...',
                      _ => 'Đang lắng nghe...',
                    }),
                  ),
                ),
                if (_phase == _VoicePhase.listening)
                  TextButton(onPressed: _stop, child: const Text('Dừng')),
                TextButton(onPressed: _cancel, child: const Text('Hủy nghe')),
              ],
            ),
          ),
        if (_message case final message?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Semantics(liveRegion: true, child: Text(message)),
          ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              IconButton(
                tooltip: _active ? 'Dừng nghe' : 'Nhập bằng giọng nói',
                onPressed: switch (_phase) {
                  _VoicePhase.idle => _start,
                  _VoicePhase.listening => _stop,
                  _ => null,
                },
                icon: Icon(_active ? Icons.mic : Icons.mic_none),
              ),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  readOnly: _active,
                  decoration: InputDecoration(
                    hintText: 'Hỏi tồn kho hoặc tạo phiếu...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Gửi tin nhắn',
                onPressed: _canSend ? _submit : null,
                icon: const Icon(Icons.send),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
