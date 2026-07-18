import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_route.dart';
import '../models/quiz_category.dart';
import '../providers/quiz_provider.dart';
import '../providers/subscription_provider.dart';
import '../utils/theme/app_colors.dart';

/// Hero card for a single quiz category.
///
/// Image loading
/// -------------
/// `category.imageUrl` may be either:
///
///   * a `http(s)://…` URL — routed through [CachedNetworkImage] (network
///     cache + placeholder + errorWidget), or
///   * an `assets/…` path — routed through [Image.asset] so the thumbnail
///     ships inside the app binary and never needs network access.
///
/// This keeps the dashboard responsive even on flaky networks and lets us
/// ship new categories in a release without a backend round-trip.
class QuizCategoryWidget extends StatelessWidget {
  const QuizCategoryWidget({super.key, required this.category});

  final QuizCategory category;

  /// `true` when [QuizCategory.imageUrl] is a bundled asset path rather
  /// than a remote URL.
  bool get _isAsset => category.imageUrl.startsWith('assets/');

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(28);

    // `context.watch` makes this widget rebuild every time the
    // subscription state changes, so `isSubscribed` always reflects the
    // latest server-verified value (not a stale `read()` snapshot).
    final subscription = context.watch<SubscriptionProvider>();

    return Hero(
      tag: 'category-${category.slug}',
      child: Semantics(
        label:
            '${category.name} quiz category, '
            '${category.questionCount} questions',
        button: true,
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: () {
              // Re-check at tap-time too — even if a rebuild is in
              // flight, the *current* value is what matters for the gate.
              if (!subscription.isSubscribed) {
                context.go(AppRoute.subscription);
                return;
              }

              context.read<QuizProvider>().setCategoryName(category.name);
              context.push(AppRoute.quizLoading);
            },
            child: ClipRRect(
              borderRadius: radius,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _ThumbnailLayer(
                    imageUrl: category.imageUrl,
                    color: category.color,
                    isAsset: _isAsset,
                  ),
                  // Gradient overlay for readability.
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0xA6000000),
                          Color(0x1A000000),
                          Color(0x8C000000),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Icon(
                            category.icon,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          category.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                height: 1.15,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.quiz_outlined,
                              color: Colors.white70,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${category.questionCount} questions',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders either an asset image or a network-cached image for a category
/// thumbnail, with a graceful gradient + icon fallback if the image fails
/// to load.
class _ThumbnailLayer extends StatelessWidget {
  const _ThumbnailLayer({
    required this.imageUrl,
    required this.color,
    required this.isAsset,
  });

  final String imageUrl;
  final Color color;
  final bool isAsset;

  @override
  Widget build(BuildContext context) {
    if (isAsset) {
      return Image.asset(
        imageUrl,
        fit: BoxFit.cover,
        // `cacheWidth` keeps the decoded image at a sensible pixel size
        // so we don't blow up RAM on the 4× displays.
        cacheWidth: 800,
        errorBuilder: (context, error, stackTrace) => _fallback(context),
        frameBuilder: (context, child, frame, wasSyncLoaded) {
          if (wasSyncLoaded) return child;
          if (frame != null) return child;
          // Show a brand-coloured placeholder until the asset decodes.
          return _placeholder(context);
        },
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: BoxFit.cover,
      placeholder: (context, url) => _placeholder(context),
      errorWidget: (context, url, error) => _fallback(context),
    );
  }

  Widget _placeholder(BuildContext context) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          color.withValues(alpha: 0.6),
          AppColors.slate900.withValues(alpha: 0.5),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: const Center(
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          valueColor: AlwaysStoppedAnimation(Colors.white),
        ),
      ),
    ),
  );

  Widget _fallback(BuildContext context) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [color.withValues(alpha: 0.85), AppColors.slate900],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Center(
      child: Icon(Icons.collections_rounded, color: Colors.white, size: 36),
    ),
  );
}
