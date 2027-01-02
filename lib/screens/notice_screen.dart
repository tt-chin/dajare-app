import 'dart:async';

import 'package:flutter/material.dart';

import '../services/judging_sound.dart';
import '../widgets/magic_effects.dart';
import '../widgets/primary_action_button.dart';

/// 後端沒有評分時的提示畫面，文案由後端提供。
///
/// 刻意保持安靜：不顯示分數、角色與星星，也不播放音樂。
class NoticeScreen extends StatefulWidget {
  const NoticeScreen({super.key, required this.message});

  final String message;

  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen> {
  final _sound = JudgingSound.instance;
  final _soundOwner = Object();

  @override
  void initState() {
    super.initState();
    unawaited(_sound.playSilence(_soundOwner));
  }

  @override
  void dispose() {
    unawaited(_sound.stop(_soundOwner));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      children: [
        const Positioned.fill(child: MagicBackground()),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            widget.message,
                            key: const Key('notice_message'),
                            style: Theme.of(
                              context,
                            ).textTheme.titleMedium?.copyWith(height: 1.7),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    PrimaryActionButton(
                      key: const Key('notice_back_button'),
                      label: 'もどる',
                      icon: Icons.home_rounded,
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
