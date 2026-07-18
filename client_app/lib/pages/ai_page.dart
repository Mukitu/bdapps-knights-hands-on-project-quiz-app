import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../models/question.dart';
import '../providers/ai_provider.dart';
import '../services/firestore_service.dart';
import '../utils/theme/app_colors.dart';
import '../widgets/common/premium_gate.dart';

class AiPage extends StatefulWidget {
  const AiPage({super.key});

  @override
  State<AiPage> createState() => _AiPageState();
}

class _AiPageState extends State<AiPage> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late AiProvider _aiProvider;

  @override
  void initState() {
    super.initState();
    _aiProvider = context.read<AiProvider>();
    _aiProvider.addListener(_scrollToBottom);
  }

  @override
  void dispose() {
    _aiProvider.removeListener(_scrollToBottom);
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _sendMessage() {
    final text = _textController.text.trim();
    if (text.isEmpty || _aiProvider.isGenerating) return;
    _aiProvider.sendMessage(text);
    _textController.clear();
    _scrollToBottom();
  }

  Widget _buildMessageBubble({
    required String text,
    required bool isUser,
    required bool isGenerating,
    List<Question>? generatedQuiz,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isBot = !isUser;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (isBot)
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
          if (isBot) const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: isUser ? AppColors.brandGradientBold : null,
                color: isUser ? null : scheme.surfaceContainerLow,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                border: isUser
                    ? null
                    : Border.all(color: scheme.outlineVariant),
              ),
              child: isGenerating && text.isEmpty
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          text,
                          style: TextStyle(
                            color: isUser ? Colors.white : scheme.onSurface,
                            fontSize: 14,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (generatedQuiz != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.quiz_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${generatedQuiz.length} quiz questions ready',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    try {
                                      final jsonList = generatedQuiz
                                          .map((q) => q.toJson())
                                          .toList();
                                      await FirestoreService()
                                          .saveGeneratedQuiz(
                                            'AI Generated',
                                            jsonList,
                                          );
                                      if (mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Quiz saved to Firestore!',
                                            ),
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(content: Text('Error: $e')),
                                        );
                                      }
                                    }
                                  },
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                  ),
                                  child: const Text('Save'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: PremiumGate(
          featureName: 'AI Chat',
          child: Consumer<AiProvider>(
            builder: (context, provider, child) {
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            gradient: AppColors.brandGradientBold,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.emerald500.withValues(
                                  alpha: 0.4,
                                ),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Quiz Helper',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              Text(
                                provider.isQuizGenerationMode
                                    ? 'Quiz generation mode'
                                    : 'Chat mode',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Material(
                          color: Colors.transparent,
                          child: Row(
                            children: [
                              Text(
                                'Quiz mode',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              Switch(
                                value: provider.isQuizGenerationMode,
                                onChanged: provider.toggleQuizGenerationMode,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      itemCount:
                          provider.messages.length +
                          (provider.isGenerating ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == provider.messages.length) {
                          return _buildMessageBubble(
                            text: provider.currentGeneratingText,
                            isUser: false,
                            isGenerating: true,
                          );
                        }
                        final message = provider.messages[index];
                        return _buildMessageBubble(
                          text: message.text,
                          isUser: message.isUser,
                          isGenerating: false,
                          generatedQuiz: message.generatedQuiz,
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _textController,
                            decoration: InputDecoration(
                              hintText: provider.isQuizGenerationMode
                                  ? 'Topic for quiz...'
                                  : 'Ask anything...',
                              prefixIcon: const Icon(Icons.chat_bubble_outline),
                            ),
                            onSubmitted: provider.isGenerating
                                ? null
                                : (_) => _sendMessage(),
                            textInputAction: TextInputAction.send,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          decoration: BoxDecoration(
                            gradient: AppColors.brandGradientBold,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: provider.isGenerating
                                  ? null
                                  : _sendMessage,
                              child: SizedBox(
                                width: 54,
                                height: 54,
                                child: provider.isGenerating
                                    ? const Padding(
                                        padding: EdgeInsets.all(16),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor: AlwaysStoppedAnimation(
                                            Colors.white,
                                          ),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.send_rounded,
                                        color: Colors.white,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ).animate().slideY(begin: 0.2, end: 0, duration: 300.ms),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
