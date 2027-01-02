// 図鑑左右滑動的效能量測：100 筆合成資料，從第一張滑到最後一張再滑回來。
// 不連 Firebase，也不呼叫 AI；結果不包含 Firestore 的載入時間。
//
// 打包：tool/perf_build.sh collection_scroll_perf
// 結果以 PERF_RESULT 開頭印到 console，結束時印出 PERF_DONE。
import 'dart:async';

import 'package:dajare_app/models/dajare_entry.dart';
import 'package:dajare_app/screens/collection_screen.dart';
import 'package:flutter/material.dart';

import 'perf_support.dart';

final _entryCount = trial ? 10 : 100;

/// 第 1 輪沒有暖機，要和之後的輪次分開看。
final _rounds = trial ? 1 : 3;
const _dragDuration = Duration(milliseconds: 200);
const _pauseAfterDrag = Duration(milliseconds: 500);

Future<void> main() => runPerf(
  home: CollectionScreen(loadEntries: () async => _entries),
  settings: () => {'entries': _entryCount, 'rounds': _rounds},
  measure: _measure,
);

Future<void> _measure() async {
  final carousel = await waitFor('collection_carousel');
  final controller = (carousel.widget as PageView).controller!;
  final width = (carousel.findRenderObject()! as RenderBox).size.width;
  final center = centerOf(carousel);

  /// 一次滑一張，和孩子翻卡片的方式相同。
  Future<void> swipe(int step) async {
    final target = controller.page!.round() + step;
    final distance = Offset(-step * width * .5, 0);
    await drag(center - distance / 2, distance, _dragDuration);
    await Future<void>.delayed(_pauseAfterDrag);
    // 畫面變慢時可能還沒停下來；要等它停止，不能因此中斷量測。
    await waitUntil(
      () => !controller.position.isScrollingNotifier.value,
      '卡片停止',
    );
    if ((controller.page! - target).abs() > .01) {
      throw StateError('應停在第 ${target + 1} 張，實際為 ${controller.page! + 1}');
    }
  }

  report('before', memory());
  for (var round = 1; round <= _rounds; round++) {
    for (final step in [1, -1]) {
      final from = controller.page!.round() + 1;
      final recording = Recording();
      for (var i = 1; i < _entryCount; i++) {
        await swipe(step);
      }
      recording.stop();
      report('scroll', {
        'round': round,
        'from': from,
        'to': controller.page!.round() + 1,
        'pixels': controller.position.pixels.round(),
        'maxPixels': controller.position.maxScrollExtent.round(),
        // 背景的星星會持續更新畫面；減少動畫時則會靜止。
        ...await recording.summarize(continuous: !reduceMotion),
        ...memory(),
      });
    }
  }
}

final _entries = [
  for (var i = 0; i < _entryCount; i++)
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
