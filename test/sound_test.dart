import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dajare_app/models/character_presentation.dart';
import 'package:dajare_app/services/judging_sound.dart';
import 'package:dajare_app/services/sound_settings.dart';
import 'package:dajare_app/screens/settings_screen.dart';
import 'package:dajare_app/widgets/character_performance.dart';
import 'package:dajare_app/widgets/background_music.dart';
import 'package:dajare_app/models/dajare_result.dart';
import 'package:dajare_app/screens/home_screen.dart';

import 'home_test_setup.dart';

class FakeOutput implements SoundOutput {
  final events = <String>[];
  bool fail = false;
  @override
  Future<void> play(String asset, {required bool loop}) async {
    if (fail) throw StateError('audio unavailable');
    events.add('$asset:$loop');
  }

  @override
  Future<void> stop() async {
    events.add('stop');
  }

  bool failEffect = false;
  Future<void>? effectLoading;
  @override
  Future<void> playEffect(String asset) async {
    await effectLoading;
    if (failEffect) throw StateError('effect unavailable');
    events.add('effect $asset');
  }

  @override
  Future<void> stopEffect() async {
    events.add('stop effect');
  }

  int get effects => events.where((e) => e.startsWith('effect ')).length;
  Iterable<String> get music => events.where((e) => !e.contains('effect'));
}

const _bgm = 'assets/audio/background.mp3:true';
const _judging = 'assets/audio/judging.mp3:true';
const _effect = 'effect assets/audio/result.m4a';

