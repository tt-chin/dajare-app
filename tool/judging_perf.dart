// 變身動畫 30 秒與連續判定 10 次的效能量測。
// 使用假的判定回應，不連 Firebase，也不呼叫 AI。
//
// 編譯：flutter build ios --profile --target tool/judging_perf.dart
// 結果以 PERF_RESULT 開頭印到 console，結束時印出 PERF_DONE。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:dajare_app/models/character_presentation.dart';
import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/home_screen.dart';
import 'package:dajare_app/services/character_settings.dart';
import 'package:dajare_app/services/sound_settings.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/background_music.dart';
import 'package:dajare_app/widgets/reduce_motion_scope.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

const _longWait = Duration(seconds: 30);
const _shortWait = Duration(seconds: 2);
const _startPhase = Duration(seconds: 3);
const _judgments = 10;
const _levels = ['cold', 'good', 'laugh', 'genius', 'legend'];
const _frameBudgetMs = 16.7;

final _frames = <FrameTiming>[];
var _wait = _longWait;
var _level = _levels.first;

/// 假結果回傳的時刻，用來開始記錄結果畫面。
void Function()? _onResponse;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await CharacterSettings.instance.load();
  await SoundSettings.instance.load();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildMagicTheme(),
      builder: (context, child) =>
          ReduceMotionScope(child: BackgroundMusic(child: child!)),
      home: const HomeScreen(judgeDajare: _fakeJudge),
    ),
  );
  unawaited(_measure());
}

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

Future<void> _measure() async {
  try {
    WidgetsBinding.instance.addTimingsCallback(_frames.addAll);
    await Future<void>.delayed(const Duration(seconds: 4));
    final features =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    _report('settings', {
      'character': CharacterSettings.instance.selected.value.name,
      'sound': SoundSettings.instance.enabled.value,
      'reduceMotion': features.reduceMotion || features.disableAnimations,
      'imageCacheLimitMB': _mb(
        PaintingBinding.instance.imageCache.maximumSizeBytes,
      ),
    });
    _report('before', await _memory());

    await _measureTransformation();
    await _tryAgain();
    _report('afterTransformation', await _memory());

    _wait = _shortWait;
    for (var i = 0; i < _judgments; i++) {
      await _measureJudgment(i);
    }
    await Future<void>.delayed(const Duration(seconds: 5));
    _report('end', await _memory());
    debugPrint('PERF_DONE');
  } catch (error) {
    debugPrint('PERF_ERROR $error');
  }
}

/// 前 3 秒（載入動畫影格）與之後的穩定循環分開記錄。
Future<void> _measureTransformation() async {
  _onResponse = null;
  _frames.clear();
  await _submit();
  await Future<void>.delayed(_startPhase);
  _report('transformationStart', {..._frameSummary(), ...await _memory()});
  _frames.clear();
  await Future<void>.delayed(
    _longWait - _startPhase - const Duration(seconds: 1),
  );
  _report('transformation', {..._frameSummary(), ...await _memory()});
  await _waitFor('result_comment');
}

Future<void> _measureJudgment(int index) async {
  _level = _levels[index % _levels.length];
  final cachedBefore = await _cachedJudgingFrames();
  // 每幀數據約延遲 0.1 秒送達，所以開頭會混入少量變身動畫的影格。
  _onResponse = _frames.clear;
  await _submit();
  await Future<void>.delayed(_shortWait ~/ 2);
  final judging = await _memory();
  await _waitFor('result_comment');
  await Future<void>.delayed(const Duration(milliseconds: 500));
  final result = _frameSummary();
  await _tryAgain();
  _report('judgment', {
    'n': index + 1,
    'level': _level,
    'cachedFramesBefore': cachedBefore,
    'judgingRssMB': judging['rssMB']!,
    'result': result,
    'home': await _memory(),
  });
}

Future<void> _submit() async {
  final input = _find('dajare_input');
  (input!.widget as TextField).controller!.text = 'ふとんがふっとんだ';
  await _tap('judge_button');
}

Future<void> _tryAgain() async {
  await _tap('try_again_button');
  final clock = Stopwatch()..start();
  while (_find('try_again_button') != null) {
    _checkTimeout(clock, '返回首頁');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  await Future<void>.delayed(const Duration(milliseconds: 500));
}

int _pointer = 0;

Future<void> _tap(String key) async {
  final element = await _waitFor(key);
  await Scrollable.maybeOf(
    element,
  )?.position.ensureVisible(element.findRenderObject()!, alignment: .5);
  await WidgetsBinding.instance.endOfFrame;
  final box = element.findRenderObject()! as RenderBox;
  final center = box.localToGlobal(box.size.center(Offset.zero));
  final pointer = ++_pointer;
  final gestures = GestureBinding.instance;
  gestures.handlePointerEvent(
    PointerDownEvent(pointer: pointer, position: center),
  );
  await Future<void>.delayed(const Duration(milliseconds: 50));
  gestures.handlePointerEvent(
    PointerUpEvent(pointer: pointer, position: center),
  );
}

Future<Element> _waitFor(String key) async {
  final clock = Stopwatch()..start();
  while (true) {
    final element = _find(key);
    if (element != null) return element;
    _checkTimeout(clock, key);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void _checkTimeout(Stopwatch clock, String step) {
  if (clock.elapsed > const Duration(seconds: 10)) {
    throw StateError('等不到：$step');
  }
}

Element? _find(String key) {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (element.widget.key == Key(key)) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  visit(WidgetsBinding.instance.rootElement!);
  return found;
}

Future<Map<String, num>> _memory() async {
  final cache = PaintingBinding.instance.imageCache;
  return {
    'rssMB': _mb(ProcessInfo.currentRss),
    'imageCacheMB': _mb(cache.currentSizeBytes),
    'cachedImages': cache.currentSize,
    'cachedFrames': await _cachedJudgingFrames(),
  };
}

/// 判定動畫的 48 格中，還留在圖片快取裡的數量。
Future<int> _cachedJudgingFrames() async {
  final character = CharacterSettings.instance.selected.value;
  var count = 0;
  for (var i = 0; i < CharacterPresentation.judgingFrameCount(character); i++) {
    final key = await AssetImage(
      CharacterPresentation.judgingFramePath(character, i),
    ).obtainKey(ImageConfiguration.empty);
    if (PaintingBinding.instance.imageCache.statusForKey(key).keepAlive) {
      count++;
    }
  }
  return count;
}

double _mb(int bytes) => (bytes / 1048576 * 10).round() / 10;

Map<String, Object> _frameSummary() {
  final frames = [..._frames];
  if (frames.isEmpty) throw StateError('沒有收到每幀數據');
  return {
    'frames': frames.length,
    'build': _summary(frames.map((f) => f.buildDuration)),
    'raster': _summary(frames.map((f) => f.rasterDuration)),
  };
}

Map<String, num> _summary(Iterable<Duration> durations) {
  final ms = [for (final d in durations) d.inMicroseconds / 1000]..sort();
  double round2(double value) => (value * 100).round() / 100;
  return {
    'avg': round2(ms.reduce((a, b) => a + b) / ms.length),
    'p99': round2(ms[(ms.length * 0.99).floor().clamp(0, ms.length - 1)]),
    'max': round2(ms.last),
    'overBudget': ms.where((value) => value > _frameBudgetMs).length,
  };
}

void _report(String phase, Map<String, Object> data) =>
    debugPrint('PERF_RESULT ${jsonEncode({'phase': phase, ...data})}');
