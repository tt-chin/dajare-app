import 'dart:async';

import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/screens/settings_screen.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';
import 'widget_test.dart' show FakeSpeechInputService;

const _result = DajareResult(
  isDajare: true,
  score: 20,
  word1: 'パンダ',
  word2: 'パンだ',
  comment: 'いいね！',
  level: 'cold',
);

final _input = find.byKey(const Key('dajare_input'));
final _judge = find.byKey(const Key('judge_button'));
final _speech = find.byKey(const Key('speech_input_button'));
final _topic = find.byKey(const Key('input_topic_word'));

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
  theme: buildMagicTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pickTopic(WidgetTester tester) async {
  await tester.ensureVisible(find.text('今日のお題'));
  await tester.tap(find.text('今日のお題'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('ダジャレを作る'));
  await tester.tap(find.text('ダジャレを作る'));
  await tester.pumpAndSettle();
}

void main() {
  useHomeTestSetup();

  testWidgets('topic returns to the same home, survives a retry, can clear', (
    tester,
  ) async {
    String? sent;
    await tester.pumpWidget(
      _app(
        HomeScreen(
          judgeDajare: (text) async {
            sent = text;
            return _result;
          },
        ),
      ),
    );
    await tester.enterText(_input, 'パンダがパンだ');
    await _pickTopic(tester);

    expect(_topic, findsOneWidget);
    expect(find.text('パンダがパンだ'), findsOneWidget);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      Navigator.of(tester.element(find.byType(HomeScreen))).canPop(),
      isFalse,
    );

    await tester.tap(_judge);
    await tester.pumpAndSettle();
    expect(sent, 'パンダがパンだ');
    await tester.ensureVisible(find.text('もういっかい！'));
    await tester.tap(find.text('もういっかい！'));
    await tester.pumpAndSettle();
    expect(_topic, findsOneWidget);
    expect(find.text('パンダがパンだ'), findsOneWidget);

    final clear = find.byKey(const Key('clear_topic_button'));
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pump();
    expect(_topic, findsNothing);
    expect(find.text('パンダがパンだ'), findsOneWidget);
  });

  testWidgets('keyboard keeps focus, hides secondary entries, shows judge', (
    tester,
  ) async {
    for (final size in const [Size(375, 812), Size(320, 568)]) {
      _setScreen(tester, size);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpWidget(_app(const HomeScreen()));
      await tester.showKeyboard(_input);
      final character = find.byKey(const Key('home_character_asset'));
      final before = tester.getSize(character).height;

      const keyboard = 260.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getSize(character).height, lessThan(before));
      expect(find.text('今日のお題'), findsNothing);
      expect(
        tester.getRect(_judge).bottom,
        lessThanOrEqualTo(size.height - keyboard),
      );
      final editable = tester.state<EditableTextState>(
        find.byType(EditableText),
      );
      expect(editable.widget.focusNode.hasFocus, isTrue);
      tester.testTextInput.enterText('ふとん');
      await tester.pump();
      expect(find.text('ふとん'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('small screens, large text and 80 characters do not overflow', (
    tester,
  ) async {
    _setScreen(tester, const Size(320, 568));
    for (final scale in [1.0, 2.0, 3.0]) {
      await tester.pumpWidget(_app(const HomeScreen(), textScale: scale));
      await tester.enterText(_input, 'あ' * 80);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$scale');
      expect(tester.getRect(_judge).bottom, lessThanOrEqualTo(568));
      await tester.ensureVisible(find.text('せってい'));
      await tester.pumpAndSettle();
      expect(find.text('せってい').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('speech button is fully visible on a small screen', (
    tester,
  ) async {
    _setScreen(tester, const Size(320, 568));
    tester.view.padding = const FakeViewPadding(top: 20);
    await tester.pumpWidget(_app(const HomeScreen()));
    final speech = find.byKey(const Key('speech_input_button'));
    expect(
      tester.getRect(speech).bottom,
      lessThanOrEqualTo(tester.getRect(_judge).top),
    );
  });

  testWidgets('counter follows the text and allows over-limit input', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const HomeScreen()));
    expect(find.text('0/80'), findsOneWidget);
    await tester.enterText(_input, 'あ' * 81);
    await tester.pump();
    expect(find.text('81/80'), findsOneWidget);

    // 與送出時相同：去掉前後空白，以 UTF-16 長度計算。
    await tester.enterText(_input, ' ${'あ' * 80} ');
    await tester.pump();
    expect(find.text('80/80'), findsOneWidget);
    await tester.enterText(_input, '🐼' * 41);
    await tester.pump();
    expect(find.text('82/80'), findsOneWidget);
  });

  testWidgets('speech guidance replaces an old input error', (tester) async {
    await tester.pumpWidget(
      _app(HomeScreen(speechInputService: FakeSpeechInputService())),
    );
    await tester.tap(_judge);
    await tester.pumpAndSettle();
    expect(find.text('ダジャレを入れてみてね！'), findsOneWidget);
    await tester.tap(_speech);
    await tester.pumpAndSettle();
    expect(find.text('ダジャレを入れてみてね！'), findsNothing);
    expect(find.byKey(const Key('speech_listening_message')), findsOneWidget);
  });

  testWidgets('stop button and guidance stay visible while listening', (
    tester,
  ) async {
    for (final (size, scale) in const [
      (Size(320, 568), 1.0),
      (Size(375, 667), 1.5),
      (Size(375, 812), 2.0),
    ]) {
      _setScreen(tester, size);
      await tester.pumpWidget(
        _app(
          HomeScreen(speechInputService: FakeSpeechInputService()),
          textScale: scale,
        ),
      );
      await tester.ensureVisible(_speech);
      await tester.tap(_speech);
      await tester.pumpAndSettle();
      final bottom = tester.getRect(_judge).top;
      final guidance = find.byKey(const Key('speech_listening_message'));
      expect(tester.getRect(_speech).top, greaterThanOrEqualTo(0));
      expect(tester.getRect(_speech).bottom, lessThanOrEqualTo(bottom));
      expect(tester.getRect(guidance).bottom, lessThanOrEqualTo(bottom));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('long mic-unavailable message is fully visible', (tester) async {
    _setScreen(tester, const Size(320, 568));
    await tester.pumpWidget(
      _app(
        HomeScreen(
          speechInputService: FakeSpeechInputService(
            available: false,
            ready: Future<void>.delayed(const Duration(seconds: 1)),
          ),
        ),
        textScale: 2,
      ),
    );
    await tester.ensureVisible(_speech);
    await tester.tap(_speech);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final message = find.byKey(const Key('speech_unavailable_message'));
    expect(
      tester.getRect(message).bottom,
      lessThanOrEqualTo(tester.getRect(_judge).top),
    );
  });

  testWidgets('submitting stops listening', (tester) async {
    final speech = FakeSpeechInputService();
    final response = Completer<DajareResult>();
    await tester.pumpWidget(
      _app(
        HomeScreen(
          speechInputService: speech,
          judgeDajare: (_) => response.future,
        ),
      ),
    );
    await tester.tap(_speech);
    await tester.pump();
    speech.emitResult('ふとんがふっとんだ');
    await tester.pumpAndSettle();
    expect(speech.cancelCount, 0);
    await tester.tap(_judge);
    await tester.pump();
    expect(speech.cancelCount, 1);
    response.complete(_result);
    await tester.pumpAndSettle();
  });

  testWidgets('leaving while the mic prepares never starts listening', (
    tester,
  ) async {
    final ready = Completer<void>();
    final speech = FakeSpeechInputService(ready: ready.future);
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    await tester.ensureVisible(find.text('せってい'));
    await tester.tap(find.text('せってい'));
    await tester.pump();
    ready.complete();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(speech.listenCalled, isFalse);
  });

  String inputText(WidgetTester tester) =>
      tester.widget<TextField>(_input).controller!.text;

  void expectNoSpeechMessage() {
    for (final name in ['listening', 'unavailable', 'no_speech']) {
      expect(find.byKey(Key('speech_${name}_message')), findsNothing);
    }
    expect(find.text('声で入れる'), findsOneWidget);
  }

  testWidgets('late speech callbacks after submitting are ignored', (
    tester,
  ) async {
    final speech = FakeSpeechInputService();
    final response = Completer<DajareResult>();
    await tester.pumpWidget(
      _app(
        HomeScreen(
          speechInputService: speech,
          judgeDajare: (_) => response.future,
        ),
      ),
    );
    await tester.tap(_speech);
    await tester.pump();
    speech.emitResult('ふとんがふっとんだ');
    await tester.pumpAndSettle();
    await tester.tap(_judge);
    await tester.pump();
    speech.callbacks
      ..listening()
      ..result('おそい文字')
      ..error();
    response.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    // 失敗後回到變身鏡，再收到一次也不能改變。
    speech.callbacks
      ..result('おそい文字')
      ..error();
    await tester.pumpAndSettle();
    expect(inputText(tester), 'ふとんがふっとんだ');
    expect(find.byKey(const Key('speech_listening_message')), findsNothing);
    expect(find.byKey(const Key('speech_unavailable_message')), findsNothing);
    expect(find.text('うまくできなかったみたい。もういちどためしてみてね！'), findsOneWidget);
  });

  testWidgets('late speech callbacks on another screen are ignored', (
    tester,
  ) async {
    final speech = FakeSpeechInputService();
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.enterText(_input, 'もとの文字');
    await tester.tap(_speech);
    await tester.pump();
    await tester.ensureVisible(find.text('せってい'));
    await tester.tap(find.text('せってい'));
    await tester.pumpAndSettle();
    speech.callbacks
      ..result('おそい文字')
      ..listening()
      ..error();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('もどる'));
    await tester.pumpAndSettle();
    expect(inputText(tester), 'もとの文字');
    expectNoSpeechMessage();
    speech.callbacks.noSpeech();
    await tester.pumpAndSettle();
    expectNoSpeechMessage();
  });

  testWidgets('a failed mic setup after leaving shows no error', (
    tester,
  ) async {
    final ready = Completer<void>();
    final speech = FakeSpeechInputService(ready: ready.future);
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    await tester.ensureVisible(find.text('せってい'));
    await tester.tap(find.text('せってい'));
    await tester.pump();
    ready.completeError(Exception('error_permission'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('もどる'));
    await tester.pumpAndSettle();
    expectNoSpeechMessage();
  });

  testWidgets('a mic that starts after leaving is stopped again', (
    tester,
  ) async {
    final speech = FakeSpeechInputService();
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    await tester.ensureVisible(find.text('せってい'));
    await tester.tap(find.text('せってい'));
    await tester.pumpAndSettle();
    final stops = speech.cancelCount;
    speech.callbacks.listening();
    expect(speech.cancelCount, stops + 1);

    // 整個畫面關閉後也一樣。
    await tester.pumpWidget(const SizedBox());
    final stopsAfterDispose = speech.cancelCount;
    speech.callbacks.listening();
    expect(speech.cancelCount, stopsAfterDispose + 1);
  });

  testWidgets('a late start does not stop the new session', (tester) async {
    final speech = FakeSpeechInputService();
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    final previous = speech.callbacks;
    await tester.tap(_speech);
    await tester.pumpAndSettle();
    await tester.tap(_speech);
    await tester.pumpAndSettle();
    final stops = speech.cancelCount;
    previous.listening();
    expect(speech.cancelCount, stops);
  });

  testWidgets('only the newest of two overlapping starts listens', (
    tester,
  ) async {
    final ready = Completer<void>();
    final speech = FakeSpeechInputService(ready: ready.future);
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    await tester.ensureVisible(find.text('せってい'));
    await tester.tap(find.text('せってい'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('もどる'));
    await tester.pumpAndSettle();
    await tester.tap(_speech);
    await tester.pump();
    ready.complete();
    await tester.pumpAndSettle();
    expect(speech.listenCount, 1);
    speech.emitResult('あたらしい文字');
    await tester.pumpAndSettle();
    expect(inputText(tester), 'あたらしい文字');
    expect(find.byKey(const Key('speech_listening_message')), findsOneWidget);
  });

  testWidgets('a slow manual stop does not change a later state', (
    tester,
  ) async {
    final stopping = Completer<void>();
    final speech = FakeSpeechInputService(stopping: stopping.future);
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    final first = speech.callbacks;
    await tester.tap(_speech);
    await tester.pump();
    first.done();
    await tester.pumpAndSettle();
    await tester.tap(_speech);
    await tester.pumpAndSettle();
    stopping.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('speech_listening_message')), findsOneWidget);
  });

  testWidgets('callbacks of the previous session do not affect a new one', (
    tester,
  ) async {
    final speech = FakeSpeechInputService();
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    final previous = speech.callbacks;
    await tester.tap(_speech);
    await tester.pumpAndSettle();
    await tester.tap(_speech);
    await tester.pumpAndSettle();
    speech.emitResult('あたらしい文字');
    previous
      ..result('まえの文字')
      ..done()
      ..noSpeech()
      ..error();
    await tester.pumpAndSettle();
    expect(inputText(tester), 'あたらしい文字');
    expect(find.byKey(const Key('speech_listening_message')), findsOneWidget);
  });

  testWidgets('the last result after stopping by hand is kept', (tester) async {
    final speech = FakeSpeechInputService();
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    speech.emitResult('ふとんが');
    await tester.pumpAndSettle();
    await tester.tap(_speech);
    await tester.pumpAndSettle();
    speech.emitResult('ふとんがふっとんだ');
    await tester.pumpAndSettle();
    expect(inputText(tester), 'ふとんがふっとんだ');
  });

  testWidgets('editing after stopping by hand wins over the last result', (
    tester,
  ) async {
    // 改寫、刪到空白、貼上都算手動修改。
    for (final edited in ['じぶんの文字', '', 'ふとんがふとんが']) {
      final speech = FakeSpeechInputService();
      await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
      await tester.tap(_speech);
      await tester.pump();
      speech.emitResult('ふとんが');
      await tester.pumpAndSettle();
      await tester.tap(_speech);
      await tester.pumpAndSettle();
      await tester.enterText(_input, edited);
      await tester.pumpAndSettle();
      // 已停止的辨識不必再取消，否則下一次語音要多等。
      expect(speech.cancelCount, 0);
      final late = speech.callbacks;
      late
        ..result('ふとんがふっとんだ')
        ..done()
        ..noSpeech()
        ..error();
      await tester.pumpAndSettle();
      expect(inputText(tester), edited);
      expectNoSpeechMessage();
      expect(find.text('声を文字にしたよ！'), findsNothing);

      // 下一次語音照常運作，也不受上一次影響。
      await tester.tap(_speech);
      await tester.pumpAndSettle();
      late
        ..result('まえの文字')
        ..done();
      speech.emitResult('あたらしい文字');
      await tester.pumpAndSettle();
      expect(inputText(tester), 'あたらしい文字');
      expect(find.byKey(const Key('speech_listening_message')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('editing while listening stops the mic and keeps the edit', (
    tester,
  ) async {
    final speech = FakeSpeechInputService();
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    // 程式套用的部分結果不能結束自己這次辨識。
    speech.emitResult('ふとんが');
    await tester.pumpAndSettle();
    speech.emitResult('ふとんがふっ');
    await tester.pumpAndSettle();
    expect(inputText(tester), 'ふとんがふっ');
    expect(speech.cancelCount, 0);
    expect(find.byKey(const Key('speech_listening_message')), findsOneWidget);

    await tester.enterText(_input, 'じぶんの文字');
    await tester.pumpAndSettle();
    expect(speech.cancelCount, 1);
    speech.emitResult('ふとんがふっとんだ');
    await tester.pumpAndSettle();
    expect(inputText(tester), 'じぶんの文字');
    expectNoSpeechMessage();
    expect(find.text('声を文字にしたよ！'), findsNothing);

    // 繼續打字不會重複取消。
    await tester.enterText(_input, 'じぶんの文字だ');
    await tester.pumpAndSettle();
    expect(speech.cancelCount, 1);
  });

  testWidgets('editing before a slow stop finishes keeps the edit', (
    tester,
  ) async {
    final stopping = Completer<void>();
    final speech = FakeSpeechInputService(stopping: stopping.future);
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    speech.emitResult('ふとんが');
    await tester.pumpAndSettle();
    await tester.tap(_speech);
    await tester.pump();
    await tester.enterText(_input, 'じぶんの文字');
    await tester.pump();
    stopping.complete();
    speech.emitResult('ふとんがふっとんだ');
    await tester.pumpAndSettle();
    expect(inputText(tester), 'じぶんの文字');
    expectNoSpeechMessage();
    expect(find.text('声を文字にしたよ！'), findsNothing);
  });

  testWidgets('editing while the mic prepares never starts listening', (
    tester,
  ) async {
    final ready = Completer<void>();
    final speech = FakeSpeechInputService(ready: ready.future);
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.tap(_speech);
    await tester.pump();
    await tester.enterText(_input, 'じぶんの文字');
    await tester.pump();
    ready.complete();
    await tester.pumpAndSettle();
    expect(speech.listenCalled, isFalse);
    expect(inputText(tester), 'じぶんの文字');
    expectNoSpeechMessage();

    await tester.tap(_speech);
    await tester.pumpAndSettle();
    expect(speech.listenCount, 1);
  });

  testWidgets('the example text is lighter than the input text', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const HomeScreen()));
    final hint = tester
        .renderObject<RenderParagraph>(find.text('例：パンダがパンだ！'))
        .text
        .style!;
    final input = tester.widget<EditableText>(find.byType(EditableText)).style;
    expect(hint.color, MagicColors.hint);
    expect(hint.fontWeight, FontWeight.w400);
    expect(input.fontWeight, FontWeight.w800);
    expect(
      hint.color!.computeLuminance(),
      greaterThan(input.color!.computeLuminance() + .1),
    );
  });

  testWidgets('tapping the background closes the keyboard', (tester) async {
    await tester.pumpWidget(_app(const HomeScreen()));
    await tester.showKeyboard(_input);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tapAt(const Offset(10, 300));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('keyboard stays closed after returning from another screen', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const HomeScreen()));
    await tester.showKeyboard(_input);
    await tester.tap(find.text('せってい'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('もどる'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('an error is scrolled into view on a small screen', (
    tester,
  ) async {
    _setScreen(tester, const Size(320, 568));
    await tester.pumpWidget(_app(const HomeScreen(), textScale: 2));
    await tester.tap(_judge);
    await tester.pumpAndSettle();
    final error = tester.getRect(find.text('ダジャレを入れてみてね！'));
    expect(error.bottom, lessThanOrEqualTo(tester.getRect(_judge).top));
    expect(error.top, greaterThanOrEqualTo(0));
  });

  testWidgets('back does not leave the app while judging', (tester) async {
    final response = Completer<DajareResult>();
    await tester.pumpWidget(
      _app(HomeScreen(judgeDajare: (_) => response.future)),
    );
    PopScope<Object?> scope() => tester.widget(
      find.byWidgetPredicate((widget) => widget is PopScope<Object?>),
    );
    expect(scope().canPop, isTrue);
    await tester.enterText(_input, 'パンダがパンだ');
    await tester.tap(_judge);
    await tester.pump();
    expect(scope().canPop, isFalse);
    expect(find.text('今日のお題'), findsNothing);
    response.complete(_result);
    await tester.pumpAndSettle();
    expect(find.text('20点'), findsOneWidget);
  });

  testWidgets('leaving home stops listening', (tester) async {
    final speech = FakeSpeechInputService();
    await tester.pumpWidget(_app(HomeScreen(speechInputService: speech)));
    await tester.ensureVisible(find.byKey(const Key('speech_input_button')));
    await tester.tap(find.byKey(const Key('speech_input_button')));
    await tester.pump();
    expect(find.byKey(const Key('speech_listening_message')), findsOneWidget);

    await tester.ensureVisible(find.text('せってい'));
    await tester.tap(find.text('せってい'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(speech.cancelCount, 1);

    await tester.tap(find.byTooltip('もどる'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('speech_listening_message')), findsNothing);
    expect(find.text('声で入れる'), findsOneWidget);
  });
}
