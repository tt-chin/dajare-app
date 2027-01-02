import 'package:dajare_app/models/dajare_entry.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

DajareEntry _entry(
  DateTime createdAt, {
  int score = 80,
  String level = 'laugh',
}) => DajareEntry(
  submittedText: 'パンダがパンだ！',
  isDajare: true,
  score: score,
  level: level,
  word1: '',
  word2: '',
  comment: 'たのしいね！',
  createdAt: createdAt,
);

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
  await tester.pumpAndSettle();
}

Finder _date(int index) => find.byKey(Key('collection_entry_date_$index'));

String _dateText(WidgetTester tester, int index) => tester
    .widget<Text>(
      find.descendant(of: _date(index), matching: find.byType(Text)),
    )
    .data!;

void main() {
  useHomeTestSetup();

  testWidgets('every sort shows the full date across years', (tester) async {
    final entries = [
      _entry(DateTime(2027, 1, 1, 9), score: 60),
      _entry(DateTime(2026, 12, 31, 23), score: 90),
      _entry(DateTime(2025, 1, 1), score: 70),
    ];
    await _open(tester, entries);
    for (final (sort, first) in [
      ('古い順', '2025年1月1日'),
      ('点数が高い順', '2026年12月31日'),
      ('点数が低い順', '2027年1月1日'),
      ('新しい順', '2027年1月1日'),
    ]) {
      await tester.tap(find.byKey(const Key('collection_sort')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(sort).last);
      await tester.pumpAndSettle();
      expect(_dateText(tester, 0), first, reason: sort);
    }
    await tester.tap(find.byKey(const Key('collection_next')));
    await tester.pumpAndSettle();
    expect(_dateText(tester, 1), '2026年12月31日');
  });

  // 電腦時區是 UTC 時，這項測試分辨不出有沒有轉換成當地時間。
  testWidgets('a saved UTC time shows the local day', (tester) async {
    for (final hour in [0, 12, 23]) {
      final utc = DateTime.utc(2026, 12, 31, hour, 30);
      final local = utc.toLocal();
      await _open(tester, [_entry(utc)]);
      expect(
        _dateText(tester, 0),
        '${local.year}年${local.month}月${local.day}日',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the date is above the score and never cut', (tester) async {
    for (final level in ['laugh', 'legend']) {
      for (final (size, scale) in [
        (const Size(375, 812), 1.0),
        (const Size(320, 568), 1.0),
        (const Size(320, 568), 3.0),
        (const Size(812, 375), 1.0),
      ]) {
        tester.view.physicalSize = size;
        await _open(tester, [
          _entry(DateTime(2026, 12, 20), level: level),
        ], textScale: scale);
        final reason = '$level $size $scale';
        expect(tester.takeException(), isNull, reason: reason);
        final date = tester.getRect(_date(0));
        final card = tester.getRect(
          find.byKey(const Key('collection_entry_0')),
        );
        expect(
          date.bottom,
          lessThan(
            tester.getRect(find.byKey(const Key('collection_score'))).top,
          ),
          reason: reason,
        );
        expect(date.left, greaterThan(card.left), reason: reason);
        expect(date.right, lessThan(card.right), reason: reason);
        final text = tester.renderObject<RenderParagraph>(
          find.text('2026年12月20日'),
        );
        expect(text.didExceedMaxLines, isFalse);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('screen readers hear the date once, without the icon', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, [_entry(DateTime(2026, 12, 20))]);
    expect(find.bySemanticsLabel(RegExp('2026年12月20日')), findsOneWidget);
    expect(
      tester
          .widget<Icon>(
            find.descendant(of: _date(0), matching: find.byType(Icon)),
          )
          .semanticLabel,
      isNull,
    );
    semantics.dispose();
  });

  testWidgets('the date keeps at least 4.5:1 contrast', (tester) async {
    await _open(tester, [_entry(DateTime(2026, 12, 20))]);
    final tag = tester.widget<DecoratedBox>(
      find.descendant(of: _date(0), matching: find.byType(DecoratedBox)),
    );
    final text = tester.renderObject<RenderParagraph>(find.text('2026年12月20日'));
    expect(
      contrast(
        text.text.style!.color!,
        (tag.decoration as BoxDecoration).color!,
      ),
      greaterThanOrEqualTo(4.5),
    );
  });
}
