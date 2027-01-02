// 図鑑捲動的每幀耗時量測。只用合成資料，不連 Firebase，也不呼叫 AI。
//
// 編譯：flutter build ios --profile --target tool/collection_scroll_perf.dart
// 結果以 PERF_RESULT 開頭印到 console，結束時印出 PERF_DONE。
import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:dajare_app/models/dajare_entry.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:dajare_app/theme/magic_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

const _rounds = 5;
const _dragsPerDirection = 6;
const _dragDistance = 450.0;
const _dragDuration = Duration(milliseconds: 300);
const _pauseAfterDrag = Duration(milliseconds: 500);
const _frameBudgetMs = 16.7;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildMagicTheme(),
      home: CollectionScreen(loadEntries: () async => _entries),
    ),
  );
  unawaited(_measure());
}

Future<void> _measure() async {
  try {
    await Future<void>.delayed(const Duration(seconds: 3));
    await _scrollDownAndUp(); // 暖機，不計入結果。

    for (var round = 1; round <= _rounds; round++) {
      final timings = <FrameTiming>[];
      void collect(List<FrameTiming> values) => timings.addAll(values);

      // 每幀數據會分批延後送達，所以開始前和結束後都要等待。
      await Future<void>.delayed(const Duration(seconds: 1));
      WidgetsBinding.instance.addTimingsCallback(collect);
      final maxOffset = await _scrollDownAndUp();
      await Future<void>.delayed(const Duration(seconds: 1));
      WidgetsBinding.instance.removeTimingsCallback(collect);

      if (timings.isEmpty) throw StateError('沒有收到每幀數據');
      _report({
        'round': round,
        'maxOffset': maxOffset.round(),
        'frames': timings.length,
        'build': _summary(timings.map((t) => t.buildDuration)),
        'raster': _summary(timings.map((t) => t.rasterDuration)),
      });
    }
    debugPrint('PERF_DONE');
  } catch (error) {
    debugPrint('PERF_ERROR $error');
  }
}

void _report(Map<String, Object> result) =>
    debugPrint('PERF_RESULT ${jsonEncode(result)}');

/// 捲到下方再捲回，回傳捲到的最大位置。
Future<double> _scrollDownAndUp() async {
  final list = _findList();
  final box = list.context.findRenderObject()! as RenderBox;
  final center = box.localToGlobal(box.size.center(Offset.zero));
  var maxOffset = 0.0;

  for (final direction in [-1, 1]) {
    for (var i = 0; i < _dragsPerDirection; i++) {
      await _drag(center, direction * _dragDistance);
      await Future<void>.delayed(_pauseAfterDrag);
      if (list.position.pixels > maxOffset) maxOffset = list.position.pixels;
    }
  }
  if (maxOffset <= 0) throw StateError('列表沒有捲動');
  return maxOffset;
}

int _pointer = 0;

/// 以手指事件拖曳，位置依實際經過的時間計算，掉幀時速度也不變。
Future<void> _drag(Offset center, double dy) async {
  final gestures = GestureBinding.instance;
  final start = center - Offset(0, dy / 2);
  final pointer = ++_pointer;
  final clock = Stopwatch()..start();
  var last = start;

  gestures.handlePointerEvent(
    PointerDownEvent(pointer: pointer, position: start),
  );
  while (clock.elapsed < _dragDuration) {
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
    final time = clock.elapsed;
    final progress = (time.inMicroseconds / _dragDuration.inMicroseconds).clamp(
      0.0,
      1.0,
    );
    final next = start + Offset(0, dy * progress);
    gestures.handlePointerEvent(
      PointerMoveEvent(
        pointer: pointer,
        timeStamp: time,
        position: next,
        delta: next - last,
      ),
    );
    last = next;
  }
  gestures.handlePointerEvent(
    PointerUpEvent(pointer: pointer, timeStamp: clock.elapsed, position: last),
  );
}

ScrollableState _findList() {
  ScrollableState? found;
  void visit(Element element, bool insideList) {
    if (found != null) return;
    final inside =
        insideList || element.widget.key == const Key('collection_list');
    if (inside && element is StatefulElement) {
      final state = element.state;
      if (state is ScrollableState) {
        found = state;
        return;
      }
    }
    element.visitChildren((child) => visit(child, inside));
  }

  visit(WidgetsBinding.instance.rootElement!, false);
  return found ?? (throw StateError('找不到図鑑列表'));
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

final _entries = [
  for (var i = 0; i < 100; i++)
    DajareEntry(
      submittedText: 'ふとんがふっとんだ ${i + 1}',
      isDajare: true,
      score: 50 + i % 50,
      level: const ['cold', 'good', 'laugh', 'genius', 'legend'][i % 5],
      word1: 'ふとん',
      word2: 'ふっとんだ',
      comment: '音がそっくりで楽しいね！つぎのダジャレも聞かせてね！',
      createdAt: DateTime(2027, 1, 1).subtract(Duration(days: i)),
    ),
];
