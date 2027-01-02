import 'dart:async';

import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/screens/result_screen.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/magic_effects.dart';
import 'package:dajare_app/widgets/transformation_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _result = DajareResult(
  isDajare: true,
  score: 100,
  word1: 'パンダ',
  word2: 'パンだ',
  comment: 'いいね！',
  level: 'legend',
);

final _effects = find.byKey(const Key('transformation_front'));
final _tryAgain = find.byKey(const Key('try_again_button'));

Widget _app(Widget home, {bool reduceMotion = false, double textScale = 1}) =>
    MaterialApp(
      theme: buildMagicTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: home,
    );

void _setScreen(WidgetTester tester, [Size size = const Size(375, 812)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('text becomes up to ten orbs, skipping spaces', () {
    expect(textOrbs('パン ダ　\n！'), ['パ', 'ン', 'ダ', '！']);
    expect(textOrbs('👨‍👩‍👧が🇯🇵'), ['👨‍👩‍👧', 'が', '🇯🇵']);
    expect(textOrbs('あ' * 80), hasLength(maxTextOrbs));
  });

  testWidgets('effects loop, pause in background and resume', (tester) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await tester.pumpWidget(_app(const TransformationView(text: 'パンダ')));
    await tester.pump(const Duration(seconds: 30));
    expect(_effects, findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(tester.binding.transientCallbackCount, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    // 角色、星星與變身特效各有一個循環。
    expect(tester.binding.transientCallbackCount, 3);
  });

  testWidgets('reduced motion shows only the still character and the text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const TransformationView(text: 'パンダ'), reduceMotion: true),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(_effects, findsNothing);
    expect(find.byKey(const Key('judging_character_asset')), findsOneWidget);
    expect(find.text('ダジャレチェック中！'), findsOneWidget);
  });

  testWidgets('fits small screens, large text and 80 characters', (
    tester,
  ) async {
    _setScreen(tester, const Size(320, 568));
    for (final home in [
      TransformationView(text: 'あ' * 80),
      const ResultScreen(result: _result),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(home, textScale: 3));
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    final gem = tester.getRect(find.byType(HeartGem));
    final score = tester.getRect(find.byKey(const Key('result_score')));
    expect(gem.width, lessThanOrEqualTo(320 - 48));
    expect(gem.contains(score.topLeft), isTrue);
    expect(gem.contains(score.bottomRight), isTrue);
  });

  testWidgets('a response ends the transformation and is complete in 700ms', (
    tester,
  ) async {
    _setScreen(tester);
    final response = Completer<DajareResult>();
    await tester.pumpWidget(
      _app(HomeScreen(judgeDajare: (_) => response.future)),
    );
    await tester.enterText(find.byKey(const Key('dajare_input')), 'パンダがパンだ');
    await tester.tap(find.byKey(const Key('judge_button')));
    await tester.pump();
    // 刻意停在循環中途，確認不會等動畫播完。
    await tester.pump(const Duration(milliseconds: 1300));
    expect(_effects, findsOneWidget);

    response.complete(_result);
    await tester.pump();
    await tester.pump();
    // 一開始就是最終分數，不跳號。
    expect(find.text('100点'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byType(TransformationView, skipOffstage: false), findsNothing);

    // 合計 700ms，再加一幀。
    await tester.pump(const Duration(milliseconds: 517));
    await tester.pump();
    expect(find.text('いいね！'), findsOneWidget);
    expect(find.text('伝説のダジャレ王！👑'), findsOneWidget);

    await tester.ensureVisible(_tryAgain);
    await tester.pump();
    await tester.tap(_tryAgain);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ResultScreen), findsNothing);
    expect(find.text('パンダがパンだ'), findsOneWidget);
    expect(find.byKey(const Key('judge_button')), findsOneWidget);
  });

  testWidgets('going back during the fade returns to the mirror', (
    tester,
  ) async {
    _setScreen(tester);
    await tester.pumpWidget(
      _app(HomeScreen(judgeDajare: (_) async => _result)),
    );
    await tester.enterText(find.byKey(const Key('dajare_input')), 'パンダ');
    await tester.tap(find.byKey(const Key('judge_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('back_to_mirror')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ResultScreen), findsNothing);
    expect(find.byKey(const Key('judge_button')), findsOneWidget);
  });

  testWidgets('going back before the first frame returns to the mirror', (
    tester,
  ) async {
    _setScreen(tester);
    final response = Completer<DajareResult>();
    await tester.pumpWidget(
      _app(HomeScreen(judgeDajare: (_) => response.future)),
    );
    await tester.enterText(find.byKey(const Key('dajare_input')), 'パンダ');
    await tester.tap(find.byKey(const Key('judge_button')));
    await tester.pump();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    response.complete(_result);
    await tester.idle();
    expect(navigator.canPop(), isTrue);
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('judge_button')), findsOneWidget);
  });

  testWidgets(
    'the judging view stays still, and swiping back follows the finger',
    (tester) async {
      _setScreen(tester);
      await tester.pumpWidget(
        _app(HomeScreen(judgeDajare: (_) async => _result)),
      );
      await tester.enterText(find.byKey(const Key('dajare_input')), 'パンダ');
      await tester.tap(find.byKey(const Key('judge_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      expect(tester.getTopLeft(find.byType(TransformationView)).dx, 0);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();

      // 放開前拉得不夠遠會彈回；拉得夠遠才返回。
      for (final (distance, returns) in [(90.0, false), (300.0, true)]) {
        final gesture = await tester.startGesture(const Offset(5, 400));
        for (var moved = 0.0; moved < distance; moved += 30) {
          await gesture.moveBy(const Offset(30, 0));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          tester.getTopLeft(find.byType(ResultScreen)).dx,
          greaterThan(distance - 40),
        );
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(
          find.byType(ResultScreen),
          returns ? findsNothing : findsOneWidget,
        );
      }
      expect(find.byKey(const Key('judge_button')), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('the reaction is on white, and hidden until the gem lands', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    _setScreen(tester);
    await tester.pumpWidget(_app(const ResultScreen(result: _result)));
    await tester.pump(const Duration(milliseconds: 300));
    final reaction = find.byKey(const Key('result_reaction'));
    expect(
      find.ancestor(of: reaction, matching: find.byType(Card)),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('伝説のダジャレ王！👑'), findsNothing);

    await tester.pump(const Duration(milliseconds: 417));
    await tester.pump();
    expect(find.bySemanticsLabel('伝説のダジャレ王！👑'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('reduced motion shows the complete result immediately', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const ResultScreen(result: _result), reduceMotion: true),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('100点'), findsOneWidget);
    expect(find.text('いいね！'), findsOneWidget);
    expect(_tryAgain, findsOneWidget);
  });
}