void main() {
  group('whole judging flow', () {
    useHomeTestSetup();
    const success = DajareResult(
      isDajare: true,
      score: 11,
      word1: 'a',
      word2: 'b',
      comment: 'いいね！',
      level: 'cold',
    );

    testWidgets('timeout, late response, quick retries and leaving a result', (
      tester,
    ) async {
      final output = FakeOutput();
      final original = JudgingSound.instance;
      JudgingSound.instance = JudgingSound(
        output: output,
        exists: (_) async => true,
      );
      // The value changes at once; only saving fails without a device store.
      Future<void> setSound(bool on) =>
          SoundSettings.instance.setEnabled(on).catchError((_) {});
      await setSound(true);
      addTearDown(() async {
        JudgingSound.instance = original;
        await setSound(false);
      });
      final requests = <Completer<DajareResult>>[];
      await tester.pumpWidget(
        BackgroundMusic(
          child: MaterialApp(
            home: HomeScreen(
              judgeDajare: (_) {
                requests.add(Completer());
                return requests.last.future;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(output.events, ['stop', _bgm]);

      Future<void> judge() async {
        final button = find.byKey(const Key('judge_button'));
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pump();
        await tester.pump();
        expect(output.music.last, _judging);
      }

      await tester.enterText(find.byKey(const Key('dajare_input')), 'パンダがパンだ');
      await judge();
      await tester.pump(const Duration(seconds: 35));
      await tester.pumpAndSettle();
      expect(output.music.last, _bgm);
      expect(output.effects, 0);

      await judge();
      final before = output.events.length;
      requests.first.complete(success); // Too late: no effect, same music.
      await tester.pump(const Duration(milliseconds: 100));
      expect(output.events, hasLength(before));

      for (var round = 1; round <= 2; round++) {
        if (round > 1) await judge();
        requests.last.complete(success);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('result_comment')), findsOneWidget);
        expect(output.effects, round);
        expect(output.music.last, _bgm);
        final music = output.music.length;
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
        expect(output.events.last, 'stop effect');
        // The background music carries on instead of starting over.
        expect(output.music, hasLength(music));
      }
    });
  });

  testWidgets('enabling sound on a result resumes ordinary BGM', (
    tester,
  ) async {
    final output = FakeOutput();
    final sound = JudgingSound(output: output, exists: (_) async => true);
    final settings = SoundSettings(write: (_) async {});
    await tester.pumpWidget(
      MaterialApp(
        home: BackgroundMusic(
          sound: sound,
          settings: settings,
          child: CharacterPerformance(
            reaction: CharacterReaction.good,
            imageKey: const Key('image'),
            sound: sound,
            settings: settings,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await settings.setEnabled(true);
    await tester.pump();
    expect(output.events.last, 'assets/audio/background.mp3:true');
    expect(output.effects, 0);
  });
  test(
    'judging ends with one result effect over the background music',
    () async {
      final output = FakeOutput();
      final sound = JudgingSound(output: output, exists: (_) async => true);
      final app = Object(), waiting = Object(), result = Object();
      await sound.background(app, true);
      expect(output.events.last, 'assets/audio/background.mp3:true');
      await sound.playJudging(waiting);
      expect(output.events.sublist(output.events.length - 2), [
        'stop',
        'assets/audio/judging.mp3:true',
      ]);
      output.events.clear();
      await sound.playResult(result);
      // The judging view goes away later and must not restart the music.
      await sound.stop(waiting);
      expect(output.music, ['stop', _bgm]);
      expect(output.effects, 1);
      await sound.stopResult(result);
      expect(output.music, ['stop', _bgm]);
      expect(output.events.last, 'stop effect');
      await sound.removeBackground(app);
      expect(output.events.last, 'stop');
    },
  );

  testWidgets(
    'application BGM observes mute, lifecycle and active judging priority',
    (tester) async {
      final output = FakeOutput();
      final sound = JudgingSound(output: output, exists: (_) async => true);
      final settings = SoundSettings(write: (_) async {});
      Widget app({bool judging = false}) => MaterialApp(
        home: BackgroundMusic(
          sound: sound,
          settings: settings,
          child: judging
              ? CharacterPerformance(
                  reaction: CharacterReaction.normal,
                  imageKey: const Key('image'),
                  sound: sound,
                  settings: settings,
                )
              : const SizedBox(),
        ),
      );
      await tester.pumpWidget(app());
      await tester.pump();
      expect(output.events.where((event) => event.contains('.mp3')), isEmpty);
      await settings.setEnabled(true);
      await tester.pump();
      expect(output.events.last, 'assets/audio/background.mp3:true');
      await tester.pumpWidget(app(judging: true));
      await tester.pump();
      expect(output.events.last, 'assets/audio/judging.mp3:true');
      await settings.setEnabled(false);
      await tester.pump();
      expect(output.events.last, 'stop');
      await settings.setEnabled(true);
      await tester.pump();
      expect(output.events.last, 'assets/audio/judging.mp3:true');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(output.events.last, 'stop');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(output.events.last, 'assets/audio/judging.mp3:true');
      await tester.pumpWidget(app());
      await tester.pump();
      expect(output.events.last, 'assets/audio/background.mp3:true');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(output.events.last, 'stop');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(output.events.last, 'assets/audio/background.mp3:true');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(output.events.last, 'stop');
    },
  );
  test(
    'sound defaults OFF, persists both values and survives restart',
    () async {
      bool? stored;
      SoundSettings create() => SoundSettings(
        read: () async => stored,
        write: (value) async {
          stored = value;
        },
      );
      final settings = create();
      await settings.load();
      expect(settings.enabled.value, false);
      await settings.setEnabled(true);
      final restarted = create();
      await restarted.load();
      expect(restarted.enabled.value, true);
      await restarted.setEnabled(false);
      expect(stored, false);
      final broken = SoundSettings(read: () async => throw StateError('type'));
      await broken.load();
      expect(broken.enabled.value, false);
    },
  );

  test('missing or broken audio is harmless and keeps the music', () async {
    final output = FakeOutput()..failEffect = true;
    final sound = JudgingSound(output: output, exists: (_) async => true);
    await sound.background(Object(), true);
    await sound.playResult(Object());
    expect(output.music.last, _bgm);
    expect(output.events, contains('stop effect')); // Broken player released.

    output.fail = true;
    await sound.playJudging(Object());
    expect(output.events.last, 'stop');

    final silent = FakeOutput();
    final missing = JudgingSound(output: silent, exists: (_) async => false);
    await missing.playJudging(Object());
    await missing.playResult(Object());
    expect(silent.events, ['stop', 'stop']);
  });

  test('a result left before its effect loads stays silent', () async {
    final ready = Completer<bool>();
    final entered = Completer<void>();
    final output = FakeOutput();
    final sound = JudgingSound(
      output: output,
      exists: (path) async {
        if (path != JudgingSound.resultAsset) return true;
        entered.complete();
        return ready.future;
      },
    );
    final result = Object(), next = Object();
    unawaited(sound.playResult(result));
    await entered.future;
    final left = sound.stopResult(result);
    final judging = sound.playJudging(next);
    ready.complete(true);
    await left;
    await judging;
    expect(output.effects, 0);
    expect(output.events.last, _judging);
  });

  test('an effect that never finishes loading cannot hold the music', () async {
    final output = FakeOutput()..effectLoading = Completer<void>().future;
    final sound = JudgingSound(output: output, exists: (_) async => true);
    final app = Object();
    await sound.background(app, true);
    await sound.playJudging(Object());
    unawaited(sound.playResult(Object()));
    await pumpEventQueue();
    expect(output.music.last, _bgm);
    await sound.background(app, false);
    expect(output.music.last, 'stop');
  });

  Widget result(FakeOutput output, SoundSettings settings) {
    final sound = JudgingSound(output: output, exists: (_) async => true);
    return MaterialApp(
      home: BackgroundMusic(
        sound: sound,
        settings: settings,
        child: CharacterPerformance(
          reaction: CharacterReaction.good,
          imageKey: const Key('image'),
          sound: sound,
          settings: settings,
        ),
      ),
    );
  }

  testWidgets('turning sound off stops a playing result effect', (
    tester,
  ) async {
    final output = FakeOutput();
    final settings = SoundSettings(write: (_) async {});
    await settings.setEnabled(true);
    await tester.pumpWidget(result(output, settings));
    await tester.pumpAndSettle();
    expect(output.effects, 1);
    expect(output.events, isNot(contains('stop effect')));
    await settings.setEnabled(false);
    await tester.pumpAndSettle();
    expect(output.events, contains('stop effect'));
    expect(output.music.last, 'stop');
  });

  testWidgets('a result that appears while inactive stays silent', (
    tester,
  ) async {
    final output = FakeOutput();
    final settings = SoundSettings(write: (_) async {});
    await settings.setEnabled(true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpWidget(result(output, settings));
    await tester.pump(const Duration(seconds: 1));
    expect(output.events.where((e) => e.contains('assets/')), isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(output.effects, 0);
    expect(output.music.last, _bgm);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('the real effect player leaves the music alone on $platform', (
      tester,
    ) async {
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      const players = MethodChannel('xyz.luan/audioplayers');
      const global = MethodChannel('xyz.luan/audioplayers.global');
      messenger.setMockMethodCallHandler(global, (_) async => null);
      messenger.setMockMethodCallHandler(players, (call) async {
        calls.add(call);
        // Stop here: loading a file is not part of this test.
        if (call.method.startsWith('setSource')) throw StateError('no file');
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(global, null);
        messenger.setMockMethodCallHandler(players, null);
      });
      debugDefaultTargetPlatformOverride = platform;
      unawaited(
        AssetSoundOutput()
            .playEffect(JudgingSound.resultAsset)
            .catchError((_) {}),
      );
      await tester.pump(const Duration(milliseconds: 100));
      debugDefaultTargetPlatformOverride = null;
      final contexts = calls.where((c) => c.method == 'setAudioContext');
      if (platform == TargetPlatform.android) {
        expect(
          (contexts.single.arguments as Map)['audioFocus'],
          AndroidAudioFocus.none.value,
        );
      } else {
        expect(contexts, isEmpty);
      }
    });
  }

  testWidgets('every reaction plays the same effect exactly once', (
    tester,
  ) async {
    for (final reaction in CharacterReaction.values.skip(1)) {
      final output = FakeOutput();
      final sound = JudgingSound(output: output, exists: (_) async => true);
      final settings = SoundSettings(write: (_) async {});
      await settings.setEnabled(true);
      Widget app(double width) => MaterialApp(
        home: BackgroundMusic(
          key: ValueKey(reaction),
          sound: sound,
          settings: settings,
          child: SizedBox(
            width: width,
            child: CharacterPerformance(
              reaction: reaction,
              imageKey: const Key('image'),
              sound: sound,
              settings: settings,
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(300));
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(320)); // A rebuild must not replay it.
      await tester.pumpAndSettle();
      expect(output.events.where((e) => e == _effect), hasLength(1));
      expect(output.music.last, _bgm);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(output.events, contains('stop effect'));
      expect(output.music.last, 'stop');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(output.music.last, _bgm);

      await settings.setEnabled(false);
      await tester.pumpAndSettle();
      expect(output.music.last, 'stop');
      await settings.setEnabled(true);
      await tester.pumpAndSettle();
      expect(output.music.last, _bgm);
      expect(output.effects, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });

  test('a late BGM load cannot restart after result or mute', () async {
    final ready = Completer<bool>();
    final entered = Completer<void>();
    final output = FakeOutput();
    final sound = JudgingSound(
      output: output,
      exists: (path) async {
        if (path.endsWith('judging.mp3')) {
          entered.complete();
          return ready.future;
        }
        return true;
      },
    );
    final loading = Object(), result = Object();
    final first = sound.playJudging(loading);
    await entered.future;
    final second = sound.playResult(result);
    await sound.stop(loading); // An obsolete screen must not stop the new one.
    ready.complete(true);
    await first;
    await second;
    expect(output.events.where((e) => e.contains('judging')), isEmpty);
    expect(output.music, ['stop', 'stop']);
    expect(output.effects, 1);
  });

  testWidgets('settings switch saves locally', (tester) async {
    bool? saved;
    final settings = SoundSettings(
      write: (value) async {
        saved = value;
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(soundSettings: settings)),
    );
    await tester.tap(find.byKey(const Key('sound_switch')));
    await tester.pumpAndSettle();
    expect(saved, true);
    expect(find.text('ON'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sound_switch')));
    await tester.pumpAndSettle();
    expect(saved, false);
  });

  testWidgets('OFF is silent; mute, background and disposal stop BGM', (
    tester,
  ) async {
    final output = FakeOutput();
    final sound = JudgingSound(output: output, exists: (_) async => true);
    final settings = SoundSettings(write: (_) async {});
    await tester.pumpWidget(
      MaterialApp(
        home: CharacterPerformance(
          reaction: CharacterReaction.normal,
          imageKey: const Key('image'),
          sound: sound,
          settings: settings,
        ),
      ),
    );
    await tester.pump();
    expect(output.events, isEmpty);
    await settings.setEnabled(true);
    await tester.pump();
    expect(output.events.last, 'assets/audio/judging.mp3:true');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(output.events.last, 'stop');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(output.events.last, 'assets/audio/judging.mp3:true');
    await settings.setEnabled(false);
    await tester.pump();
    expect(output.events.last, 'stop');
    await settings.setEnabled(true);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(output.events.last, 'stop');
  });
}
