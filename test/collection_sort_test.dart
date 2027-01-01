import 'package:dajare_app/models/dajare_entry.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/powder_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

final _sort = find.byKey(const Key('collection_sort'));
final _next = find.byKey(const Key('collection_next'));
final _previous = find.byKey(const Key('collection_previous'));
final _carousel = find.byKey(const Key('collection_carousel'));

DajareEntry _entry(String text, int score, int day) => DajareEntry(
  submittedText: text,
  isDajare: true,
  score: score,
  level: 'laugh',
  word1: '',
  word2: '',
  comment: 'たのしいね！',
  createdAt: DateTime(2026, 12).add(Duration(days: day)),
);

/// 依新到舊，與 Firestore 查詢的順序相同。B1、B2 的分數與日期都相同。
final _mixed = [
  _entry('A', 50, 9),
  _entry('B1', 80, 8),
  _entry('B2', 80, 8),
  _entry('C', 95, 7),
  _entry('D', 80, 6),
  _entry('E', 50, 5),
];

Future<void> _open(
  WidgetTester tester,
  List<DajareEntry> entries, {
  double textScale = 1,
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
      home: CollectionScreen(loadEntries: () async => entries),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void _allowMotion(WidgetTester tester) =>
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();

/// 星星會一直循環，動畫開啟時不能用 pumpAndSettle。
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(_sort);
  await _wait(tester);
  await tester.tap(find.text(label).last);
  await _wait(tester);
}

/// 直接選取而不等選單動畫，用來模擬卡片還在移動時就切換。
void _chooseNow(WidgetTester tester, String name) {
  final dynamic button = tester.widget(
    find.ancestor(
      of: _sort,
      matching: find.byWidgetPredicate((widget) => widget is PopupMenuButton),
    ),
  );
  final dynamic item = (button.itemBuilder(tester.element(_sort)) as List)
      .firstWhere((dynamic item) => item.key == Key('collection_sort_$name'));
  button.onSelected(item.value);
}

void _expectCard(WidgetTester tester, int index, String text) {
  final card = find.byKey(Key('collection_entry_$index'));
  expect(
    find.descendant(of: card, matching: find.text(text)),
    findsOneWidget,
    reason: '$index: $text',
  );
  expect(
    tester.getRect(card).center.dx,
    closeTo(tester.view.physicalSize.width / 2, 1),
  );
}

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<PowderButton>(button).onPressed != null;

void main() {
  useHomeTestSetup();

  for (final (label, order) in [
    ('新しい順', ['A', 'B1', 'B2', 'C', 'D', 'E']),
    ('古い順', ['E', 'D', 'C', 'B1', 'B2', 'A']),
    ('点数が高い順', ['C', 'B1', 'B2', 'D', 'A', 'E']),
    ('点数が低い順', ['A', 'E', 'B1', 'B2', 'D', 'C']),
  ]) {
    testWidgets('$label sorts every card', (tester) async {
      await _open(tester, _mixed);
      await _choose(tester, label);
      expect(find.text('並び替え：$label'), findsOneWidget);
      for (var i = 0; i < order.length; i++) {
        expect(find.text('${i + 1} / 6'), findsOneWidget);
        _expectCard(tester, i, order[i]);
        if (i < order.length - 1) {
          await tester.tap(_next);
          await tester.pumpAndSettle();
        }
      }
      expect(_enabled(tester, _next), isFalse);
    });
  }

  testWidgets('starts with newest first and marks the current choice', (
    tester,
  ) async {
    await _open(tester, _mixed);
    expect(find.text('並び替え：新しい順'), findsOneWidget);
    await _choose(tester, '点数が高い順');
    await tester.tap(_sort);
    await _wait(tester);
    final checked = tester
        .widgetList<PopupMenuEntry<Object?>>(
          find.byWidgetPredicate((widget) => widget is CheckedPopupMenuItem),
        )
        .where((item) => (item as CheckedPopupMenuItem).checked);
    expect(checked.single.key, const Key('collection_sort_highestScore'));
    await tester.tapAt(const Offset(5, 400));
    await _wait(tester);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, _mixed);
    expect(find.text('並び替え：新しい順'), findsOneWidget);
  });

  testWidgets('sorting returns to the first card for everyone', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, _mixed);
    for (var i = 0; i < 5; i++) {
      await tester.tap(_next);
      await tester.pumpAndSettle();
    }
    expect(_enabled(tester, _next), isFalse);
    await _choose(tester, '点数が高い順');
    expect(find.text('1 / 6'), findsOneWidget);
    _expectCard(tester, 0, 'C');
    expect(_enabled(tester, _previous), isFalse);
    expect(_enabled(tester, _next), isTrue);
    expect(find.bySemanticsLabel('6まいのうち、1まいめ'), findsOneWidget);
    expect(find.semantics.byLabel(RegExp('95点')), findsOne);
    expect(find.semantics.byLabel(RegExp('80点')), findsNothing);
    expect(
      tester.getSemantics(find.text('並び替え：点数が高い順')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    semantics.dispose();
  });

  testWidgets('choosing the same order keeps the current card', (tester) async {
    await _open(tester, _mixed);
    await tester.tap(_next);
    await tester.pumpAndSettle();
    await _choose(tester, '新しい順');
    expect(find.text('2 / 6'), findsOneWidget);
  });

  testWidgets('sorting during arrow moves stays on the first card', (
    tester,
  ) async {
    _allowMotion(tester);
    await _open(tester, _mixed);
    for (var i = 0; i < 3; i++) {
      await tester.tap(_next);
      await tester.pump(const Duration(milliseconds: 40));
    }
    _chooseNow(tester, 'highestScore');
    await tester.pump();
    expect(find.text('1 / 6'), findsOneWidget);
    await _wait(tester);
    expect(find.text('1 / 6'), findsOneWidget);
    _expectCard(tester, 0, 'C');
    // 之後的箭頭與滑動仍正常計數。
    await tester.tap(_next);
    await _wait(tester);
    expect(find.text('2 / 6'), findsOneWidget);
    await tester.fling(_carousel, const Offset(-200, 0), 800);
    await _wait(tester);
    expect(find.text('3 / 6'), findsOneWidget);
    _expectCard(tester, 2, 'B2');
  });

  testWidgets('sorting during a fling and switching quickly', (tester) async {
    _allowMotion(tester);
    await _open(tester, _mixed);
    await tester.fling(_carousel, const Offset(-200, 0), 800);
    await tester.pump(const Duration(milliseconds: 40));
    for (final name in ['oldest', 'highestScore', 'lowestScore', 'oldest']) {
      _chooseNow(tester, name);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _wait(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('1 / 6'), findsOneWidget);
    _expectCard(tester, 0, 'E');
  });

  testWidgets('a new first card starts at its top', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    await _open(tester, [_entry('あ' * 80, 50, 2), _entry('い' * 80, 90, 1)]);
    final card = find.byKey(const Key('collection_entry_0'));
    ScrollPosition position() => tester
        .state<ScrollableState>(
          find.descendant(of: card, matching: find.byType(Scrollable)),
        )
        .position;
    await tester.drag(card, const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(position().pixels, greaterThan(0));
    _chooseNow(tester, 'highestScore');
    await tester.pumpAndSettle();
    _expectCard(tester, 0, 'い' * 80);
    expect(position().pixels, 0);
  });

  testWidgets('one entry and 100 entries can be sorted', (tester) async {
    await _open(tester, [_entry('ひとつ', 70, 1)]);
    await _choose(tester, '点数が低い順');
    expect(find.text('1 / 1'), findsOneWidget);
    _expectCard(tester, 0, 'ひとつ');
    expect(_enabled(tester, _next), isFalse);
    await tester.pumpWidget(const SizedBox());

    await _open(tester, [
      for (var i = 0; i < 100; i++) _entry('ダジャレ$i', i, 100 - i),
    ]);
    await _choose(tester, '点数が高い順');
    expect(find.text('1 / 100'), findsOneWidget);
    _expectCard(tester, 0, 'ダジャレ99');
  });

  // List.sort 在 32 筆以內剛好是穩定的，要超過才測得出來。
  for (final name in ['oldest', 'highestScore', 'lowestScore']) {
    testWidgets('$name keeps the order of 100 identical scores and dates', (
      tester,
    ) async {
      await _open(tester, [
        for (var i = 0; i < 100; i++) _entry('ダジャレ$i', 80, 1),
      ]);
      _chooseNow(tester, name);
      await tester.pumpAndSettle();
      for (var i = 0; i < 100; i++) {
        _expectCard(tester, i, 'ダジャレ$i');
        if (i < 99) {
          await tester.tap(_next);
          await tester.pumpAndSettle();
        }
      }
    });
  }

  testWidgets('rotating with the menu open still sorts correctly', (
    tester,
  ) async {
    _allowMotion(tester);
    await _open(tester, _mixed);
    for (var i = 0; i < 3; i++) {
      await tester.tap(_next);
      await _wait(tester);
    }
    await tester.tap(_sort);
    await _wait(tester);
    tester.view.physicalSize = const Size(812, 375);
    await _wait(tester);
    await tester.tap(find.byKey(const Key('collection_sort_highestScore')));
    await _wait(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('1 / 6'), findsOneWidget);
    _expectCard(tester, 0, 'C');
    expect(_enabled(tester, _previous), isFalse);
    await tester.tap(_next);
    await _wait(tester);
    expect(find.text('2 / 6'), findsOneWidget);
    _expectCard(tester, 1, 'B1');
  });

  testWidgets('every option is reachable on small screens and large text', (
    tester,
  ) async {
    for (final (size, scale) in [
      (const Size(375, 812), 1.0),
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 3.0),
      (const Size(812, 375), 1.0),
      (const Size(812, 375), 3.0),
    ]) {
      tester.view.physicalSize = size;
      await _open(tester, _mixed, textScale: scale);
      final reason = '$size $scale';
      // 大字時說明較長，先像孩子一樣往上滑，露出按鈕。
      for (var i = 0; i < 10 && _sort.hitTestable().evaluate().isEmpty; i++) {
        await tester.dragFrom(
          Offset(size.width / 2, tester.getRect(_next).top - 20),
          const Offset(0, -60),
        );
        await tester.pumpAndSettle();
      }
      expect(_sort.hitTestable(), findsOneWidget, reason: reason);
      final button = tester.getRect(_sort);
      expect(button.height, greaterThanOrEqualTo(48), reason: reason);
      expect(button.left, greaterThanOrEqualTo(16), reason: reason);
      expect(button.right, lessThanOrEqualTo(size.width - 16), reason: reason);
      final card = tester.getRect(find.byKey(const Key('collection_entry_0')));
      expect(card.top, greaterThanOrEqualTo(button.bottom), reason: reason);

      await tester.tap(_sort);
      await tester.pumpAndSettle();
      final last = find.byKey(const Key('collection_sort_lowestScore'));
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      expect(tester.getSize(last).height, greaterThanOrEqualTo(48));
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: reason);
      expect(find.text('並び替え：点数が低い順'), findsOneWidget, reason: reason);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('no sort button without entries or after an error', (
    tester,
  ) async {
    await _open(tester, []);
    expect(_sort, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: CollectionScreen(loadEntries: () async => throw Exception()),
      ),
    );
    await tester.pumpAndSettle();
    expect(_sort, findsNothing);
  });
}
