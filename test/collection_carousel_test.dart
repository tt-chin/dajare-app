import 'dart:math' as math;

import 'package:dajare_app/models/dajare_entry.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/powder_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

final _next = find.byKey(const Key('collection_next'));
final _previous = find.byKey(const Key('collection_previous'));
final _carousel = find.byKey(const Key('collection_carousel'));

DajareEntry _entry(int number, {String? text}) => DajareEntry(
  submittedText: text ?? 'ダジャレ$number',
  isDajare: true,
  score: 80,
  level: 'laugh',
  word1: '',
  word2: '',
  comment: 'たのしいね！',
  createdAt: DateTime(2026, 12, 30),
);

Future<void> _open(
  WidgetTester tester,
  int count, {
  double textScale = 1,
  String? text,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildMagicTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: CollectionScreen(
        loadEntries: () async => [
          for (var i = 1; i <= count; i++) _entry(i, text: text),
        ],
      ),
    ),
  );
  // 星星會一直循環，動畫開啟時不能用 pumpAndSettle。
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void _allowMotion(WidgetTester tester) =>
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Rect _card(WidgetTester tester, int index) =>
    tester.getRect(find.byKey(Key('collection_entry_$index')));

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<PowderButton>(button).onPressed != null;

void main() {
  useHomeTestSetup();

  testWidgets('one card is centred and the next one peeks in', (tester) async {
    await _open(tester, 3);
    expect(_card(tester, 0).center.dx, closeTo(187.5, 1));
    expect(_card(tester, 1).left, lessThan(365));
    await tester.fling(_carousel, const Offset(-200, 0), 800);
    await tester.pumpAndSettle();
    expect(_card(tester, 1).center.dx, closeTo(187.5, 1));
    expect(_card(tester, 0).right, greaterThan(10));
    expect(_card(tester, 2).left, lessThan(365));
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('both neighbours stay visible while tilted', (tester) async {
    _allowMotion(tester);
    await _open(tester, 3);
    await tester.tap(_next);
    await _wait(tester);
    expect(_card(tester, 1).center.dx, closeTo(187.5, 1));
    expect(_card(tester, 0).right, inInclusiveRange(20, 38));
    expect(_card(tester, 2).left, inInclusiveRange(337, 355));
  });

  testWidgets('arrows move one card and stop at both ends', (tester) async {
    await _open(tester, 2);
    expect(_enabled(tester, _previous), isFalse);
    await tester.tap(_next);
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(_card(tester, 1).center.dx, closeTo(187.5, 1));
    expect(_enabled(tester, _next), isFalse);
    await tester.tap(_previous);
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets('side cards are smaller and tilted only with motion', (
    tester,
  ) async {
    _allowMotion(tester);
    await _open(tester, 3);
    Matrix4 transform(int index) => tester
        .widget<Transform>(find.byKey(Key('collection_transform_$index')))
        .transform;
    expect(transform(0), Matrix4.identity()..setEntry(3, 2, .0012));
    expect(transform(1).entry(1, 1), closeTo(.88, .01));
    expect(transform(1).entry(0, 2), isNot(0));
    await tester.tap(_next);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(transform(1).entry(1, 1), inExclusiveRange(.89, .999));
    await _wait(tester);
    expect(transform(1).entry(1, 1), closeTo(1, .001));
    expect(transform(0).entry(1, 1), closeTo(.88, .01));
  });

  testWidgets('reduced motion jumps without tilt', (tester) async {
    await _open(tester, 3);
    expect(find.byKey(const Key('collection_transform_1')), findsNothing);
    await tester.tap(_next);
    await tester.pump();
    expect(_card(tester, 1).center.dx, closeTo(187.5, 1));
  });

  testWidgets('quick taps count every tap', (tester) async {
    _allowMotion(tester);
    await _open(tester, 10);
    for (var i = 0; i < 4; i++) {
      await tester.tap(_next);
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.text('5 / 10'), findsOneWidget);
    await _wait(tester);
    expect(find.text('5 / 10'), findsOneWidget);
    expect(_card(tester, 4).center.dx, closeTo(187.5, 1));
  });

  testWidgets('a finger that interrupts the arrows keeps the right number', (
    tester,
  ) async {
    _allowMotion(tester);
    await _open(tester, 10);
    for (var i = 0; i < 4; i++) {
      await tester.tap(_next);
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    final finger = await tester.startGesture(tester.getCenter(_carousel));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.moveBy(const Offset(30, 0));
    await finger.up();
    await _wait(tester);
    final shown = int.parse(
      tester
          .widget<Text>(find.byKey(const Key('collection_position')))
          .data!
          .split(' ')
          .first,
    );
    expect(_card(tester, shown - 1).center.dx, closeTo(187.5, 1));
  });

  testWidgets('cards never move by themselves', (tester) async {
    _allowMotion(tester);
    await _open(tester, 3);
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('1 / 3'), findsOneWidget);
    expect(_card(tester, 0).center.dx, closeTo(187.5, 1));
  });

  testWidgets('a long phrase can be scrolled to its end', (tester) async {
    for (final (size, scale) in [
      (const Size(375, 812), 1.0),
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 3.0),
      (const Size(812, 375), 1.0),
    ]) {
      tester.view.physicalSize = size;
      await _open(tester, 2, textScale: scale, text: 'あ' * 80);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size $scale');
      // 卡片要有足夠高度才讀得到內容。
      expect(_card(tester, 0).height, greaterThan(190), reason: '$size $scale');
      final comment = find.descendant(
        of: find.byKey(const Key('collection_entry_0')),
        matching: find.text('たのしいね！'),
      );
      // 只用手指拖曳卡片，不用程式捲動。
      for (var i = 0; i < 40; i++) {
        final card = _card(tester, 0);
        final y = math.min(card.top + 60, tester.getRect(_next).top - 20);
        await tester.dragFrom(Offset(card.center.dx, y), const Offset(0, -150));
        await tester.pumpAndSettle();
      }
      final controls = tester.getRect(_next);
      expect(controls.bottom, lessThanOrEqualTo(size.height));
      expect(_card(tester, 0).bottom, lessThanOrEqualTo(controls.top));
      expect(
        tester.getRect(comment).bottom,
        lessThanOrEqualTo(_card(tester, 0).bottom),
      );
      await tester.tap(_next);
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('rotating keeps the current card', (tester) async {
    await _open(tester, 5);
    await tester.tap(_next);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(812, 375);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('2 / 5'), findsOneWidget);
    expect(_card(tester, 1).center.dx, closeTo(406, 1));
  });

  testWidgets('arrows are on screen without scrolling', (tester) async {
    for (final (size, scale) in [
      (const Size(375, 812), 1.0),
      (const Size(375, 812), 2.0),
      (const Size(320, 568), 3.0),
      (const Size(812, 375), 1.0),
    ]) {
      tester.view.physicalSize = size;
      await _open(tester, 100, textScale: scale);
      expect(tester.getRect(_next).bottom, lessThanOrEqualTo(size.height));
      expect(_next.hitTestable(), findsOneWidget, reason: '$size $scale');
      // 箭頭列維持一行高，不擠掉卡片。
      expect(tester.getRect(_next).top, greaterThan(size.height - 76));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('rotating during a move lands on the right card', (tester) async {
    _allowMotion(tester);
    await _open(tester, 60);
    for (var i = 0; i < 30; i++) {
      await tester.tap(_next);
      await tester.pump(const Duration(milliseconds: 20));
    }
    tester.view.physicalSize = const Size(812, 375);
    await _wait(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('31 / 60'), findsOneWidget);
    expect(_card(tester, 30).center.dx, closeTo(406, 1));
  });

  testWidgets('screen readers get only the centred card', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, 3);
    expect(find.semantics.byLabel(RegExp('ダジャレ1')), findsOne);
    expect(find.semantics.byLabel(RegExp('ダジャレ2')), findsNothing);
    expect(find.bySemanticsLabel('3まいのうち、1まいめ'), findsOneWidget);
    expect(find.byTooltip('つぎのダジャレ'), findsOneWidget);
    await tester.tap(_next);
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel(RegExp('ダジャレ1')), findsNothing);
    expect(find.semantics.byLabel(RegExp('ダジャレ2')), findsOne);
    expect(
      tester.getSemantics(find.bySemanticsLabel('3まいのうち、2まいめ')),
      isSemantics(isLiveRegion: true),
    );
    semantics.dispose();
  });

  testWidgets('only nearby cards are built for 100 entries', (tester) async {
    await _open(tester, 100);
    expect(find.textContaining('たのしいね').evaluate().length, lessThan(5));
  });
}
