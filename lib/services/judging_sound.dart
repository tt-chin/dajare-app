import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract class SoundOutput {
  Future<void> play(String asset, {required bool loop});
  Future<void> stop();

  /// Plays once on top of the music; the music keeps playing. Releases the
  /// effect itself when loading fails or takes too long.
  Future<void> playEffect(String asset);

  /// Takes effect at once, even while the effect is still loading.
  Future<void> stopEffect();
}

class AssetSoundOutput implements SoundOutput {
  static const effectTimeout = Duration(seconds: 3);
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
    unawaited(stopEffect());
    final player = _effect = AudioPlayer();
    try {
      await _startEffect(player, asset).timeout(effectTimeout);
    } catch (_) {
      // Broken, too slow, or already stopped: only ever release this player.
      if (identical(_effect, player)) await stopEffect();
    }
  }

  Future<void> _startEffect(AudioPlayer player, String asset) async {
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
    if (!identical(_effect, player)) return;
    await player.play(AssetSource(asset.substring('assets/'.length)));
  }

  // Disposing also cancels a player that is still loading.
  @override
  Future<void> stopEffect() async {
    final player = _effect;
    _effect = null;
    try {
      await player?.dispose();
    } catch (_) {}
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

  /// Keeps every kind of music off until [stop] is called with the same owner.
  Future<void> playSilence(Object owner) {
    _owner = owner;
    return _playMusic(null);
  }

  /// Ends the judging music, returns to the ordinary background music and plays
  /// the result effect once on top of it.
  Future<void> playResult(Object owner) {
    _owner = null;
    _effectOwner = owner;
    return Future.wait([
      _playMusic(_backgroundEnabled ? backgroundAsset : null),
      _playEffect(owner),
    ]);
  }

  Future<void> stopResult(Object owner) {
    if (!identical(_effectOwner, owner)) return Future.value();
    _effectOwner = null;
    return _output.stopEffect();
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

  // Not queued: a slow or stuck effect must not delay the music, its own stop
  // or the next result.
  Future<void> _playEffect(Object owner) async {
    try {
      final found = await _exists(
        resultAsset,
      ).timeout(AssetSoundOutput.effectTimeout);
      if (!found || !identical(_effectOwner, owner)) return;
      await _output.playEffect(resultAsset);
    } catch (_) {}
  }
}
