// 變身動畫 30 秒與五種反應各兩次的效能量測，Character A、B 使用相同條件。
// 使用假的判定回應，不連 Firebase，也不呼叫 AI。
//
// 打包：tool/perf_build.sh judging_perf
// 結果以 PERF_RESULT 開頭印到 console，結束時印出 PERF_DONE。
import 'dart:async';

import 'package:dajare_app/models/character_presentation.dart';
import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/services/character_settings.dart';
import 'package:dajare_app/services/sound_settings.dart';
import 'package:flutter/material.dart';

import 'perf_support.dart';

final _longWait = Duration(seconds: trial ? 15 : 30);
const _shortWait = Duration(seconds: 2);
const _startPhase = Duration(seconds: 3);
const _levels = ['cold', 'good', 'laugh', 'genius', 'legend'];

/// 先測的角色沒有暖機，所以另一次執行要設定 `PERF_ORDER=ba` 對調順序。
final _characters = environment('PERF_ORDER') == 'ba'
    ? CharacterId.values.reversed.toList()
    : CharacterId.values;

var _wait = _longWait;
var _level = _levels.first;

/// 假結果回傳的時刻，用來區分變身動畫與結果畫面。
void Function()? _onResponse;

Future<void> main() => runPerf(
  home: const HomeScreen(judgeDajare: _fakeJudge),
  // 只寫入計測用 app 自己的設定。
  prepare: () async {
    await CharacterSettings.instance.select(_characters.first);
    await SoundSettings.instance.setEnabled(true);
  },
  settings: () => {
    'order': [for (final character in _characters) character.name],
    'sound': SoundSettings.instance.enabled.value,
  },
  measure: () async {
    for (final character in _characters) {
      await _measureCharacter(character);
    }
    await Future<void>.delayed(const Duration(seconds: 5));
    report('end', memory());
  },
);

Future<DajareResult> _fakeJudge(String text) async {
  await Future<void>.delayed(_wait);
  _onResponse?.call();
  return DajareResult(
    isDajare: true,
    score: 80,
    word1: 'ふとん',
    word2: 'ふっとんだ',
    comment: '音がそっくりで楽しいね！',
    level: _level,
  );
}

Future<void> _measureCharacter(CharacterId character) async {
  await CharacterSettings.instance.select(character);
  await Future<void>.delayed(const Duration(seconds: 2));
  report('before', {'character': character.name, ...await _memory(character)});

  await _measureTransformation(character);
  for (final occurrence in trial ? [1] : [1, 2]) {
    for (final level in trial ? _levels.take(2) : _levels) {
      await _measureJudgment(character, level, occurrence);
    }
  }
}

/// 前 3 秒（載入動畫影格）與之後的穩定循環分開記錄。
Future<void> _measureTransformation(CharacterId character) async {
  _wait = _longWait;
  _level = _levels.first;
  final response = Completer<void>();
  Recording? loop;
  _onResponse = () {
    loop?.stop();
    response.complete();
  };

  final start = Recording();
  await _submit();
  await Future<void>.delayed(_startPhase);
  start.stop();
  loop = Recording();
  await Future<void>.delayed(const Duration(seconds: 10));
  final during = await _memory(character);
  await response.future;
  await waitFor('result_comment');

  for (final (phase, recording) in [
    ('transformationStart', start),
    ('transformationLoop', loop),
  ]) {
    report(phase, {
      'character': character.name,
      ...await recording.summarize(continuous: !reduceMotion),
      if (phase == 'transformationLoop') ...during,
    });
  }
  await _tryAgain();
}

/// [occurrence] 是這次執行中第幾次出現，第 1 次包含載入立繪。
/// 變身的測試已顯示過一次 `cold`，所以 `cold` 的第 1 次不是真正的首次載入。
Future<void> _measureJudgment(
  CharacterId character,
  String level,
  int occurrence,
) async {
  _wait = _shortWait;
  _level = level;
  final portrait = CharacterPresentation.assetPath(
    character,
    CharacterPresentation.reactionForLevel(level),
  );
  final wasCached = await _isCached(portrait);
  final response = Completer<Recording>();
  _onResponse = () => response.complete(Recording());

  await _submit();
  final result = await response.future;
  await waitFor('result_comment');
  await Future<void>.delayed(const Duration(milliseconds: 500));
  result.stop();
  final shown = await _memory(character);
  report('result', {
    'character': character.name,
    'level': level,
    'occurrence': occurrence,
    'portraitWasCached': wasCached,
    ...await result.summarize(continuous: !reduceMotion),
    ...shown,
  });
  await _tryAgain();
}

Future<void> _submit() async {
  final input = await waitFor('dajare_input');
  (input.widget as TextField).controller!.text = 'ふとんがふっとんだ';
  await tap('judge_button');
}

Future<void> _tryAgain() async {
  await tap('try_again_button');
  await waitUntil(() => find('try_again_button') == null, '返回首頁');
  await Future<void>.delayed(const Duration(milliseconds: 500));
}

Future<Map<String, Object?>> _memory(CharacterId character) async => {
  ...memory(),
  'cachedFrames': await _cachedJudgingFrames(character),
};

/// 判定動畫的 48 格中，還留在圖片快取裡的數量。
Future<int> _cachedJudgingFrames(CharacterId character) async {
  var count = 0;
  for (var i = 0; i < CharacterPresentation.judgingFrameCount(character); i++) {
    if (await _isCached(CharacterPresentation.judgingFramePath(character, i))) {
      count++;
    }
  }
  return count;
}

Future<bool> _isCached(String path) async {
  final key = await AssetImage(path).obtainKey(ImageConfiguration.empty);
  return PaintingBinding.instance.imageCache.statusForKey(key).keepAlive;
}
