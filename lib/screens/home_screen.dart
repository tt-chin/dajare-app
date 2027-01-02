import 'dart:async';

import 'package:flutter/material.dart';

import '../models/dajare_result.dart';
import '../services/dajare_service.dart';
import '../services/speech_input_service.dart';
import '../theme/magic_theme.dart';
import '../widgets/magic_card.dart';
import '../widgets/magic_effects.dart';
import '../widgets/magic_mirror.dart';
import '../widgets/powder_button.dart';
import '../widgets/primary_action_button.dart';
import '../widgets/transformation_view.dart';
import 'collection_screen.dart';
import 'daily_topic_screen.dart';
import 'notice_screen.dart';
import 'result_screen.dart';
import 'settings_screen.dart';

const int maxDajareLength = 80;

/// app 端等待判定的上限。比 Functions 的 30 秒長，讓後端先回報錯誤。
const judgeTimeout = Duration(seconds: 35);

/// 變身鏡：Home 與輸入合併的中心畫面。
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.judgeDajare, this.speechInputService});

  final Future<DajareResult> Function(String text)? judgeDajare;
  final SpeechInputService? speechInputService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _controller = TextEditingController();
  final _messageKey = GlobalKey();
  late final SpeechInputService _speechInputService;

  String? _topicWord;
  String? _errorText;
  String? _requestErrorText;
  bool _isSubmitting = false;
  _SpeechInputState _speechState = _SpeechInputState.idle;
  bool _hasSpeechText = false;

  /// 每次語音辨識的編號。停止後仍可能收到先前的回呼，編號不符就忽略。
  int _speechSession = 0;

  @override
  void initState() {
    super.initState();
    _speechInputService =
        widget.speechInputService ?? DeviceSpeechInputService();
  }

  @override
  void dispose() {
    _stopSpeechInput();
    _controller.dispose();
    super.dispose();
  }

  /// 直接取消輸入框的焦點，返回這個畫面時鍵盤才不會自己打開。
  void _closeKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  Future<T?> _open<T>(Widget screen) {
    _closeKeyboard();
    setState(_stopSpeechInput);
    return Navigator.of(
      context,
    ).push(MaterialPageRoute<T>(builder: (_) => screen));
  }

  Future<void> _openDailyTopic() async {
    final word = await _open<String>(const DailyTopicScreen());
    if (mounted && word != null) setState(() => _topicWord = word);
  }

  /// 送出判定或離開畫面時停止聆聽，並忽略之後才到的回呼；呼叫端負責 setState。
  void _stopSpeechInput() {
    _speechSession++;
    unawaited(_speechInputService.cancel());
    if (_speechState == _SpeechInputState.initializing ||
        _speechState == _SpeechInputState.listening) {
      _speechState = _speechStateAfterListening;
    }
  }

  /// 使用者自己修改文字（含刪除、貼上）後，以手動輸入為準，忽略這次語音。
  /// 程式套用辨識結果時不會觸發 `onChanged`。
  void _onInputEdited(String _) {
    setState(() {
      if (_speechState == _SpeechInputState.initializing ||
          _speechState == _SpeechInputState.listening) {
        _stopSpeechInput();
      } else {
        // 已經停止就不再取消；等最後結果自然到達，下一次語音才不用多等。
        _speechSession++;
      }
      // 文字已經不是語音的結果，不再顯示「声を文字にしたよ！」。
      if (_speechState == _SpeechInputState.recognized) {
        _speechState = _SpeechInputState.idle;
      }
    });
  }

  void _setSpeechState(_SpeechInputState state) {
    setState(() => _speechState = state);
    _showMessage();
  }

  /// 小螢幕或放大文字時，捲動到剛出現的訊息。
  void _showMessage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final message = _messageKey.currentContext;
      if (message != null) Scrollable.ensureVisible(message, alignment: 1);
    });
  }

  bool _isCurrentSpeech(int session) => mounted && session == _speechSession;

  Future<void> _toggleSpeechInput() async {
    if (_speechState == _SpeechInputState.listening) {
      // 手動停止不換編號，最後一次辨識結果才不會遺失。
      final session = _speechSession;
      await _speechInputService.stop();
      if (_isCurrentSpeech(session)) {
        _setSpeechState(_speechStateAfterListening);
      }
      return;
    }

    final session = ++_speechSession;
    setState(() {
      _speechState = _SpeechInputState.initializing;
      _hasSpeechText = false;
      _errorText = null;
      _requestErrorText = null;
    });
    _showMessage();

    try {
      final available = await _speechInputService.initialize(
        onListening: () {
          if (_isCurrentSpeech(session)) {
            _setSpeechState(_SpeechInputState.listening);
          } else if (_speechState != _SpeechInputState.initializing &&
              _speechState != _SpeechInputState.listening) {
            // 離開時麥克風還沒啟動，先前的取消沒有作用，所以再取消一次。
            unawaited(_speechInputService.cancel());
          }
        },
        onDone: () {
          if (_isCurrentSpeech(session) &&
              _speechState == _SpeechInputState.listening) {
            _setSpeechState(_speechStateAfterListening);
          }
        },
        onNoSpeech: () {
          if (_isCurrentSpeech(session) &&
              !_hasSpeechText &&
              (_speechState == _SpeechInputState.listening ||
                  _speechState == _SpeechInputState.idle)) {
            _setSpeechState(_SpeechInputState.noSpeech);
          }
        },
        onError: () => _showSpeechFallback(session),
      );
      // 準備麥克風時已離開畫面或送出判定，就不再開始聆聽。
      if (!_isCurrentSpeech(session)) return;
      if (!available) {
        _showSpeechFallback(session);
        return;
      }
      if (_speechState != _SpeechInputState.initializing) return;

      await _speechInputService.listen(
        onResult: (text) => _applyRecognizedText(session, text),
      );
    } catch (_) {
      _showSpeechFallback(session);
    }
  }

  void _applyRecognizedText(int session, String recognizedText) {
    if (!_isCurrentSpeech(session) || recognizedText.trim().isEmpty) {
      return;
    }

    final text = recognizedText.trim();
    final safelyLimited = text.length <= maxDajareLength
        ? text
        : text.substring(0, maxDajareLength);
    setState(() {
      _controller.value = TextEditingValue(
        text: safelyLimited,
        selection: TextSelection.collapsed(offset: safelyLimited.length),
      );
      _errorText = text.length > maxDajareLength ? '長かったので、短くして入れたよ！' : null;
      _hasSpeechText = true;
      // Stay in listening until the recognizer reports done so the user can
      // still stop it; a late final result after stopping marks it recognized.
      if (_speechState != _SpeechInputState.listening) {
        _speechState = _SpeechInputState.recognized;
      }
    });
    _showMessage();
  }

  _SpeechInputState get _speechStateAfterListening =>
      _hasSpeechText ? _SpeechInputState.recognized : _SpeechInputState.idle;

  void _showSpeechFallback(int session) {
    if (!_isCurrentSpeech(session)) {
      return;
    }
    _setSpeechState(_SpeechInputState.unavailable);
  }

  Future<void> _judgeDajare() async {
    if (_isSubmitting) return;
    final text = _controller.text.trim();

    if (text.isEmpty) {
      setState(() {
        _errorText = 'ダジャレを入れてみてね！';
        _requestErrorText = null;
      });
      _showMessage();
      return;
    }

    if (text.length > maxDajareLength) {
      setState(() {
        _errorText = 'もう少し短くしてみてね！';
        _requestErrorText = null;
      });
      _showMessage();
      return;
    }

    _closeKeyboard();
    setState(() {
      _errorText = null;
      _requestErrorText = null;
      _isSubmitting = true;
    });
    _stopSpeechInput();

    try {
      final judgeDajare =
          widget.judgeDajare ?? const DajareService().judgeDajare;
      // 逾時後才到的成功或失敗，都會由 timeout 忽略。
      final result = await judgeDajare(text).timeout(judgeTimeout);
      if (!mounted) {
        return;
      }

      if (!result.keepsInput) _clearInput();
      _showResult(result);
    } on DajareRateLimitedException {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _requestErrorText = 'ちょっとはやすぎるみたい！\nすこしまってからためしてね！';
      });
      _showMessage();
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isSubmitting = false;
        _requestErrorText = 'うまくできなかったみたい。もういちどためしてみてね！';
      });
      _showMessage();
    }
  }

  /// 不留下疑似自傷或個資的內容，並忽略之後才到的語音結果。
  void _clearInput() {
    _stopSpeechInput();
    _controller.clear();
    _hasSpeechText = false;
    _speechState = _SpeechInputState.idle;
  }

  void _showResult(DajareResult result) {
    // 每次結果只結束自己的判定；關閉動畫期間可能已經送出下一次。
    var ended = false;
    void endJudging() {
      if (ended) return;
      ended = true;
      if (mounted && _isSubmitting) setState(() => _isSubmitting = false);
    }

    final route = _ResultRoute(
      builder: (_) => result.notice == null
          ? ResultScreen(result: result)
          : NoticeScreen(message: result.comment),
    );
    final closed = Navigator.of(context).push(route);
    // 淡入期間保留變身畫面，變身鏡才不會在中間閃一下。
    route.animation!.addStatusListener((status) {
      if (status != AnimationStatus.forward) endJudging();
    });
    // 第一幀之前就返回時不會收到上面的狀態，所以關閉時再確認一次。
    unawaited(closed.whenComplete(endJudging));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSubmitting,
      child: _isSubmitting ? const TransformationView() : _buildMirror(context),
    );
  }

  Widget _buildMirror(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final message = _buildMessage(context);
    final secondaryActions = [
      PowderButton(
        label: '今日のお題',
        icon: Icons.lightbulb_rounded,
        onPressed: _openDailyTopic,
      ),
      PowderButton(
        label: 'ダジャレ図鑑',
        icon: Icons.menu_book_rounded,
        color: PowderColor.aqua,
        onPressed: () => _open<void>(const CollectionScreen()),
      ),
      PowderButton(
        label: 'せってい',
        icon: Icons.settings_rounded,
        color: PowderColor.lilac,
        onPressed: () => _open<void>(const SettingsScreen()),
      ),
    ];
    // 空間足夠時，按鈕放在鏡子四角；否則依序排在鏡子下方。
    // 文字再大一點，「ダジャレ図鑑」在四角就會折行。
    final screen = MediaQuery.sizeOf(context);
    final useCorners =
        !keyboardOpen &&
        screen.width >= 360 &&
        screen.height >= 700 &&
        MediaQuery.textScalerOf(context).scale(10) <= 10.5;

    return Scaffold(
      // 點空白處收起鍵盤；iOS 沒有其他方式可以收起。
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onTap: _closeKeyboard,
        child: Stack(
          children: [
            const Positioned.fill(child: MagicBackground()),
            const Positioned.fill(child: MagicSparkles()),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!keyboardOpen) const _Title(),
                              if (_topicWord != null) _buildTopicCard(context),
                              // 有 key 才能在鍵盤開關、項目增減時保留輸入焦點。
                              _MirrorStage(
                                key: const ValueKey('mirror_stage'),
                                compact: keyboardOpen,
                                corners: useCorners
                                    ? [
                                        ...secondaryActions,
                                        _buildSpeechButton(PowderLabel.below),
                                      ]
                                    : const [],
                                child: _buildInput(context),
                              ),
                              if (!useCorners) ...[
                                const SizedBox(height: 8),
                                Center(
                                  child: _buildSpeechButton(PowderLabel.beside),
                                ),
                              ],
                              // 放在按鈕下方，聆聽中「おわる」才不會被推出畫面。
                              if (message != null) ...[
                                const SizedBox(height: 8),
                                Card(
                                  key: _messageKey,
                                  margin: EdgeInsets.zero,
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Semantics(
                                      liveRegion: true,
                                      child: message,
                                    ),
                                  ),
                                ),
                              ],
                              if (!keyboardOpen && !useCorners) ...[
                                const SizedBox(height: 12),
                                _SecondaryActions(buttons: secondaryActions),
                              ],
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: PrimaryActionButton(
                          key: const Key('judge_button'),
                          label: '判定する！',
                          icon: Icons.auto_awesome_rounded,
                          onPressed: _judgeDajare,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopicCard(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    color: Theme.of(context).colorScheme.secondaryContainer,
    child: Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '今日のお題：$_topicWord',
              key: const Key('input_topic_word'),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            key: const Key('clear_topic_button'),
            tooltip: 'お題をやめる',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => setState(() => _topicWord = null),
          ),
        ],
      ),
    ),
  );

  Widget _buildInput(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'ダジャレを入れてみよう！',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: MagicColors.deepPink,
          letterSpacing: 0,
        ),
      ),
      TextField(
        key: const Key('dajare_input'),
        controller: _controller,
        minLines: 2,
        maxLines: 4,
        textAlign: TextAlign.center,
        textInputAction: TextInputAction.done,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        decoration: const InputDecoration(
          hintText: '例：パンダがパンだ！',
          // 不沿用輸入文字的粗體，看起來才夠淡。
          hintStyle: TextStyle(
            color: MagicColors.hint,
            fontWeight: FontWeight.w400,
          ),
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 8),
        ),
        onChanged: _onInputEdited,
        onSubmitted: (_) => _judgeDajare(),
      ),
      // 算法與送出時的檢查相同。置中顯示；內建的字數靠右，放大文字時會碰到鏡框。
      ValueListenableBuilder(
        valueListenable: _controller,
        builder: (context, value, _) {
          final length = value.text.trim().length;
          final colors = Theme.of(context).colorScheme;
          return Text(
            '$length/$maxDajareLength',
            key: const Key('input_counter'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: length > maxDajareLength
                  ? colors.error
                  : colors.onSurfaceVariant,
            ),
          );
        },
      ),
    ],
  );

  Widget _buildSpeechButton(PowderLabel labelPosition) {
    final listening = _speechState == _SpeechInputState.listening;
    final initializing = _speechState == _SpeechInputState.initializing;
    return Semantics(
      button: true,
      label: listening ? '音声入力を止める' : '声でダジャレを入力する',
      child: PowderButton(
        key: const Key('speech_input_button'),
        label: listening ? 'おわる' : '声で入れる',
        icon: listening ? Icons.stop_circle_rounded : Icons.mic_rounded,
        color: PowderColor.milk,
        labelPosition: labelPosition,
        size: labelPosition == PowderLabel.beside ? 48 : 68,
        busy: initializing,
        onPressed: initializing ? null : _toggleSpeechInput,
      ),
    );
  }

  /// 錯誤優先，其次是語音狀態；沒有訊息時回傳 null。
  Widget? _buildMessage(BuildContext context) {
    final error = _errorText ?? _requestErrorText;
    if (error != null) {
      return Text(
        error,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
    }
    final (text, key) = switch (_speechState) {
      _SpeechInputState.idle => (null, null),
      _SpeechInputState.initializing => ('マイクをじゅんびしているよ…', null),
      _SpeechInputState.listening => (
        'きいているよ！ ダジャレを話してね！',
        const Key('speech_listening_message'),
      ),
      _SpeechInputState.recognized => ('声を文字にしたよ！', null),
      _SpeechInputState.noSpeech => (
        'きこえなかったよ。もういちど話してね！',
        const Key('speech_no_speech_message'),
      ),
      _SpeechInputState.unavailable => (
        'マイクがつかえないみたい。\n文字でダジャレを入れてみてね！',
        const Key('speech_unavailable_message'),
      ),
    };
    if (text == null) return null;
    return Text(text, key: key, textAlign: TextAlign.center);
  }
}

