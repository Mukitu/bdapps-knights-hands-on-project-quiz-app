import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_route.dart';
import '../models/question.dart';
import '../providers/quiz_provider.dart';
import '../utils/theme/app_colors.dart';
import '../widgets/common/brand_mark.dart';
import '../widgets/common/error_state.dart';

class QuizLoadingPage extends StatefulWidget {
  const QuizLoadingPage({super.key});

  @override
  State<QuizLoadingPage> createState() => _QuizLoadingPageState();
}

class _QuizLoadingPageState extends State<QuizLoadingPage> {
  late Future<List<Question>> _questionsFuture;

  @override
  void initState() {
    super.initState();
    fetchQuestions();
  }

  void fetchQuestions() {
    setState(() {
      _questionsFuture = context.read<QuizProvider>().fetchQuestions();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final categoryName = context.read<QuizProvider>().categoryName;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => context.go(AppRoute.home),
        ),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.emerald500.withValues(alpha: 0.18),
              scheme.surface,
            ],
          ),
        ),
        child: SafeArea(
          child: FutureBuilder<List<Question>>(
            future: _questionsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Center(
                        child: const BrandMark(size: 72)
                            .animate(
                              onPlay: (controller) => controller.repeat(),
                            )
                            .shimmer(duration: 1400.ms, color: Colors.white),
                      ),
                      const SizedBox(height: 28),
                      Hero(
                        tag: 'category-$categoryName',
                        child: Material(
                          type: MaterialType.transparency,
                          child: Text(
                            categoryName,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Curating 10 questions for you…',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 36),
                      const SizedBox(
                        width: 220,
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          borderRadius: BorderRadius.all(Radius.circular(8)),
                        ),
                      ),
                    ],
                  ),
                );
              } else if (snapshot.hasError) {
                return Center(
                  child: ErrorState(
                    title: 'Could not load quiz',
                    message: '${snapshot.error}',
                    onRetry: fetchQuestions,
                  ),
                );
              } else if (snapshot.hasData) {
                final questions = snapshot.data!;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  context.replace(AppRoute.quizQuestion, extra: questions);
                });
                return const SizedBox.shrink();
              }
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
  }
}
