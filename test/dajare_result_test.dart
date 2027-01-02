import 'package:dajare_app/models/dajare_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a normalized backend result', () {
    final result = DajareResult.fromMap({
      'isDajare': true,
      'score': 92,
      'word1': 'パンダ',
      'word2': 'パンだ',
      'comment': '音がそっくりで楽しいね！',
      'level': 'genius',
    });

    expect(result.isDajare, isTrue);
    expect(result.score, 92);
    expect(result.level, 'genius');
  });

  test('rejects a non-normalized backend result', () {
    expect(
      () => DajareResult.fromMap({
        'isDajare': true,
        'score': 92,
        'word1': 'パンダ',
        'word2': 'パンだ',
        'comment': '音がそっくりで楽しいね！',
        'level': 'model-controlled-level',
      }),
      throwsFormatException,
    );
  });

  test('reads the notice, and only redirect keeps the input', () {
    DajareResult parse(Object? notice) => DajareResult.fromMap({
      'isDajare': false,
      'score': 0,
      'word1': '',
      'word2': '',
      'comment': 'もどってね',
      'level': 'cold',
      'notice': ?notice,
    });

    expect(parse(null).notice, isNull);
    expect(parse(null).keepsInput, isTrue);
    expect(parse('redirect').keepsInput, isTrue);
    // 不認識的值也是提示，而且不保留輸入。
    for (final notice in ['care', 'privacy', 'future', 1]) {
      expect(parse(notice).notice, '$notice');
      expect(parse(notice).keepsInput, isFalse);
    }
  });
}
