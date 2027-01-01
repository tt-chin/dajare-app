import 'dart:async';

import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

typedef SpeechTextCallback = void Function(String text);

const speechListenDuration = Duration(seconds: 10);
const speechPauseDuration = Duration(seconds: 3);

/// 停止後等待上一次辨識結束的上限；套件最多等 2 秒才送出最後結果。
const speechFinishTimeout = Duration(seconds: 3);

// No speech was heard before the recognizer gave up (iOS/Android codes).
const _noSpeechErrors = {'error_no_match', 'error_speech_timeout'};

abstract class SpeechInputService {
  Future<bool> initialize({
    required void Function() onListening,
    required void Function() onDone,
    required void Function() onNoSpeech,
    required void Function() onError,
  });

  Future<void> listen({required SpeechTextCallback onResult});

  /// 停止聆聽，之後仍會送出最後結果。
  Future<void> stop();

  /// 停止聆聽，並放棄尚未送出的結果。
  Future<void> cancel();
}

class DeviceSpeechInputService implements SpeechInputService {
  DeviceSpeechInputService({SpeechToText? speechToText})
    : _speechToText = speechToText ?? SpeechToText();

  final SpeechToText _speechToText;
  String? _japaneseLocaleId;

  // 套件只有一組回呼，上一次晚到的事件會送給新的辨識，所以要等上一次
  // 真正結束才能開始下一次。套件也會因為安靜太久自己停止，
  // 因此從開始聆聽就記錄，不能只看 app 有沒有呼叫停止。
  Completer<void>? _active;
  Future<void>? _ended;
  bool _hasFinalResult = false;
  bool _cancelled = false;

  @override
  Future<bool> initialize({
    required void Function() onListening,
    required void Function() onDone,
    required void Function() onNoSpeech,
    required void Function() onError,
  }) async {
    await _waitForEnd();

    void handleStatus(String status) {
      if (status == SpeechToText.listeningStatus) {
        onListening();
      } else if (status == SpeechToText.doneStatus ||
          status == SpeechToText.notListeningStatus) {
        _startEnding();
        // Android 在手動停止後會先送 done，最後結果才到，所以沒有結果時繼續等。
        if (status == SpeechToText.doneStatus &&
            (_hasFinalResult || _cancelled)) {
          _finish();
        }
        onDone();
      }
    }

    void handleError(SpeechRecognitionError error) {
      _finish();
      if (_noSpeechErrors.contains(error.errorMsg)) {
        onNoSpeech();
      } else {
        onError();
      }
    }

    final available = await _speechToText.initialize(
      onStatus: handleStatus,
      onError: handleError,
    );
    if (!available) {
      return false;
    }
    // SpeechToText is a singleton and ignores listeners on repeat
    // initialize calls, so rebind them to the current screen.
    _speechToText.statusListener = handleStatus;
    _speechToText.errorListener = handleError;

    final locales = await _speechToText.locales();
    for (final locale in locales) {
      if (locale.localeId.toLowerCase().replaceAll('-', '_') == 'ja_jp') {
        _japaneseLocaleId = locale.localeId;
        break;
      }
    }
    return true;
  }

  @override
  Future<void> listen({required SpeechTextCallback onResult}) async {
    if (_speechToText.isListening) {
      await cancel();
      await _waitForEnd();
    }
    _active = Completer<void>();
    _ended = null;
    _hasFinalResult = false;
    _cancelled = false;
    try {
      await _speechToText.listen(
        onResult: (SpeechRecognitionResult result) {
          if (result.finalResult) _hasFinalResult = true;
          onResult(result.recognizedWords);
        },
        listenOptions: SpeechListenOptions(
          localeId: _japaneseLocaleId,
          partialResults: true,
          cancelOnError: true,
          listenFor: speechListenDuration,
          pauseFor: speechPauseDuration,
        ),
      );
    } catch (_) {
      // 沒有開始聆聽，下一次不必等。
      _finish();
      rethrow;
    }
  }

  @override
  Future<void> stop() {
    _startEnding();
    return _speechToText.stop();
  }

  @override
  Future<void> cancel() {
    if (_speechToText.isListening) _cancelled = true;
    _startEnding();
    return _speechToText.cancel();
  }

  /// 從停止的時間開始計算等待上限；重複呼叫時沿用第一次的時間。
  void _startEnding() {
    _ended ??= _active?.future.timeout(speechFinishTimeout, onTimeout: () {});
  }

  Future<void> _waitForEnd() async {
    _startEnding();
    await _ended;
  }

  void _finish() {
    final active = _active;
    if (active != null && !active.isCompleted) active.complete();
  }
}