/// 用很短的淡入顯示結果；返回時沿用平台原本的動畫與手勢。
class _ResultRoute extends MaterialPageRoute<void> {
  _ResultRoute({required super.builder});

  /// 淡入只用一次。滑動返回時狀態也會是 forward，不能只看狀態判斷。
  bool _entered = false;

  @override
  TickerFuture didPush() =>
      super.didPush()..whenCompleteOrCancel(() => _entered = true);

  /// 後方的畫面維持不動，淡入時變身畫面才不會往旁邊滑。
  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  @override
  Duration get reverseTransitionDuration => super.transitionDuration;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => !_entered && animation.status == AnimationStatus.forward
      ? FadeTransition(opacity: animation, child: child)
      : super.buildTransitions(context, animation, secondaryAnimation, child);
}

class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      '魔法ダジャレ',
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        shadows: const [
          Shadow(color: MagicColors.deepPink, offset: Offset(0, 2)),
        ],
      ),
    ),
  );
}

/// 角色從鏡子後方探出上半身；鍵盤開啟或螢幕較短時縮小角色。
///
/// [corners] 依序放在左上、右上、左下、右下；不放時傳空清單。
class _MirrorStage extends StatelessWidget {
  const _MirrorStage({
    super.key,
    required this.compact,
    required this.corners,
    required this.child,
  });

