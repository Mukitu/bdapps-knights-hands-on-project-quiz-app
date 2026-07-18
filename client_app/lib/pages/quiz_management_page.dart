import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../models/question.dart';
import '../utils/theme/app_colors.dart';
import '../widgets/common/glass_card.dart';
import '../widgets/common/gradient_button.dart';
import '../widgets/common/section_header.dart';

class QuizManagementPage extends StatefulWidget {
  const QuizManagementPage({super.key});

  @override
  State<QuizManagementPage> createState() => _QuizManagementPageState();
}

class _QuizManagementPageState extends State<QuizManagementPage> {
  final List<Question> questions = [];

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _categoryController = TextEditingController();
  final _questionController = TextEditingController();

  final List<TextEditingController> _optionControllers = List.generate(
    4,
    (_) => TextEditingController(),
  );

  int _correctOptionIndex = -1;

  @override
  void dispose() {
    _titleController.dispose();
    _categoryController.dispose();
    _questionController.dispose();
    for (final c in _optionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _addQuestion() {
    if (!_formKey.currentState!.validate()) return;
    if (_correctOptionIndex == -1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select the correct option')),
      );
      return;
    }
    final options = List.generate(
      4,
      (index) => _optionControllers[index].text.trim(),
    );
    setState(() {
      questions.add(
        Question(
          text: _questionController.text.trim(),
          options: options,
          correctOptionIndex: _correctOptionIndex,
        ),
      );
      _questionController.clear();
      for (var controller in _optionControllers) {
        controller.clear();
      }
      _correctOptionIndex = -1;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Question added')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: SectionHeader(
                title: 'Quiz builder',
                subtitle:
                    'Compose a custom quiz with questions and correct answers.',
                icon: Icons.build_rounded,
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _titleController,
                              decoration: const InputDecoration(
                                labelText: 'Quiz title',
                                prefixIcon: Icon(Icons.title_rounded),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Please enter a quiz title'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _categoryController,
                              decoration: const InputDecoration(
                                labelText: 'Quiz category',
                                prefixIcon: Icon(Icons.category_rounded),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Please enter a category'
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      GlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Add question',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _questionController,
                              decoration: const InputDecoration(
                                labelText: 'New question',
                                prefixIcon: Icon(Icons.help_outline),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Please enter a question'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            ...List.generate(
                              _optionControllers.length,
                              (index) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Row(
                                  children: [
                                    GestureDetector(
                                      onTap: () => setState(
                                        () => _correctOptionIndex = index,
                                      ),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: _correctOptionIndex == index
                                              ? AppColors.emerald500
                                              : Colors.transparent,
                                          border: Border.all(
                                            color: _correctOptionIndex == index
                                                ? AppColors.emerald500
                                                : Theme.of(
                                                    context,
                                                  ).colorScheme.outlineVariant,
                                            width: 2,
                                          ),
                                        ),
                                        child: _correctOptionIndex == index
                                            ? const Icon(
                                                Icons.check_rounded,
                                                color: Colors.white,
                                                size: 18,
                                              )
                                            : null,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _optionControllers[index],
                                        decoration: InputDecoration(
                                          labelText: 'Option ${index + 1}',
                                        ),
                                        validator: (v) =>
                                            (v == null || v.trim().isEmpty)
                                            ? 'Please enter option ${index + 1}'
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            GradientButton(
                              label: 'Add question',
                              icon: Icons.add_circle_outline_rounded,
                              onPressed: _addQuestion,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (questions.isNotEmpty) ...[
                        SectionHeader(
                          title: 'Preview',
                          subtitle:
                              '${questions.length} question${questions.length == 1 ? '' : 's'} ready',
                          icon: Icons.list_alt_rounded,
                        ),
                        const SizedBox(height: 10),
                        ...List.generate(
                          questions.length,
                          (index) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: GlassCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Q${index + 1}. ${questions[index].text}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 10),
                                  ...List.generate(
                                    questions[index].options.length,
                                    (optIndex) {
                                      final isCorrect =
                                          optIndex ==
                                          questions[index].correctOptionIndex;
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 4,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              isCorrect
                                                  ? Icons.check_circle_rounded
                                                  : Icons
                                                        .radio_button_unchecked_rounded,
                                              color: isCorrect
                                                  ? AppColors.emerald500
                                                  : Theme.of(context)
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                              size: 16,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                questions[index]
                                                    .options[optIndex],
                                                style: TextStyle(
                                                  color: isCorrect
                                                      ? AppColors.emerald700
                                                      : Theme.of(context)
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                  fontWeight: isCorrect
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ).animate().fadeIn(duration: 260.ms),
                          ),
                        ),
                      ],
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
}
