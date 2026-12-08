import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/constants/app_strings.dart';
import '../../core/motion/haptics.dart';
import '../../core/services/voice_expense_parser.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/text_styles.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/primary_button.dart';
import '../../data/sample_data.dart';
import '../../models/expense.dart';

/// Real voice entry screen. Speech runs on the platform recognizer via the
/// speech_to_text package (Web Speech API on web, native engine on
/// Android/iOS). The transcript is parsed into amount / category / title
/// and the pre-filled expense is handed back through the route — nothing
/// is saved here, so the caller shows a normal editable form first and
/// the user always confirms the details before the expense exists.
class VoiceEntryScreen extends StatefulWidget {
  const VoiceEntryScreen({super.key});

  @override
  State<VoiceEntryScreen> createState() => _VoiceEntryScreenState();
}

enum _VoiceState { idle, listening, done, error, denied, unsupported }

class _VoiceEntryScreenState extends State<VoiceEntryScreen>
    with TickerProviderStateMixin {
  late final AnimationController _pulse;
  final SpeechToText _speech = SpeechToText();
  bool _speechReady = false;
  _VoiceState _state = _VoiceState.idle;
  String _transcript = '';
  VoiceExpenseParse? _parsed;
  String _problem = '';

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    // Release the microphone even if the user leaves mid-listening.
    if (_speechReady && _speech.isListening) {
      _speech.stop();
    }
    super.dispose();
  }

  Future<void> _start() async {
    if (_state == _VoiceState.listening) return;
    Haptics.light();
    setState(() {
      _state = _VoiceState.listening;
      _transcript = '';
      _parsed = null;
      _problem = '';
    });
    try {
      if (!_speechReady) {
        _speechReady = await _speech.initialize(
          onError: (e) => _onSpeechError(e.errorMsg),
          onStatus: (status) {
            // 'done' / 'notListening' fire when the engine stops on its
            // own (silence timeout or listenFor reached) — close out then.
            if ((status == 'done' || status == 'notListening') &&
                mounted &&
                _state == _VoiceState.listening) {
              _finishListening();
            }
          },
        );
      }
      if (!_speechReady) {
        _fail(AppStrings.voiceUnsupported, _VoiceState.unsupported);
        return;
      }
      await _speech.listen(
        onResult: _onSpeechResult,
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          listenFor: const Duration(seconds: 12),
        ),
        localeId: 'en_US',
      );
    } catch (_) {
      // initialize/listen can throw when the browser has no speech API
      // or the permission prompt was dismissed — map both to friendly
      // states instead of crashing.
      _onSpeechError('not-allowed');
    }
  }

  void _onSpeechResult(SpeechRecognitionResult result) {
    if (!mounted) return;
    _transcript = result.recognizedWords;
    if (result.finalResult) {
      _finishListening();
    } else {
      setState(() {}); // refresh the live transcript line
    }
  }

  void _finishListening() {
    if (!mounted || _state != _VoiceState.listening) return;
    final text = _transcript.trim();
    if (text.isEmpty) {
      _fail(AppStrings.voiceNoSpeech);
      return;
    }
    final parsed = VoiceExpenseParser.parse(text);
    setState(() {
      _parsed = parsed;
      _problem = parsed.problem ?? '';
      _state = parsed.ok ? _VoiceState.done : _VoiceState.error;
    });
    Haptics.success();
  }

  void _onSpeechError(String code) {
    if (!mounted || _state == _VoiceState.done) return;
    if (code == 'not-allowed' || code == 'service-not-allowed') {
      _fail(AppStrings.voiceMicDenied, _VoiceState.denied);
    } else if (code == 'not-initialized' || code == 'disabled') {
      _fail(AppStrings.voiceUnsupported, _VoiceState.unsupported);
    } else {
      _fail(AppStrings.voiceNoSpeech);
    }
  }

  void _fail(String message, [_VoiceState state = _VoiceState.error]) {
    setState(() {
      _state = state;
      _problem = message;
    });
  }

  void _useResult() {
    final parsed = _parsed;
    if (parsed == null || parsed.amount == null) return;
    // Hand the parsed fields back via the route. (pushReplacement used to
    // STACK a second AddExpense on top of the one that opened this screen
    // — back then showed a duplicate form.)
    final prefill = Expense(
      id: 'voice-${DateTime.now().millisecondsSinceEpoch}',
      title: parsed.title,
      amount: parsed.amount!,
      categoryId: parsed.categoryId,
      date: DateTime.now(),
      note: 'Logged via voice',
    );
    Navigator.of(context).pop(prefill);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(AppStrings.voiceEntry),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              _statusPill(),
              const Spacer(flex: 2),
              GestureDetector(
                onTap:
                    _state == _VoiceState.idle ||
                        _state == _VoiceState.error ||
                        _state == _VoiceState.denied ||
                        _state == _VoiceState.unsupported
                    ? _start
                    : null,
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) {
                    final scale = _state == _VoiceState.listening
                        ? 1.0 + (_pulse.value * 0.15)
                        : 1.0;
                    final opacity = _state == _VoiceState.listening
                        ? 1.0 - (_pulse.value * 0.6)
                        : 0.4;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 160,
                          height: 160,
                          decoration: BoxDecoration(
                            color: AppColors.primaryIndigo.withOpacity(
                              0.06 + (opacity * 0.16),
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            color: AppColors.primaryIndigo.withOpacity(
                              0.10 + (opacity * 0.18),
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Transform.scale(
                          scale: scale,
                          child: Container(
                            width: 84,
                            height: 84,
                            decoration: const BoxDecoration(
                              gradient: AppGradients.primaryButton,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x40635BFF),
                                  blurRadius: 24,
                                  offset: Offset(0, 10),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              _state == _VoiceState.listening
                                  ? Icons.graphic_eq_rounded
                                  : Icons.mic_rounded,
                              color: Colors.white,
                              size: 38,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 28),
              Text(
                _headline(),
                style: TextStyles.h3(context),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _subtitle(),
                style: TextStyles.body(
                  context,
                  color: AppColorsOf.secondaryText(context),
                ),
                textAlign: TextAlign.center,
              ),
              const Spacer(flex: 1),
              if (_state == _VoiceState.done) ...[
                _ResultCard(
                  title: _parsed?.title ?? '',
                  amount: _parsed!.amount!,
                  categoryId: _parsed!.categoryId,
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _start,
                        child: Text(AppStrings.voiceTryAgain),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PrimaryButton(
                        label: AppStrings.voiceUse,
                        icon: Icons.check_rounded,
                        expand: true,
                        onPressed: _useResult,
                      ),
                    ),
                  ],
                ),
              ] else if (_state == _VoiceState.listening) ...[
                OutlinedButton(
                  onPressed: () => _speech.stop(),
                  child: Text(AppStrings.voiceStop),
                ),
              ] else if (_state == _VoiceState.idle) ...[
                PrimaryButton(
                  label: 'Start Listening',
                  icon: Icons.mic_rounded,
                  onPressed: _start,
                ),
              ] else ...[
                OutlinedButton(
                  onPressed: _start,
                  child: Text(AppStrings.voiceTryAgain),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: Text(
                  AppStrings.cancel,
                  style: TextStyles.body(context, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Status pill — replaces the old "simulated demo" badge with the
  // live recognizer state (listening / heard / problem).
  // ─────────────────────────────────────────────────────────────────
  Widget _statusPill() {
    final listening = _state == _VoiceState.listening;
    final problem =
        _state == _VoiceState.error ||
        _state == _VoiceState.denied ||
        _state == _VoiceState.unsupported;
    if (!listening && !problem) return const SizedBox.shrink();
    final color = listening ? AppColors.mint : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            listening ? Icons.graphic_eq_rounded : Icons.error_outline_rounded,
            color: color,
            size: 14,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              listening ? AppStrings.voiceStatusLive : _problem,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyles.caption(
                context,
                weight: FontWeight.w600,
              ).copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }

  String _headline() {
    switch (_state) {
      case _VoiceState.listening:
        return AppStrings.listening;
      case _VoiceState.done:
        return AppStrings.voiceResultTitle;
      case _VoiceState.error:
        return AppStrings.voiceRetryTitle;
      case _VoiceState.denied:
        return 'Microphone blocked';
      case _VoiceState.unsupported:
        return 'Voice not available here';
      case _VoiceState.idle:
        return AppStrings.voiceStartPrompt;
    }
  }

  String _subtitle() {
    switch (_state) {
      case _VoiceState.idle:
        return AppStrings.voiceHint;
      case _VoiceState.listening:
        return _transcript.isEmpty
            ? AppStrings.voiceListeningHint
            : '"$_transcript"';
      case _VoiceState.done:
        return '"$_transcript"';
      case _VoiceState.error:
        return _parsed?.raw.isNotEmpty == true ? '"${_parsed!.raw}"' : _problem;
      case _VoiceState.denied:
      case _VoiceState.unsupported:
        return _problem;
    }
  }
}

/// Parsed result card — shows the real recognized category and amount.
/// The user reviews these before tapping "Use This", and the Add Expense
/// form stays fully editable afterwards.
class _ResultCard extends StatelessWidget {
  final String title;
  final double amount;
  final String categoryId;
  const _ResultCard({
    required this.title,
    required this.amount,
    required this.categoryId,
  });

  @override
  Widget build(BuildContext context) {
    final cat = SampleData.categoryById(categoryId);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColorsOf.card(context),
        border: Border.all(color: AppColorsOf.border(context)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: cat.color.withOpacity(0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(cat.icon, color: cat.color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyles.body(context, weight: FontWeight.w600),
                ),
                Text(cat.name, style: TextStyles.caption(context)),
              ],
            ),
          ),
          Text(
            Formatters.money(amount),
            style: TextStyles.money(
              context,
              size: 20,
              color: AppColors.primaryIndigo,
            ),
          ),
        ],
      ),
    );
  }
}
