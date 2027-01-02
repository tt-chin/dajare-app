import 'package:dajare_app/models/daily_topic.dart';
import 'package:dajare_app/screens/daily_topic_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_setup.dart';

const testTopic = DailyTopic(
  category: 'どうぶつ',
  word: 'ねこ',
  description: 'かわいいどうぶつの名前で考えてみよう！',
);

void main() {
  useHomeTestSetup();

  testWidgets('shows topic, category, description, and one-step hint', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: DailyTopicScreen(topic: testTopic)),
    );

    expect(find.text('今日のお題'), findsOneWidget);
    expect(find.text('どうぶつ'), findsOneWidget);
    expect(find.text('ねこ'), findsOneWidget);
    expect(find.text(testTopic.description), findsOneWidget);
    expect(find.byKey(const Key('daily_topic_hint')), findsNothing);

    await tester.tap(find.text('ヒントをみる'));
    await tester.pump();

    expect(find.text(testTopic.hint), findsOneWidget);
    expect(find.textContaining('ねこが寝込んだ'), findsNothing);
  });

  testWidgets('returns the topic word to the screen that opened it', (
    tester,
  ) async {
    String? word;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => word = await Navigator.of(context).push(
              MaterialPageRoute<String>(
                builder: (_) => const DailyTopicScreen(topic: testTopic),
              ),
            ),
            child: const Text('ひらく'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ひらく'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ダジャレを作る'));
    await tester.pumpAndSettle();

    expect(find.byType(DailyTopicScreen), findsNothing);
    expect(word, 'ねこ');
  });
}
