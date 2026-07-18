import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';

import '../app_route.dart';
import '../data/categories.dart';
import '../models/quiz_category.dart';
import '../widgets/category_type_widget.dart';
import '../widgets/common/metric_card.dart';
import '../widgets/common/subscription_status_card.dart';

/// Discover screen — shows the canonical category catalog.
///
/// Categories are now sourced from [Categories] (single source of truth)
/// instead of a hard-coded list inside this file. The Popular / New tabs
/// filter that catalog by the `popular` / `isNew` flags on each
/// [QuizCategory], so adding a new popular category only requires editing
/// `lib/data/categories.dart`.
class CategoryPage extends StatefulWidget {
  const CategoryPage({super.key});

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  /// Filter [Categories.allCategories] by tab. Currently the All tab shows
  /// every category; Popular / New use the canonical feature flags.
  List<QuizCategory> _filterCategories(String type) {
    switch (type) {
      case 'Popular':
        return Categories.popular;
      case 'New':
        return Categories.fresh;
      default:
        return Categories.allCategories;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final categories = Categories.allCategories;
    final totalQuestions = Categories.totalQuestions;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        body: SafeArea(
          child: NestedScrollView(
            headerSliverBuilder: (context, innerBoxScrolled) {
              return [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Discover',
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineLarge,
                              ),
                            ),
                            IconButton.filledTonal(
                              tooltip: 'Subscription',
                              onPressed: () =>
                                  context.push(AppRoute.subscription),
                              icon: const Icon(Icons.workspace_premium_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pick a topic and start a fresh streak.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        const SubscriptionStatusCard(),
                        const SizedBox(height: 18),
                        Row(
                              children: [
                                Expanded(
                                  child: MetricCard(
                                    label: 'Categories',
                                    value: '${categories.length}',
                                    icon: Icons.dashboard_rounded,
                                    accent: scheme.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: MetricCard(
                                    label: 'Questions',
                                    value: '$totalQuestions',
                                    icon: Icons.quiz_rounded,
                                    accent: scheme.secondary,
                                  ),
                                ),
                              ],
                            )
                            .animate()
                            .fadeIn(duration: 400.ms)
                            .slideY(begin: 0.1, end: 0, duration: 400.ms),
                        const SizedBox(height: 18),
                        Container(
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLowest.withValues(
                              alpha: 0.6,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          padding: const EdgeInsets.all(6),
                          child: TabBar(
                            splashBorderRadius: BorderRadius.circular(18),
                            indicator: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF10B981), Color(0xFF2563EB)],
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            indicatorSize: TabBarIndicatorSize.tab,
                            dividerColor: Colors.transparent,
                            labelColor: Colors.white,
                            unselectedLabelColor: scheme.onSurfaceVariant,
                            tabs: const [
                              Tab(text: 'All'),
                              Tab(text: 'Popular'),
                              Tab(text: 'New'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ];
            },
            body: TabBarView(
              children: [
                CategoryTypeWidget(categories: _filterCategories('All')),
                CategoryTypeWidget(categories: _filterCategories('Popular')),
                CategoryTypeWidget(categories: _filterCategories('New')),
              ],
            ),
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push(AppRoute.quizManagement),
          icon: const Icon(Icons.add_rounded),
          label: const Text('New quiz'),
        ),
      ),
    );
  }
}
