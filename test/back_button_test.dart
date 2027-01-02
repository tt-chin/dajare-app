import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:dajare_app/screens/daily_topic_screen.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/screens/result_screen.dart';
import 'package:dajare_app/screens/settings_screen.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/powder_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

final _back = find.byKey(const Key('back_to_mirror'));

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

final _screens = <String, Widget Function()>{
  '今日のお題': () => const DailyTopicScreen(),
  'ダジャレ図鑑': () => CollectionScreen(loadEntries: () async => []),
  'せってい': () => const SettingsScreen(),
};

const _result = DajareResult(
  isDajare: true,
  score: 92,
  level: 'genius',
  word1: 'パンダ',
  word2: 'パンだ',
  comment: '音がそっくりで楽しいね！',
);

void main() {
  useHomeTestSetup();

  testWidgets('back returns to the same mirror with its text and topic', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const HomeScreen()));
    final home = tester.state(find.byType(HomeScreen));
    await tester.tap(find.text('今日のお題'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ダジャレを作る'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dajare_input')), 'パンダがパンだ');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final before = _mirrorTexts(tester);

    for (final label in _screens.keys) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsNothing, reason: label);
      await tester.tap(_back);
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(HomeScreen)), same(home), reason: label);
      expect(_mirrorTexts(tester), before, reason: label);
      expect(find.text('パンダがパンだ'), findsOneWidget, reason: label);
    }
  });

  testWidgets('back from the result returns to the mirror with its text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(HomeScreen(judgeDajare: (_) async => _result)),
    );
    final home = tester.state(find.byType(HomeScreen));
    await tester.enterText(find.byKey(const Key('dajare_input')), 'パンダがパンだ');
    await tester.tap(find.byKey(const Key('judge_button')));
    await tester.pumpAndSettle();
    expect(find.byType(ResultScreen), findsOneWidget);
    await tester.tap(_back);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(HomeScreen)), same(home));
    expect(find.text('パンダがパンだ'), findsOneWidget);
  });

  testWidgets('the system back still returns to the same mirror', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const HomeScreen()));
    final home = tester.state(find.byType(HomeScreen));
    for (final label in _screens.keys) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(HomeScreen)), same(home), reason: label);
    }
  });

  for (final MapEntry(key: title, value: screen) in {
    ..._screens,
    '判定結果': () => const ResultScreen(result: _result),
  }.entries) {
    testWidgets('$title has a house button that fits beside the title', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      for (final (size, scale) in [
        (const Size(375, 812), 1.0),
        (const Size(320, 568), 1.0),
        (const Size(320, 568), 3.0),
        (const Size(812, 375), 1.0),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(_app(const SizedBox(), textScale: scale));
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(MaterialPageRoute<void>(builder: (_) => screen()));
        await tester.pumpAndSettle();
        final reason = '$size $scale';
        final rect = tester.getRect(_back);
        final bar = tester.getRect(find.byType(AppBar));
        expect(rect.width, greaterThanOrEqualTo(48), reason: reason);
        expect(rect.height, greaterThanOrEqualTo(48), reason: reason);
        expect(bar.height, kToolbarHeight, reason: reason);
        expect(bar.contains(rect.topLeft), isTrue, reason: reason);
        final titleText = find.descendant(
          of: find.byType(AppBar),
          matching: find.text(title),
        );
        // 標題不能被截成「…」。
        expect(
          tester.renderObject<RenderParagraph>(titleText).didExceedMaxLines,
          isFalse,
          reason: reason,
        );
        final text = tester.getRect(titleText);
        expect(text.left, greaterThanOrEqualTo(rect.right), reason: reason);
        expect(text.right, lessThanOrEqualTo(size.width), reason: reason);
        expect(find.byIcon(Icons.home_rounded), findsOneWidget);
        expect(
          tester.getSemantics(find.bySemanticsLabel('もどる')),
          isSemantics(label: 'もどる', isButton: true, hasTapAction: true),
        );
        await tester.pumpWidget(const SizedBox());
      }
      semantics.dispose();
    });
  }

  testWidgets('no back button when there is nothing to go back to', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const DailyTopicScreen()));
    await tester.pumpAndSettle();
    expect(_back, findsNothing);
  });

  testWidgets('the first character choice has no back button', (tester) async {
    await tester.pumpWidget(_app(const SettingsScreen(isStartup: true)));
    await tester.pumpAndSettle();
    expect(_back, findsNothing);
  });

  test('the house keeps at least 4.5:1 contrast', () {
    for (final color in [PowderColor.milk.top, PowderColor.milk.bottom]) {
      expect(contrast(MagicColors.ink, color), greaterThanOrEqualTo(4.5));
    }
  });
}

List<String?> _mirrorTexts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((text) => text.data)
    .toList();
