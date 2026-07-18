import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_route.dart';
import '../models/question.dart';
import '../providers/ai_provider.dart';
import '../providers/quiz_provider.dart';
import '../services/ai_service.dart' show AiConfigException;
import '../utils/theme/app_colors.dart';

class QuizQuestionPage extends StatefulWidget {
  final List<Question> questions;

  const QuizQuestionPage({super.key, required this.questions});

  @override
  State<QuizQuestionPage> createState() => _QuizQuestionPageState();
}

class _QuizQuestionPageState extends State<QuizQuestionPage> {
  late QuizProvider _quizProvider;

  @override
  void initState() {
    super.initState();
    _quizProvider = context.read<QuizProvider>();
    _quizProvider.addListener(_onQuizStatusChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _quizProvider.startQuiz(widget.questions);
    });
  }

  void _onQuizStatusChanged() {
    if (_quizProvider.status == QuizStatus.finished) {
      if (mounted) {
        context.go(AppRoute.quizResult, extra: _quizProvider.result);
      }
    }
  }

  @override
  void dispose() {
    _quizProvider.removeListener(_onQuizStatusChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Consumer<QuizProvider>(
      builder: (context, quiz, _) {
        if (quiz.questions.isEmpty) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              onPressed: () => context.go(AppRoute.home),
            ),
            title: Text(
              'Question ${quiz.currentIndex + 1} of ${quiz.questions.length}',
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppColors.brandGradientBold,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${quiz.score} pts',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.emerald500.withValues(alpha: 0.10),
                  scheme.surface,
                ],
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: 0,
                          end: quiz.secondsLeft / QuizProvider.totalSeconds,
                        ),
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOut,
                        builder: (context, value, _) => LinearProgressIndicator(
                          value: value,
                          minHeight: 8,
                          backgroundColor: scheme.surfaceContainerHigh,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Hero(
                                tag: 'category-${quiz.categoryName}',
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: Text(
                                    quiz.categoryName,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.emerald500.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.timer_rounded,
                                      size: 16,
                                      color: AppColors.emerald700,
                                    ),
                                    const SizedBox(width: 6),
                                    AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 220,
                                      ),
                                      child: Text(
                                        '${quiz.secondsLeft}s',
                                        key: ValueKey(quiz.secondsLeft),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.emerald700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.school_rounded,
                                  size: 14,
                                  color: scheme.onSecondaryContainer,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Easy',
                                  style: TextStyle(
                                    color: scheme.onSecondaryContainer,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            quiz.currentQuestion.text,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 18),
                          ...List.generate(
                            quiz.currentQuestion.options.length,
                            (index) {
                              final isSelected = quiz.currentAnswer == index;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _OptionTile(
                                  label: quiz.currentQuestion.options[index],
                                  index: index,
                                  isSelected: isSelected,
                                  hasAnswered: quiz.hasAnswered,
                                  onTap: () => quiz.selectedAnswer(index),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'quiz-hint-fab',
            onPressed: () => _showHintDialog(context, quiz.currentQuestion),
            icon: const Icon(Icons.lightbulb_outline_rounded),
            label: const Text('Hint'),
          ),
        );
      },
    );
  }

  void _showHintDialog(BuildContext context, Question currentQuestion) {
    showDialog(
      context: context,
      builder: (context) => _HintDialog(currentQuestion: currentQuestion),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.label,
    required this.index,
    required this.isSelected,
    required this.hasAnswered,
    required this.onTap,
  });

  final String label;
  final int index;
  final bool isSelected;
  final bool hasAnswered;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final letters = ['A', 'B', 'C', 'D', 'E', 'F'];
    final letter = letters[index.clamp(0, letters.length - 1)];

    final selectedColor = isSelected
        ? scheme.primary
        : (hasAnswered
              ? scheme.outlineVariant
              : scheme.primary.withValues(alpha: 0.06));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: selectedColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isSelected ? scheme.primary : scheme.outlineVariant,
          width: isSelected ? 1.6 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: hasAnswered ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white
                        : scheme.surfaceContainerLowest,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? Colors.white : scheme.outlineVariant,
                    ),
                  ),
                  child: Text(
                    letter,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: isSelected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: isSelected ? Colors.white : scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isSelected)
                  const Icon(Icons.check_circle_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HintDialog extends StatefulWidget {
  final Question currentQuestion;

  const _HintDialog({required this.currentQuestion});

  @override
  State<_HintDialog> createState() => _HintDialogState();
}

class _HintDialogState extends State<_HintDialog> {
  String _hintText = '';
  String? _errorMessage;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadHint();
  }

  Future<void> _loadHint() async {
    final aiRepo = context.read<AiProvider>().aiRepository;
    try {
      final hint = await aiRepo.generateHint(
        questionText: widget.currentQuestion.text,
        options: widget.currentQuestion.options,
      );
      if (!mounted) return;
      setState(() {
        _hintText = hint;
        _loading = false;
      });
    } on AiConfigException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Unable to generate a hint right now. Please try again.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.lightbulb_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          const Text('Hint'),
        ],
      ),
      content: _errorMessage != null
          ? Text(_errorMessage!)
          : _loading
          ? const SizedBox(
              height: 60,
              child: Center(child: CircularProgressIndicator()),
            )
          : SizedBox(
              width: 320,
              child: SingleChildScrollView(child: Text(_hintText)),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
