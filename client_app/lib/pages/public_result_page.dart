import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../app_route.dart';
import '../models/quiz_result.dart';
import '../services/firestore_service.dart';
import '../utils/theme/app_colors.dart';
import '../widgets/share_card.dart';

/// Public, shareable view of a single quiz result.
///
/// Anyone — subscribed or not — can open
/// `https://quiz.skillproof.top/result/{runId}` (deep-linked into the
/// app) and see the share card. The doc lives in `public_results/{runId}`
/// so we never expose user-private data.
///
/// Note: in the mobile-only flow there is no login/signup screen to push
/// after viewing a public result. The CTA therefore sends the user back
/// to `/home` (or `/subscription-required` if they aren't subscribed —
/// `AppRoute.redirect` handles the bounce automatically).
class PublicResultPage extends StatefulWidget {
  final String quizRunId;

  const PublicResultPage({super.key, required this.quizRunId});

  @override
  State<PublicResultPage> createState() => _PublicResultPageState();
}

class _PublicResultPageState extends State<PublicResultPage> {
  late Future<DocumentSnapshotResult> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<DocumentSnapshotResult> _load() async {
    final snap = await FirestoreService().getPublicResult(widget.quizRunId);
    if (!snap.exists) {
      return DocumentSnapshotResult._missing();
    }
    return DocumentSnapshotResult._found(
      QuizResult.fromFirestore(snap.data() as Map<String, dynamic>),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shared Result'),
        actions: [
          IconButton(
            tooltip: 'Copy link',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () {
              final link =
                  'https://quiz.skillproof.top/result/${widget.quizRunId}';
              Clipboard.setData(ClipboardData(text: link));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Link copied to clipboard')),
              );
            },
          ),
        ],
      ),
      body: FutureBuilder<DocumentSnapshotResult>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snap.hasData || !snap.data!.found) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'This result is no longer available.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16),
                ),
              ),
            );
          }
          final result = snap.data!.result!;
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ShareCard(
                      result: result,
                      rank: null,
                      publicUrl:
                          'https://quiz.skillproof.top/result/${widget.quizRunId}',
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.emerald500,
                      ),
                      onPressed: () => context.go(AppRoute.home),
                      icon: const Icon(Icons.flash_on_rounded),
                      label: const Text('Take a quiz to beat this'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Tiny wrapper that lets us return either a found result or a "missing"
/// marker from the same Future without throwing.
class DocumentSnapshotResult {
  final bool found;
  final QuizResult? result;

  DocumentSnapshotResult._found(this.result) : found = true;
  DocumentSnapshotResult._missing() : found = false, result = null;

  // Aliased so we can read `getPublicResult()` (which returns a
  // `DocumentSnapshot`) without leaking that type out of the helper.
  factory DocumentSnapshotResult.fromSnapshot(dynamic snap, String runId) {
    if (snap == null || (snap.exists as bool? ?? false) == false) {
      return DocumentSnapshotResult._missing();
    }
    final data = snap.data() as Map<String, dynamic>?;
    if (data == null) return DocumentSnapshotResult._missing();
    return DocumentSnapshotResult._found(QuizResult.fromFirestore(data));
  }
}
