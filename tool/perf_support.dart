// 兩支效能量測程式共用的部分。只供 tool/ 使用，不得由 lib/ 引用。
import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:ffi' hide Size;
import 'dart:ffi' as ffi show Size;
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:dajare_app/theme/magic_theme.dart';
import 'package:dajare_app/widgets/background_music.dart';
import 'package:dajare_app/widgets/reduce_motion_scope.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// 60Hz 螢幕每格可用的時間。
const _frameBudgetMs = 16.7;

/// 相鄰兩格的間隔超過這個值，才列為可能的停頓。
const _longGapMs = 25.0;

/// 每幀數據約每 0.1 秒（release 為 1 秒）送達一次，統計前要等它到齊。
const _timingsDelay = Duration(milliseconds: 1500);

/// 啟動時以環境變數設定，不必重新編譯。
final _forceReduceMotion = environment('PERF_REDUCE_MOTION') == '1';

/// 約 1 分鐘的試錄，只確認量測正常，數據不採用。
final trial = environment('PERF_TRIAL') == '1';

/// 只量啟動，之後等待使用者切換前後台。
final startupOnly = environment('PERF_STARTUP_ONLY') == '1';

/// 手機本身的「減少動態效果」也要算進去，和 [ReduceMotionScope] 相同。
bool get reduceMotion {
  final features =
      WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
  return _forceReduceMotion ||
      features.reduceMotion ||
      features.disableAnimations;
}

final _frames = <FrameTiming>[];
late final int _mainStart;

/// 顯示 [home]，輸出測試條件與啟動時間，再執行 [measure]。
Future<void> runPerf({
  required Widget home,
  required Future<void> Function() measure,
  Future<void> Function()? prepare,
  Map<String, Object> Function()? settings,
}) async {
  _mainStart = Timeline.now;
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.addTimingsCallback(_frames.addAll);
  await prepare?.call();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildMagicTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(disableAnimations: _forceReduceMotion ? true : null),
        child: ReduceMotionScope(child: BackgroundMusic(child: child!)),
      ),
      home: home,
    ),
  );
  try {
    await Future<void>.delayed(const Duration(seconds: 4));
    await _checkClock();
    report('settings', {
      'trial': trial,
      'commit': const String.fromEnvironment('PERF_COMMIT'),
      'flutter': const String.fromEnvironment('PERF_FLUTTER'),
      'os': Platform.operatingSystemVersion,
      'reduceMotion': reduceMotion,
      'imageCacheLimitMB': _mb(
        PaintingBinding.instance.imageCache.maximumSizeBytes,
      ),
      ...?settings?.call(),
    });
    // 從 Dart 的 main 開始計算，不含 iOS 載入程序與 Flutter 引擎啟動的時間。
    report('startup', {'mainToFirstFrameMs': _msUntilFrame(_mainStart)});
    _reportResumes();
    if (!startupOnly) await measure();
    debugPrint('PERF_DONE');
  } catch (error) {
    debugPrint('PERF_ERROR $error');
  }
}

void report(String phase, Map<String, Object?> data) =>
    debugPrint('PERF_RESULT ${jsonEncode({'phase': phase, ...data})}');

/// `Platform.environment` 在 iOS 上是空的，所以直接呼叫系統的 `getenv`。
String? environment(String name) {
  final system = DynamicLibrary.process();
  final getenv = system
      .lookupFunction<
        Pointer<Uint8> Function(Pointer<Uint8>),
        Pointer<Uint8> Function(Pointer<Uint8>)
      >('getenv');
  final key = _malloc(name.length + 1).cast<Uint8>();
  for (final (index, unit) in name.codeUnits.indexed) {
    key[index] = unit;
  }
  key[name.length] = 0;
  final value = getenv(key);
  _free(key.cast());
  if (value == nullptr) return null;
  final units = <int>[];
  while (value[units.length] != 0) {
    units.add(value[units.length]);
  }
  return String.fromCharCodes(units);
}

final _malloc = DynamicLibrary.process()
    .lookupFunction<
      Pointer<Uint32> Function(ffi.Size),
      Pointer<Uint32> Function(int)
    >('malloc');
final _free = DynamicLibrary.process()
    .lookupFunction<
      Void Function(Pointer<Uint32>),
      void Function(Pointer<Uint32>)
    >('free');

