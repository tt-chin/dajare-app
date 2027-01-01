import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/character_presentation.dart';
import '../widgets/character_performance.dart';
import '../models/dajare_result.dart';
import '../theme/magic_theme.dart';
import '../widgets/magic_effects.dart';
import '../widgets/primary_action_button.dart';

class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.result, this.onTryAgain});

  final DajareResult result;
  final VoidCallback? onTryAgain;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool _ready = false;
  DajareResult get result => widget.result;

  @override
  Widget build(BuildContext context) {
    final reaction = CharacterPresentation.reactionForLevel(result.level);

    return Scaffold(
      appBar: AppBar(title: const Text('判定結果')),
      body: Stack(
        children: [
          const Positioned.fill(child: MagicSparkles()),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ScoreGem(score: result.score),
                      const SizedBox(height: 8),
                      Visibility(
                        visible: _ready,
                        maintainState: true,
                        maintainAnimation: true,
                        maintainSize: true,
                        child: Text(
                          CharacterPresentation.reactionLabel(reaction),
                          key: const Key('result_reaction'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 20),
                      CharacterPerformance(
                        reaction: reaction,
                        imageKey: const Key('result_character_asset'),
                        onFinished: () => setState(() => _ready = true),
                      ),
                      if (_ready) ...[
                        const SizedBox(height: 24),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              result.comment,
                              key: const Key('result_comment'),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        _WordPair(word1: result.word1, word2: result.word2),
                        const SizedBox(height: 32),
                        PrimaryActionButton(
                          key: const Key('try_again_button'),
                          label: 'もういっかい！',
                          icon: Icons.replay_rounded,
                          onPressed:
                              widget.onTryAgain ??
                              () => Navigator.of(context).pop(),
                        ),
                      ],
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
}

/// 帶著最終分數飛入的愛心寶石。
class _ScoreGem extends StatelessWidget {
  const _ScoreGem({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // 放大文字時寶石跟著變大；到畫面寬度為止，再大就縮小文字，不截斷。
        final size = math.min(
          MediaQuery.textScalerOf(context).scale(190),
          constraints.maxWidth,
        );
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 600),
          builder: (context, t, child) => Transform.translate(
            offset: Offset(0, 260 * (1 - Curves.easeOutCubic.transform(t))),
            child: Transform.scale(
              scale: .3 + .7 * Curves.easeOutBack.transform(t),
              child: child,
            ),
          ),
          child: Center(
            child: HeartGem(
              size: size,
              child: Padding(
                padding: EdgeInsets.only(bottom: size * .1),
                child: SizedBox(
                  width: size * .68,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    // 寶石切面深淺不一，用深色底讓分數保持清楚。
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: MagicColors.deepPink,
                        borderRadius: BorderRadius.all(Radius.circular(20)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          '$score点',
                          key: const Key('result_score'),
                          style: Theme.of(context).textTheme.displaySmall
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WordPair extends StatelessWidget {
  const _WordPair({required this.word1, required this.word2});

  final String word1;
  final String word2;

  @override
  Widget build(BuildContext context) {
    final hasPair = word1.isNotEmpty && word2.isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text('ことばのペア', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (hasPair)
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Chip(key: const Key('result_word1'), label: Text(word1)),
                  const Icon(Icons.compare_arrows_rounded),
                  Chip(key: const Key('result_word2'), label: Text(word2)),
                ],
              )
            else
              const Text(
                '音が似ていることばを探して、もうひとひねりしてみよう！',
                key: Key('result_word_pair_hint'),
                textAlign: TextAlign.center,
              ),
          ],
        ),
      ),
    );
  }
}
