import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:dajare_app/screens/daily_topic_screen.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/screens/result_screen.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

const _result = DajareResult(
  isDajare: true,
  score: 92,
  level: 'genius',
  word1: 'パンダ',
  word2: 'パンだ',
  comment: '音がそっくりで楽しいね！',
);

final _screens = <String, Widget Function()>{
  '判定する！': () => const HomeScreen(),
  'ダジャレを作る': () => const DailyTopicScreen(),
  'もういっかい！': () => const ResultScreen(result: _result),
  'もういちどよみこむ': () =>
      CollectionScreen(loadEntries: () async => throw Exception()),
};

Future<void> _open(WidgetTester tester, Widget home, double textScale) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildMagicTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  useHomeTestSetup();

  for (final MapEntry(key: label, value: screen) in _screens.entries) {
    testWidgets('$label is a short centred capsule on every screen', (
      tester,
    ) async {
      for (final (size, scale) in [
        (const Size(375, 812), 1.0),
        (const Size(320, 568), 1.0),
        (const Size(320, 568), 2.0),
        (const Size(320, 568), 3.0),
        (const Size(812, 375), 1.0),
        (const Size(812, 375), 3.0),
      ]) {
        tester.view.physicalSize = size;
        await _open(tester, screen(), scale);
        final reason = '$size $scale';
        expect(tester.takeException(), isNull, reason: reason);
        final button = find.widgetWithText(FilledButton, label);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(find.text(label).hitTestable(), findsOneWidget, reason: reason);

        final rect = tester.getRect(button);
        expect(rect.height, greaterThanOrEqualTo(56), reason: reason);
        expect(rect.center.dx, closeTo(size.width / 2, 1), reason: reason);
        expect(rect.left, greaterThanOrEqualTo(16), reason: reason);
        expect(rect.right, lessThanOrEqualTo(size.width - 16), reason: reason);
        if (scale == 1) expect(rect.width, lessThan(240), reason: reason);

        // 圖示與文字要一起置中。
        final content = tester
            .getRect(find.descendant(of: button, matching: find.byType(Icon)))
            .expandToInclude(tester.getRect(find.text(label)));
        expect(content.center.dx, closeTo(rect.center.dx, 1), reason: reason);
        expect(content.center.dy, closeTo(rect.center.dy, 1), reason: reason);

        final text = tester.renderObject<RenderParagraph>(find.text(label));
        expect(text.didExceedMaxLines, isFalse);
        expect(
          rect.deflate(5).contains(tester.getTopLeft(find.text(label))) &&
              rect.deflate(5).contains(tester.getBottomRight(find.text(label))),
          isTrue,
          reason: reason,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('the keyboard never covers judge, speech or the input', (
    tester,
  ) async {
    for (final (size, keyboard) in const [
      (Size(375, 812), 336.0),
      (Size(320, 568), 253.0),
    ]) {
      tester.view.physicalSize = size;
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await _open(tester, const HomeScreen(), 1);
      final judge = tester.getRect(find.widgetWithText(FilledButton, '判定する！'));
      expect(judge.bottom, lessThanOrEqualTo(size.height - keyboard));
      for (final key in ['dajare_input', 'speech_input_button']) {
        final target = find.byKey(Key(key));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget, reason: '$size $key');
        expect(
          tester.getRect(target).bottom,
          lessThanOrEqualTo(judge.top),
          reason: '$size $key',
        );
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}