// ---- 影格 ----

/// 影格數據與 [Timeline.now] 必須使用同一個時鐘，否則時間區間沒有意義。
Future<void> _checkClock() async {
  final before = Timeline.now;
  // 減少動畫時畫面是靜止的，所以主動更新一格。
  WidgetsBinding.instance.scheduleFrame();
  await WidgetsBinding.instance.endOfFrame;
  await Future<void>.delayed(_timingsDelay);
  final after = Timeline.now;
  if (!_frames.any((frame) => _buildStart(frame) >= before) ||
      _time(_frames.last, FramePhase.rasterFinish) > after) {
    throw StateError('沒有收到每幀數據，或時鐘不一致');
  }
}

int _time(FrameTiming frame, FramePhase phase) =>
    frame.timestampInMicroseconds(phase);
int _vsync(FrameTiming frame) => _time(frame, FramePhase.vsyncStart);
int _buildStart(FrameTiming frame) => _time(frame, FramePhase.buildStart);

/// [start] 之後第一格畫面完成的時間；沒有新的影格時為 null。
double? _msUntilFrame(int start) {
  final frame = _frames
      .where((frame) => _buildStart(frame) >= start)
      .firstOrNull;
  if (frame == null) return null;
  return _round((_time(frame, FramePhase.rasterFinish) - start) / 1000);
}

/// 一段量測時間。只計算在這段時間內開始建立的影格，不受數據延遲送達影響。
class Recording {
  Recording() : _start = Timeline.now;

  final int _start;
  int? _end;

  void stop() => _end ??= Timeline.now;

  /// [continuous] 表示畫面持續更新；靜止的畫面不會產生影格，間隔沒有意義。
  Future<Map<String, Object?>> summarize({required bool continuous}) async {
    stop();
    await Future<void>.delayed(_timingsDelay);
    final frames = [
      for (final frame in _frames)
        if (_buildStart(frame) >= _start && _buildStart(frame) < _end!) frame,
    ];
    return summarizeFrames(
      frames,
      seconds: (_end! - _start) / 1000000,
      continuous: continuous,
    );
  }
}

Map<String, Object?> summarizeFrames(
  List<FrameTiming> frames, {
  required double seconds,
  required bool continuous,
}) {
  if (frames.isEmpty) {
    if (continuous) throw StateError('這段時間沒有影格');
    return {'seconds': _round(seconds), 'frames': 0};
  }
  final sorted = [...frames]..sort((a, b) => _vsync(a).compareTo(_vsync(b)));
  bool isOver(Duration time) => _ms(time) > _frameBudgetMs;
  final gaps = [
    for (var i = 1; i < sorted.length; i++)
      (_vsync(sorted[i]) - _vsync(sorted[i - 1])) / 1000,
  ];
  return {
    'seconds': _round(seconds),
    'frames': sorted.length,
    'build': _times(sorted.map((frame) => frame.buildDuration)),
    'raster': _times(sorted.map((frame) => frame.rasterDuration)),
    'buildOver': sorted.where((frame) => isOver(frame.buildDuration)).length,
    'rasterOver': sorted.where((frame) => isOver(frame.rasterDuration)).length,
    // 同一格的兩個階段都超過時只算一次。這是處理時間，不是實際掉幀數。
    'framesOver': sorted
        .where(
          (frame) =>
              isOver(frame.buildDuration) || isOver(frame.rasterDuration),
        )
        .length,
    'longGaps': continuous
        ? gaps.where((gap) => gap > _longGapMs).length
        : null,
    'maxGapMs': continuous && gaps.isNotEmpty ? _round(gaps.reduce(max)) : null,
  };
}

Map<String, double> _times(Iterable<Duration> durations) {
  final ms = durations.map(_ms).toList()..sort();
  return {
    'avg': _round(ms.reduce((a, b) => a + b) / ms.length),
    'p99': _round(ms[(ms.length * .99).ceil() - 1]),
    'max': _round(ms.last),
  };
}

double _ms(Duration duration) => duration.inMicroseconds / 1000;
double _round(double value) => (value * 100).round() / 100;

// ---- 前後台 ----