  final bool compact;
  final List<Widget> corners;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shortScreen = MediaQuery.sizeOf(context).height < 700;
    final characterHeight = compact
        ? 130.0
        : shortScreen
        ? 150.0
        : 290.0;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Padding(
          // 下方的按鈕會超出鏡子，留在範圍內才點得到。
          padding: EdgeInsets.only(bottom: corners.isEmpty ? 0 : 44),
          child: CharacterPeek(
            characterHeight: characterHeight,
            imageKey: const Key('home_character_asset'),
            child: MagicMirror(compact: compact, child: child),
          ),
        ),
        for (final (index, button) in corners.indexed)
          Positioned(
            top: index < 2 ? 12 : null,
            bottom: index < 2 ? null : 0,
            left: index.isEven ? 0 : null,
            right: index.isEven ? null : 0,
            // 同寬，四個粉餅才會左右對齊。
            width: 92,
            child: Center(heightFactor: 1, child: button),
          ),
      ],
    );
  }
}

/// 鏡子下方的次要入口；放大文字時改為直排，避免標籤擠在一起。
class _SecondaryActions extends StatelessWidget {
  const _SecondaryActions({required this.buttons});

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(10) > 13) {
      return Column(spacing: 8, children: buttons);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [for (final button in buttons) Expanded(child: button)],
    );
  }
}

enum _SpeechInputState {
  idle,
  initializing,
  listening,
  recognized,
  noSpeech,
  unavailable,
}
