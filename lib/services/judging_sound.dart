import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract class SoundOutput {
  Future<void> play(String asset, {required bool loop});
  Future<void> stop();

  /// Plays once on top of the music; the music keeps playing.
  Future<void> playEffect(String asset);
  Future<void> stopEffect();
}

class AssetSoundOutput implements SoundOutput {
  AudioPlayer? _player;
  AudioPlayer? _effect;
  @override
  Future<void> play(String asset, {required bool loop}) async {
    final player = _player ??= AudioPlayer();
    await player.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.release);
    await player.play(AssetSource(asset.substring('assets/'.length)));
  }

  @override
  Future<void> stop() async {
    final player = _player;
    _player = null;
    if (player != null) await player.dispose();
  }

  @override
  Future<void> playEffect(String asset) async {
    await stopEffect();
    final player = _effect = AudioPlayer();
    if (defaultTargetPlatform == TargetPlatform.android) {
      // By default Android stops the music when a second player starts.
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );
    }
    await player.play(AssetSource(asset.substring('assets/'.length)));
  }

  @override
  Future<void> stopEffect() async {
    final player = _effect;
    _effect = null;
    if (player != null) await player.dispose();
  }
}

// Serializes screen transitions so two pieces of music never overlap.
class JudgingSound {
  JudgingSound({SoundOutput? output, Future<bool> Function(String)? exists})
    : _output = output ?? AssetSoundOutput(),
      _exists = exists ?? _assetExists;

  /// Replaced only by tests.
  static JudgingSound instance = JudgingSound();
  final SoundOutput _output;
  final Future<bool> Function(String) _exists;
  Future<void> _pending = Future.value();
  Future<void> _pendingEffect = Future.value();
  Object? _owner;
  Object? _effectOwner;
  Object? _backgroundOwner;
  bool _backgroundEnabled = false;
  int _revision = 0;

  static Future<bool> _assetExists(String path) async =>
      (await AssetManifest.loadFromAssetBundle(
        rootBundle,
      )).listAssets().contains(path);

  static const backgroundAsset = 'assets/audio/background.mp3';
  static const judgingAsset = 'assets/audio/judging.mp3';
  static const resultAsset = 'assets/audio/result.m4a';

  Future<void> playJudging(Object owner) {
    _owner = owner;
    return _playMusic(judgingAsset);
  }

  /// Ends the judging music, returns to the ordinary background music and plays
  /// the result effect once on top of it.
  Future<void> playResult(Object owner) {
    _owner = null;
    _effectOwner = owner;
    return Future.wait([
      _playMusic(_backgroundEnabled ? backgroundAsset : null),
      _enqueueEffect(() async {
        if (!identical(_effectOwner, owner) || !await _exists(resultAsset)) {
          return;
        }
        if (identical(_effectOwner, owner)) {
          await _output.playEffect(resultAsset);
        }
      }),
    ]);
  }

  Future<void> stopResult(Object owner) {
    if (!identical(_effectOwner, owner)) return Future.value();
    _effectOwner = null;
    return _enqueueEffect(_output.stopEffect);
  }

  // One application-level background request; judging takes priority.
  Future<void> background(Object owner, bool enabled) {
    _backgroundOwner = owner;
    _backgroundEnabled = enabled;
    if (_owner != null) return Future.value();
    return _playMusic(enabled ? backgroundAsset : null);
  }

  Future<void> removeBackground(Object owner) {
    if (!identical(owner, _backgroundOwner)) return Future.value();
    _backgroundOwner = null;
    _backgroundEnabled = false;
    if (_owner != null) return Future.value();
    return _playMusic(null);
  }

  Future<void> _playMusic(String? asset) {
    final revision = ++_revision;
    return _enqueue(() async {
      await _output.stop();
      if (asset == null || revision != _revision || !await _exists(asset)) {
        return;
      }
      if (revision != _revision) return;
      await _output.play(asset, loop: true);
    });
  }

  Future<void> stop(Object owner) {
    if (!identical(_owner, owner)) return Future.value();
    _owner = null;
    return _playMusic(_backgroundEnabled ? backgroundAsset : null);
  }

  Future<void> _enqueue(Future<void> Function() action) {
    _pending = _pending.then((_) async {
      try {
        await action();
      } catch (_) {
        // Optional/missing/broken audio must never affect judging or navigation.
        try {
          await _output.stop();
        } catch (_) {}
      }
    });
    return _pending;
  }

  // Separate from the music, so an effect that loads slowly never delays it.
  Future<void> _enqueueEffect(Future<void> Function() action) {
    _pendingEffect = _pendingEffect.then((_) async {
      try {
        await action();
      } catch (_) {
        try {
          await _output.stopEffect();
        } catch (_) {}
      }
    });
    return _pendingEffect;
  }
}