/// 每次回到前台時，輸出第一格畫面完成的時間（暖啟動）。
void _reportResumes() {
  int? shownAt;
  AppLifecycleListener(
    // 回到前台時先經過 onShow；只拉下控制中心時不會，所以不會誤記。
    onShow: () => shownAt = Timeline.now,
    onResume: () async {
      final start = shownAt;
      if (start == null) return;
      shownAt = null;
      await Future<void>.delayed(_timingsDelay);
      report('resume', {
        'shownToFirstFrameMs': _msUntilFrame(start),
        ...memory(),
      });
    },
  );
}

// ---- 記憶體 ----

/// 三個數字的範圍不同，不可互相比較：
/// - `footprintMB`：iOS 計算的 app 用量，和 Xcode 顯示的相同。
/// - `rssMB`：目前在實體記憶體中的部分，可能不含 GPU 圖片。
/// - `imageCacheMB`：Flutter 圖片快取中，解碼後的圖片大小。
Map<String, Object?> memory() {
  final cache = PaintingBinding.instance.imageCache;
  final footprint = _readFootprint();
  return {
    'footprintMB': footprint == null ? null : _mb(footprint),
    'rssMB': _mb(ProcessInfo.currentRss),
    'imageCacheMB': _mb(cache.currentSizeBytes),
    'cachedImages': cache.currentSize,
  };
}

double _mb(int bytes) => (bytes / 1048576 * 10).round() / 10;

/// 以系統的 `task_info(TASK_VM_INFO)` 讀取 physical footprint，失敗時為 null。
int? _readFootprint() {
  if (!Platform.isIOS && !Platform.isMacOS) return null;
  // `task_vm_info` 到 `phys_footprint` 為止共 38 個 32 位元欄位。
  const vmInfo = 22, fields = 38, residentAt = 4, footprintAt = 36;
  final system = DynamicLibrary.process();
  final taskInfo = system
      .lookupFunction<
        Int32 Function(Uint32, Uint32, Pointer<Uint32>, Pointer<Uint32>),
        int Function(int, int, Pointer<Uint32>, Pointer<Uint32>)
      >('task_info');
  final task = system.lookup<Uint32>('mach_task_self_').value;
  final info = _malloc((fields + 1) * 4);
  if (info == nullptr) return null;
  try {
    final count = info + fields;
    count.value = fields;
    if (taskInfo(task, vmInfo, info, count) != 0) return null;
    int read(int at) => info[at] + (info[at + 1] << 32);
    // 欄位位置正確時，同一份資料的 resident size 會接近 RSS。
    final rss = ProcessInfo.currentRss;
    if ((read(residentAt) - rss).abs() > rss * .2) return null;
    return read(footprintAt);
  } finally {
    _free(info);
  }
}

// ---- 操作畫面 ----

int _pointer = 0;

Future<void> tap(String key) async {
  final element = await waitFor(key);
  await Scrollable.maybeOf(
    element,
  )?.position.ensureVisible(element.findRenderObject()!, alignment: .5);
  await WidgetsBinding.instance.endOfFrame;
  final center = centerOf(element);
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

/// 以手指事件從 [start] 拖曳 [distance]。位置依實際經過的時間計算，
/// 畫面變慢時速度也不變。
Future<void> drag(Offset start, Offset distance, Duration duration) async {
  final gestures = GestureBinding.instance;
  final pointer = ++_pointer;
  final clock = Stopwatch()..start();
  var last = start;

  gestures.handlePointerEvent(
    PointerDownEvent(pointer: pointer, position: start),
  );
  while (clock.elapsed < duration) {
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
    final time = clock.elapsed;
    final progress = min(1.0, time.inMicroseconds / duration.inMicroseconds);
    final next = start + distance * progress;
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

Offset centerOf(Element element) {
  final box = element.findRenderObject()! as RenderBox;
  return box.localToGlobal(box.size.center(Offset.zero));
}

Future<Element> waitFor(String key) async {
  Element? element;
  await waitUntil(() => (element = find(key)) != null, key);
  return element!;
}

Future<void> waitUntil(bool Function() isDone, String step) async {
  final clock = Stopwatch()..start();
  while (!isDone()) {
    if (clock.elapsed > const Duration(seconds: 10)) {
      throw StateError('等不到：$step');
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

Element? find(String key) {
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
