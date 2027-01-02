import 'dart:async';

import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/screens/notice_screen.dart';
import 'package:dajare_app/screens/result_screen.dart';
import 'package:dajare_app/services/judging_sound.dart';
import 'package:dajare_app/services/sound_settings.dart';
import 'package:dajare_app/services/speech_input_service.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/background_music.dart';
import 'package:dajare_app/widgets/magic_effects.dart';
import 'package:dajare_app/widgets/transformation_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

// 測試用的句子，不是孩子的真實輸入。
const _input = 'テストのことば';
const _message = 'おとなに話してみてね。\n24時間子供SOSダイヤル 0120-0-78310';

DajareResult _notice(String notice) => DajareResult(
  isDajare: false,
  score: 0,
  word1: '',
  word2: '',
  comment: _message,
  level: 'cold',
  notice: notice,
);

final _field = find.byKey(const Key('dajare_input'));
final _judge = find.byKey(const Key('judge_button'));
final _back = find.byKey(const Key('notice_back_button'));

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

String _text(WidgetTester tester) =>
    tester.widget<TextField>(_field).controller!.text;

class _FakeSpeech implements SpeechInputService {
  void Function(String text)? onResult;
  late void Function() _onListening;

  @override
  Future<bool> initialize({
    required void Function() onListening,
    required void Function() onDone,
    required void Function() onNoSpeech,
    required void Function() onError,
  }) async {
    _onListening = onListening;
    return true;
  }

