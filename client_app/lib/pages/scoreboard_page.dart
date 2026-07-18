import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/scoreboard_provider.dart';
import '../utils/theme/app_colors.dart';
import '../widgets/common/empty_state.dart';
import '../widgets/common/section_header.dart';
import '../widgets/podium_widget.dart';
import '../widgets/score_card_widget.dart';
import '../widgets/scoreboard_time_toggle.dart';

class ScoreboardPage extends StatefulWidget {
  const ScoreboardPage({super.key});

  @override
  State<ScoreboardPage> createState() => _ScoreboardPageState();
}

class _ScoreboardPageState extends State<ScoreboardPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Start streaming the global leaderboard so updates appear live.
      context.read<ScoreboardProvider>().watchLeaderboard();
      context.read<ScoreboardProvider>().watchUserProfile();
      context.read<ScoreboardProvider>().refreshRank();
    });
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    context.read<ScoreboardProvider>().stopWatchingLeaderboard();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      context.read<ScoreboardProvider>().fetchNextGlobalPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ScoreboardProvider>(
      builder: (context, scoreboard, child) {
        final history = scoreboard.history;
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: SectionHeader(
                    title: 'Leaderboard',
                    subtitle: 'See where you stand among the best.',
                    icon: Icons.emoji_events_rounded,
                  ),
                ),
                if (scoreboard.myRank != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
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
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Your current rank: #${scoreboard.myRank}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: ScoreboardTimeToggle(
                    selectedFilter: scoreboard.selectedScoreboardFilter,
                    onFilterChanged: (String value) {
                      scoreboard.selectedScoreboardFilter = value;
                    },
                  ),
                ),
                Expanded(
                  child: scoreboard.history.isEmpty && scoreboard.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : history.isEmpty
                      ? Center(
                          child: EmptyState(
                            title: 'No scores recorded yet',
                            icon: Icons.emoji_events_outlined,
                            subtitle:
                                'Complete a quiz to land on the global board.',
                            actionLabel: 'Refresh',
                            onAction: () =>
                                scoreboard.fetchNextGlobalPage(refresh: true),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => scoreboard.onRefreshGlobalScores(),
                          child: Builder(
                            builder: (context) {
                              final remaining = history.skip(3).toList();
                              return CustomScrollView(
                                controller: _scrollController,
                                slivers: [
                                  SliverToBoxAdapter(
                                    child: SizedBox(
                                      height: 320,
                                      child: PodiumWidget(
                                        topUsers: history.take(3).toList(),
                                      ),
                                    ),
                                  ),
                                  SliverPadding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      16,
                                      20,
                                      32,
                                    ),
                                    sliver: SliverList(
                                      delegate: SliverChildBuilderDelegate(
                                        (context, index) {
                                          if (index >= remaining.length) {
                                            return const Padding(
                                              padding: EdgeInsets.symmetric(
                                                vertical: 16,
                                              ),
                                              child: Center(
                                                child:
                                                    CircularProgressIndicator(),
                                              ),
                                            );
                                          }
                                          final score = remaining[index];
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 10,
                                            ),
                                            child: ScoreCardWidget(
                                              entry: score,
                                              rank: index + 4,
                                            ),
                                          );
                                        },
                                        childCount:
                                            remaining.length +
                                            (scoreboard.hasMoreGlobalScores
                                                ? 1
                                                : 0),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
