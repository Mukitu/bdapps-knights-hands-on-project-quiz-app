import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_route.dart';
import '../models/quiz_result.dart';
import '../providers/ai_provider.dart';
import '../providers/quiz_provider.dart';
import '../providers/scoreboard_provider.dart';
import '../utils/logger.dart';
import '../utils/theme/app_colors.dart';
import '../widgets/common/glass_card.dart';
import '../widgets/score_circle.dart';
import '../widgets/share_card.dart';

class ResultPage extends StatefulWidget {
  final QuizResult result;

  const ResultPage({super.key, required this.result});

  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  bool _shareBusy = false;
  bool _didSubmit = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Persist the result to Firestore atomically (no duplicate on
      // Play Again — the QuizProvider carries an idempotency key).
      await context.read<QuizProvider>().submitResult();

      if (!mounted) return;

      // Mirror the result into the legacy `scoreboard` collection so the
      // existing UI (Profile history list etc.) keeps working unchanged.
      await context.read<ScoreboardProvider>().saveQuizResult(widget.result);

      if (!mounted) return;

      // Trigger AI explanations for wrong answers.
      final wrongAnswers = <Map<String, dynamic>>[];
      for (var i = 0; i < widget.result.questions.length; i++) {
        final q = widget.result.questions[i];
        final selected = widget.result.selectedAnswers[i];
        final isSkipped = selected == null;
        final isCorrect = selected == q.correctOptionIndex;
        if (!isSkipped && !isCorrect) {
          wrongAnswers.add({
            'index': i,
            'question': q.text,
            'selectedAnswer': q.options[selected],
            'correctAnswer': q.options[q.correctOptionIndex],
          });
        }
      }
      if (wrongAnswers.isNotEmpty) {
        context.read<AiProvider>().fetchExplanationsBatch(wrongAnswers);
      }

      if (mounted) {
        setState(() => _didSubmit = true);
      }
    });
  }

  String get _publicUrl {
    final id = widget.result.quizRunId;
    return 'https://quizapp.com/result/$id';
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final scheme = Theme.of(context).colorScheme;
    final accuracy = result.accuracy;
    final quiz = context.watch<QuizProvider>();

    final (scoreColor, scoreLabel, scoreIcon) = accuracy >= 0.7
        ? (AppColors.emerald500, 'Excellent!', Icons.emoji_events_rounded)
        : accuracy >= 0.5
        ? (const Color(0xFFF59E0B), 'Good Job!', Icons.thumb_up_rounded)
        : (AppColors.error, 'Keep Practicing', Icons.refresh_rounded);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Quiz results'),
        backgroundColor: Colors.transparent,
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scoreColor.withValues(alpha: 0.18),
              scoreColor.withValues(alpha: 0.05),
              scheme.surface,
            ],
            stops: const [0.0, 0.4, 1.0],
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            children: [
              Center(
                child: Transform.scale(
                  scale: 1.5,
                  child: Lottie.network(
                    'https://lottie.host/62f15475-3f56-4f84-8906-116af7888159/5e016EA2YU.json',
                    width: 100,
                    height: 100,
                    repeat: false,
                    fit: BoxFit.cover,
                  ),
                ).animate().scale(duration: 600.ms, curve: Curves.easeOutBack),
              ),
              const SizedBox(height: 12),
              Text(
                scoreLabel,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  color: scoreColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: ScoreCircle(result: result, color: scoreColor),
              ),
              const SizedBox(height: 16),
              if (_didSubmit && quiz.userRank != null)
                Center(child: _RankPill(rank: quiz.userRank!)),
              const SizedBox(height: 24),
              GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 18,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _StatPill(
                      icon: Icons.check_circle_rounded,
                      label: 'Correct',
                      value: '${result.correctCount}',
                      color: AppColors.emerald500,
                    ),
                    _StatPill(
                      icon: Icons.cancel_rounded,
                      label: 'Wrong',
                      value: '${result.wrongCount}',
                      color: AppColors.error,
                    ),
                    _StatPill(
                      icon: Icons.timer_off_rounded,
                      label: 'Skipped',
                      value: '${result.skippedCount}',
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _shareBusy ? null : _shareResult,
                    icon: _shareBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.share_rounded),
                    label: Text(_shareBusy ? 'Preparing…' : 'Share Result'),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                child: Text(
                  'Answer review',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              ...List.generate(result.questions.length, (i) {
                final q = result.questions[i];
                final selected = result.selectedAnswers[i];
                final isCorrect = selected == q.correctOptionIndex;
                final isSkipped = selected == null;

                final color = isSkipped
                    ? scheme.outlineVariant
                    : isCorrect
                    ? AppColors.emerald500
                    : AppColors.error;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GlassCard(
                    padding: const EdgeInsets.all(16),
                    borderColor: color.withValues(alpha: 0.35),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isSkipped
                                    ? Icons.timer_off_outlined
                                    : isCorrect
                                    ? Icons.check_circle_outline
                                    : Icons.cancel_outlined,
                                color: color,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Q${i + 1}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const Spacer(),
                            if (isSkipped)
                              const _ReviewBadge(
                                label: 'Skipped',
                                color: Color(0xFF94A3B8),
                              )
                            else if (isCorrect)
                              const _ReviewBadge(
                                label: '+1 pt',
                                color: AppColors.emerald500,
                              )
                            else
                              const _ReviewBadge(
                                label: 'Wrong',
                                color: AppColors.error,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          q.text,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 10),
                        if (!isSkipped && !isCorrect) ...[
                          _AnswerRow(
                            prefix: 'Your answer',
                            text: q.options[selected],
                            color: AppColors.error,
                          ),
                          const SizedBox(height: 4),
                        ],
                        _AnswerRow(
                          prefix: 'Correct',
                          text: q.options[q.correctOptionIndex],
                          color: AppColors.emerald500,
                        ),
                        if (!isSkipped && !isCorrect) ...[
                          const SizedBox(height: 12),
                          _AiExplanationWidget(questionIndex: i),
                        ],
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          context.read<QuizProvider>().reset();
                          context.go(AppRoute.home);
                        },
                        icon: const Icon(Icons.home_outlined),
                        label: const Text('Home'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          // Play Again uses the SAME questions list — this
                          // intentionally reuses the QuizProvider's existing
                          // state (questions + selections). We restart from
                          // the first question, which generates a NEW
                          // quizRunId, so the next result save is still a
                          // fresh entry, never a duplicate of the just-finished
                          // quiz.
                          context.read<QuizProvider>().startQuiz(
                            widget.result.questions,
                          );
                          context.go(
                            AppRoute.quizQuestion,
                            extra: widget.result.questions,
                          );
                        },
                        icon: const Icon(Icons.replay_rounded),
                        label: const Text('Play again'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _shareResult() async {
    if (_shareBusy) return;
    setState(() => _shareBusy = true);
    try {
      final quiz = context.read<QuizProvider>();
      Uint8List? bytes;
      try {
        bytes = await buildShareCardBytes(
          result: widget.result,
          rank: quiz.userRank,
          publicUrl: _publicUrl,
        );
      } catch (e, st) {
        AppLogger.warn(
          'Could not build share card PNG',
          error: e,
          stackTrace: st,
        );
      }

      final text =
          'I scored ${widget.result.score} pts (${(widget.result.accuracy * 100).toStringAsFixed(0)}%) '
          'in "${widget.result.categoryName}" on Quiz_App! Can you beat me? $_publicUrl';

      if (bytes != null) {
        await SharePlus.instance.share(
          ShareParams(
            text: text,
            subject: 'My Quiz_App result',
            files: [
              XFile.fromData(
                bytes,
                mimeType: 'image/png',
                name: 'quiz_result_${widget.result.quizRunId}.png',
              ),
            ],
          ),
        );
      } else {
        await SharePlus.instance.share(ShareParams(text: text));
      }
    } finally {
      if (mounted) setState(() => _shareBusy = false);
    }
  }
}

class _RankPill extends StatelessWidget {
  final int rank;
  const _RankPill({required this.rank});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        gradient: AppColors.brandGradientBold,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.military_tech_rounded,
            color: Colors.white,
            size: 18,
          ),
          const SizedBox(width: 6),
          Text(
            'Current rank #$rank',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _ReviewBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _ReviewBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _AnswerRow extends StatelessWidget {
  final String prefix;
  final String text;
  final Color color;

  const _AnswerRow({
    required this.prefix,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$prefix: ',
          style: TextStyle(
            fontSize: 12,
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: color.withValues(alpha: 0.9),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _AiExplanationWidget extends StatelessWidget {
  final int questionIndex;

  const _AiExplanationWidget({required this.questionIndex});

  @override
  Widget build(BuildContext context) {
    return Consumer<AiProvider>(
      builder: (context, aiProvider, child) {
        if (aiProvider.isGeneratingExplanations) {
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: AppColors.brandGradientSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text(
                  'Generating AI explanation…',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          );
        }

        final explanation = aiProvider.explanations[questionIndex];
        if (explanation == null) {
          return const SizedBox.shrink();
        }

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: AppColors.brandGradientSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      gradient: AppColors.brandGradient,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.white,
                      size: 14,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'AI explanation',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                explanation,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