  @override
  Future<void> listen({required SpeechTextCallback onResult}) async {
    this.onResult = onResult;
    _onListening();
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> cancel() async {}
}

class _FakeOutput implements SoundOutput {
  String? music;
  final effects = <String>[];
  @override
  Future<void> play(String asset, {required bool loop}) async => music = asset;
  @override
  Future<void> stop() async => music = null;
  @override
  Future<void> playEffect(String asset) async => effects.add(asset);
  @override
  Future<void> stopEffect() async {}
}

/// 換頁過程的測試要開啟動畫；星星會一直循環，所以改用 [_finish] 等待。
void _useAnimations(WidgetTester tester) =>
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();

Future<void> _finish(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump();
}

/// 開啟音效，並以假的播放器取代真正的音樂。
Future<(_FakeOutput, JudgingSound)> _useFakeSound(WidgetTester tester) async {
  final output = _FakeOutput();
  final original = JudgingSound.instance;
  final sound = JudgingSound.instance = JudgingSound(
    output: output,
    exists: (_) async => true,
  );
  final settings = SoundSettings.instance;
  final wasEnabled = settings.enabled.value;
  Future<void> setSound(bool on) => settings.setEnabled(on).catchError((_) {});
  await setSound(true);
  addTearDown(() {
    JudgingSound.instance = original;
    unawaited(setSound(wasEnabled));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
  return (output, sound);
}

void main() {
  useHomeTestSetup();

  for (final (notice, kept) in [
    ('care', ''),
    ('privacy', ''),
    ('unknown', ''),
    ('redirect', _input),
  ]) {
    testWidgets('$notice shows only the message, then the mirror', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(HomeScreen(judgeDajare: (_) async => _notice(notice))),
      );
      await tester.tap(find.text('今日のお題'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ダジャレを作る'));
      await tester.pumpAndSettle();
      await tester.enterText(_field, _input);
      await tester.tap(_judge);
      await tester.pumpAndSettle();

      expect(find.text(_message), findsOneWidget);
      expect(find.byType(ResultScreen), findsNothing);
      expect(find.textContaining('点'), findsNothing);
      expect(find.text('もういっかい！'), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(find.byType(MagicSparkles), findsNothing);
      // 後方的變身鏡也不得留下文字。
      expect(
        find.text(_input, skipOffstage: false),
        kept.isEmpty ? findsNothing : findsOneWidget,
      );

      await tester.tap(_back);
      await tester.pumpAndSettle();
      expect(find.byType(NoticeScreen), findsNothing);
      expect(_text(tester), kept);
      // 題目不是孩子輸入的內容，所以保留。
      expect(find.byKey(const Key('input_topic_word')), findsOneWidget);
    });
  }

  testWidgets('a late speech result does not bring the text back', (
    tester,
  ) async {
    final speech = _FakeSpeech();
    await tester.pumpWidget(
      _app(
        HomeScreen(
          judgeDajare: (_) async => _notice('care'),
          speechInputService: speech,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('speech_input_button')));
    await tester.pumpAndSettle();
    speech.onResult!(_input);
    await tester.pumpAndSettle();
    expect(_text(tester), _input);

    await tester.tap(_judge);
    await tester.pumpAndSettle();
    speech.onResult!(_input);
    await tester.tap(_back);
    await tester.pumpAndSettle();
    speech.onResult!(_input);
    await tester.pumpAndSettle();
    expect(_text(tester), isEmpty);
    expect(find.text('声を文字にしたよ！'), findsNothing);
  });

  testWidgets('judging again while a notice closes keeps waiting', (
    tester,
  ) async {
    _useAnimations(tester);
    final speech = _FakeSpeech();
    final responses = <Completer<DajareResult>>[];
    await tester.pumpWidget(
      _app(
        HomeScreen(
          judgeDajare: (_) {
            responses.add(Completer());
            return responses.last.future;
          },
          speechInputService: speech,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('speech_input_button')));
    await _finish(tester);
    speech.onResult!(_input);
    await tester.tap(_judge);
    await tester.pump();
    responses.single.complete(_notice('redirect'));
    await _finish(tester);

    await tester.tap(_back);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(_judge);
    await _finish(tester);
    expect(responses, hasLength(2));
    expect(find.byType(TransformationView), findsOneWidget);

    responses.last.complete(_notice('care'));
    await _finish(tester);
    speech.onResult!(_input);
    await tester.tap(_back);
    await _finish(tester);
    expect(_text(tester), isEmpty);
    expect(_judge, findsOneWidget);
  });

  testWidgets('the judging view never shows the input', (tester) async {
    final response = Completer<DajareResult>();
    await tester.pumpWidget(
      _app(HomeScreen(judgeDajare: (_) => response.future)),
    );
    await tester.enterText(_field, _input);
    await tester.tap(_judge);
    await tester.pump();
    expect(find.byType(TransformationView), findsOneWidget);
    expect(find.textContaining(_input, skipOffstage: false), findsNothing);
    response.complete(_notice('care'));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'swiping back returns to an empty mirror',
    (tester) async {
      await tester.pumpWidget(
        _app(HomeScreen(judgeDajare: (_) async => _notice('privacy'))),
      );
      await tester.enterText(_field, _input);
      await tester.tap(_judge);
      await tester.pumpAndSettle();

      for (final (distance, returns) in [(90.0, false), (300.0, true)]) {
        final gesture = await tester.startGesture(const Offset(5, 400));
        for (var moved = 0.0; moved < distance; moved += 30) {
          await gesture.moveBy(const Offset(30, 0));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await gesture.up();
        await tester.pumpAndSettle();
        expect(
          find.byType(NoticeScreen),
          returns ? findsNothing : findsOneWidget,
        );
      }
      expect(_text(tester), isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('fits a small screen with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpWidget(
      _app(const NoticeScreen(message: _message), textScale: 3),
    );
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      _back,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.getRect(_back).bottom, lessThanOrEqualTo(568));
  });

  testWidgets('a screen reader gets the message and the button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(const NoticeScreen(message: _message)));
    expect(
      tester.getSemantics(find.byKey(const Key('notice_message'))),
      isSemantics(label: _message, isLiveRegion: true),
    );
    expect(find.bySemanticsLabel('もどる'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('stays silent, also after returning to the app', (tester) async {
    final (output, sound) = await _useFakeSound(tester);

    final response = Completer<DajareResult>();
    await tester.pumpWidget(
      BackgroundMusic(
        sound: sound,
        child: _app(HomeScreen(judgeDajare: (_) => response.future)),
      ),
    );
    await tester.pumpAndSettle();
    expect(output.music, JudgingSound.backgroundAsset);

    await tester.enterText(_field, _input);
    await tester.tap(_judge);
    await tester.pump();
    await tester.pump();
    expect(output.music, JudgingSound.judgingAsset);

    response.complete(_notice('care'));
    await tester.pumpAndSettle();
    expect(output.music, isNull);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pumpAndSettle();
      expect(output.music, isNull);
    }

    await tester.tap(_back);
    await tester.pumpAndSettle();
    expect(output.music, JudgingSound.backgroundAsset);
    expect(output.effects, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('returning to the app during the fade stays silent', (
    tester,
  ) async {
    _useAnimations(tester);
    final (output, sound) = await _useFakeSound(tester);
    final response = Completer<DajareResult>();
    await tester.pumpWidget(
      BackgroundMusic(
        sound: sound,
        child: _app(HomeScreen(judgeDajare: (_) => response.future)),
      ),
    );
    await tester.enterText(_field, _input);
    await tester.tap(_judge);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    response.complete(_notice('care'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(TransformationView), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _finish(tester);
    expect(find.byType(NoticeScreen), findsOneWidget);
    expect(output.music, isNull);

    await tester.tap(_back);
    await _finish(tester);
    expect(output.music, JudgingSound.backgroundAsset);
    await tester.pumpWidget(const SizedBox());
  });
}
