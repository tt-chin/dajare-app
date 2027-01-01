import 'dart:async';
import 'dart:convert';

import 'package:dajare_app/services/speech_input_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speech_to_text/speech_to_text.dart';

const _channel = MethodChannel('plugin.csdcorp.com/speech_to_text');

/// 使用真正的套件，只模擬手機端；套件的回呼只有一組，和實機相同。
void main() {
  late List<String> calls;
  late bool failListen;
  late DeviceSpeechInputService service;

  Future<void> send(WidgetTester tester, String method, String argument) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        _channel.name,
        _channel.codec.encodeMethodCall(MethodCall(method, argument)),
        (_) {},
      );

  Future<void> status(WidgetTester tester, String value) =>
      send(tester, 'notifyStatus', value);

  Future<void> words(WidgetTester tester, String text, {bool last = false}) =>
      send(
        tester,
        'textRecognition',
        jsonEncode({
          'alternates': [
            {'recognizedWords': text, 'confidence': 1.0},
          ],
          'finalResult': last,
          'resultType': last ? 2 : 0,
        }),
      );

  void setUpService(WidgetTester tester) {
    calls = [];
    failListen = false;
    service = DeviceSpeechInputService(
      speechToText: SpeechToText.withMethodChannel(),
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      if (call.method == 'listen' && failListen) {
        throw PlatformException(code: 'listen_failed');
      }
      return call.method == 'locales' ? ['ja_JP:日本語'] : true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  }

  /// 開始一次辨識，把收到的文字放進 [results]。
  Future<void> start(
    List<String> results, {
    void Function()? onNoSpeech,
  }) async {
    await service.initialize(
      onListening: () {},
      onDone: () {},
      onNoSpeech: onNoSpeech ?? () {},
      onError: () {},
    );
    await service.listen(onResult: results.add);
  }

  /// 結束最後一次辨識，不留下套件的計時器。
  Future<void> finish(WidgetTester tester) async {
    await service.cancel();
    await tester.pump(speechFinishTimeout);
  }

  int listens() => calls.where((call) => call == 'listen').length;

  testWidgets('a restart waits for the last result of a manual stop', (
    tester,
  ) async {
    setUpService(tester);
    final first = <String>[];
    final second = <String>[];
    await start(first);
    await status(tester, 'listening');
    await words(tester, 'まえ');
    await service.stop();
    await status(tester, 'done');
    unawaited(start(second));
    await tester.pump();
    expect(listens(), 1);

    await words(tester, 'まえの文字', last: true);
    await tester.pump();
    expect(listens(), 2);
    await status(tester, 'listening');
    await words(tester, 'あたらしい文字');
    expect(first, ['まえ', 'まえの文字']);
    expect(second, ['あたらしい文字']);
    await finish(tester);
  });

  testWidgets('a restart waits when the plugin stopped by itself', (
    tester,
  ) async {
    setUpService(tester);
    final first = <String>[];
    final second = <String>[];
    await start(first);
    await status(tester, 'listening');
    await words(tester, 'まえ');
    // 安靜太久，套件自己停止。
    await tester.pump(speechPauseDuration);
    expect(calls, contains('stop'));
    await status(tester, 'notListening');
    await status(tester, 'done');
    unawaited(start(second));
    await tester.pump();
    expect(listens(), 1);

    await words(tester, 'まえの文字', last: true);
    await tester.pump();
    expect(listens(), 2);
    await status(tester, 'listening');
    await words(tester, 'あたらしい文字');
    expect(first, ['まえ', 'まえの文字']);
    expect(second, ['あたらしい文字']);
    await finish(tester);
  });

  testWidgets('no speech is not reported to the next recognition', (
    tester,
  ) async {
    setUpService(tester);
    var firstNoSpeech = 0;
    var secondNoSpeech = 0;
    await start([], onNoSpeech: () => firstNoSpeech++);
    await status(tester, 'listening');
    await tester.pump(speechPauseDuration);
    await status(tester, 'notListening');
    await status(tester, 'doneNoResult');
    unawaited(start([], onNoSpeech: () => secondNoSpeech++));
    await tester.pump();
    expect(listens(), 1);

    await send(
      tester,
      'notifyError',
      jsonEncode({'errorMsg': 'error_no_match', 'permanent': true}),
    );
    await tester.pump();
    expect(listens(), 2);
    expect(firstNoSpeech, 1);
    expect(secondNoSpeech, 0);
    await finish(tester);
  });

  testWidgets('a result after an early done stays with its recognition', (
    tester,
  ) async {
    setUpService(tester);
    final first = <String>[];
    final second = <String>[];
    await start(first);
    await status(tester, 'listening');
    await service.stop();
    // Android：還沒有文字就停止時，done 會比最後結果早到。
    await status(tester, 'notListening');
    await status(tester, 'doneNoResult');
    unawaited(start(second));
    await tester.pump();
    expect(listens(), 1);
    await words(tester, 'まえの文字', last: true);
    await tester.pump();
    expect(listens(), 2);
    expect(first, ['まえの文字']);
    expect(second, isEmpty);
    await finish(tester);
  });

  testWidgets('a restart long after the end starts at once', (tester) async {
    setUpService(tester);
    await start([]);
    await status(tester, 'listening');
    await service.stop();
    await tester.pump(speechFinishTimeout);
    unawaited(start([]));
    await tester.pump();
    expect(listens(), 2);
    await finish(tester);
  });

  testWidgets('a retry after a failed start does not wait', (tester) async {
    setUpService(tester);
    failListen = true;
    await expectLater(start([]), throwsA(isA<ListenFailedException>()));
    failListen = false;
    unawaited(start([]));
    await tester.pump();
    expect(listens(), 2);
    await finish(tester);
  });

  testWidgets('a restart after cancel waits until the old one has ended', (
    tester,
  ) async {
    setUpService(tester);
    final second = <String>[];
    await start([]);
    await status(tester, 'listening');
    await words(tester, 'まえ');
    await service.cancel();
    expect(calls, contains('cancel'));
    expect(calls, isNot(contains('stop')));
    unawaited(start(second));
    await tester.pump();
    expect(listens(), 1);
    await status(tester, 'doneNoResult');
    await tester.pump();
    expect(listens(), 2);
    expect(second, isEmpty);
    await finish(tester);
  });

  testWidgets('a restart does not wait forever', (tester) async {
    setUpService(tester);
    await start([]);
    await status(tester, 'listening');
    await service.cancel();
    unawaited(start([]));
    await tester.pump(speechFinishTimeout - const Duration(milliseconds: 1));
    expect(listens(), 1);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(listens(), 2);
    await finish(tester);
  });
}
