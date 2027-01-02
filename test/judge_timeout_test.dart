import 'dart:async';

import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

const _late = DajareResult(
  isDajare: true,
  score: 11,
  word1: 'a',
  word2: 'b',
  comment: 'おそい',
  level: 'cold',
);
const _second = DajareResult(
  isDajare: true,
  score: 88,
  word1: 'パンダ',
  word2: 'パンだ',
  comment: 'いいね！',
  level: 'genius',
);

const _error = 'うまくできなかったみたい。もういちどためしてみてね！';
final _judging = find.text('ダジャレチェック中！');
final _judge = find.byKey(const Key('judge_button'));

void main() {
  useHomeTestSetup();

  /// 送出判定；每次呼叫的回應都由測試控制。
  Future<List<Completer<DajareResult>>> submit(WidgetTester tester) async {
    final requests = <Completer<DajareResult>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          judgeDajare: (_) {
            requests.add(Completer());
            return requests.last.future;
          },
        ),
      ),
    );
    await tester.ensureVisible(find.text('今日のお題'));
    await tester.tap(find.text('今日のお題'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('ダジャレを作る'));
    await tester.tap(find.text('ダジャレを作る'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dajare_input')), 'パンダがパンだ');
    await tester.tap(_judge);
    await tester.pump();
    return requests;
  }

  testWidgets('waits 35 seconds, then returns to the mirror without retrying', (
    tester,
  ) async {
    final requests = await submit(tester);
    await tester.pump(const Duration(seconds: 34));
    expect(_judging, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(_judging, findsNothing);
    expect(find.text(_error), findsOneWidget);
    expect(find.text('パンダがパンだ'), findsOneWidget);
    expect(find.byKey(const Key('input_topic_word')), findsOneWidget);

    await tester.pump(const Duration(minutes: 2));
    expect(requests, hasLength(1));
  });

  for (final succeeds in [true, false]) {
    final response = succeeds ? 'success' : 'failure';

    testWidgets('a late $response leaves the mirror unchanged', (tester) async {
      final requests = await submit(tester);
      await tester.pump(judgeTimeout);
      await tester.enterText(find.byKey(const Key('dajare_input')), 'つぎ');
      succeeds
          ? requests.single.complete(_late)
          : requests.single.completeError(Exception('late'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('つぎ'), findsOneWidget);
      expect(find.text(_error), findsOneWidget);
      expect(find.text('11点'), findsNothing);
    });

    testWidgets('a late $response does not affect the next judgment', (
      tester,
    ) async {
      final requests = await submit(tester);
      await tester.pump(judgeTimeout);
      await tester.pump();
      await tester.tap(_judge);
      await tester.pump();
      expect(requests, hasLength(2));

      succeeds
          ? requests.first.complete(_late)
          : requests.first.completeError(Exception('late'));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(_judging, findsOneWidget);

      requests.last.complete(_second);
      await tester.pumpAndSettle();
      expect(find.text('88点'), findsOneWidget);
      expect(find.text('11点'), findsNothing);
    });
  }
}
