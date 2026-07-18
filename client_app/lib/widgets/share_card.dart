import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/quiz_result.dart';

/// Renders a polished PNG of a quiz result that can be attached to the
/// native share dialog (Android/iOS/Web).
///
/// Pure `dart:ui` so it has zero third-party dependency cost — the card is
/// rasterized via `PictureRecorder` → `toImage()` → `toByteData(png)`.
class ShareCard extends StatelessWidget {
  final QuizResult result;
  final int? rank;
  final String publicUrl;

  const ShareCard({
    super.key,
    required this.result,
    required this.rank,
    required this.publicUrl,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1 / 1.5,
      child: CustomPaint(
        painter: ShareCardPainter(
          result: result,
          rank: rank,
          publicUrl: publicUrl,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Rasterizes the [ShareCard] to PNG bytes (1080 × 1620 native res).
Future<Uint8List> buildShareCardBytes({
  required QuizResult result,
  required int? rank,
  required String publicUrl,
  double pixelRatio = 3.0,
}) async {
  final width = 360.0 * pixelRatio;
  final height = 540.0 * pixelRatio;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  // Wrap with a logical-size transform so painters can use 360x540 units.
  canvas.scale(pixelRatio);
  final repaint = ShareCardPainter(
    result: result,
    rank: rank,
    publicUrl: publicUrl,
  );
  repaint.paint(canvas, const Size(360, 540));

  final picture = recorder.endRecording();
  final image = await picture.toImage(width.toInt(), height.toInt());
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (byteData == null) {
    throw StateError('Could not encode share card to PNG.');
  }
  return byteData.buffer.asUint8List();
}

class ShareCardPainter extends CustomPainter {
  final QuizResult result;
  final int? rank;
  final String publicUrl;

  ShareCardPainter({
    required this.result,
    required this.rank,
    required this.publicUrl,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = _radius;

    // Background — emerald → indigo gradient (matches ProfilePage).
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF059669), Color(0xFF1D4ED8)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    _drawRoundedRect(canvas, Rect.fromLTWH(0, 0, w, h), r, bgPaint);

    // Soft radial highlight in the top-right.
    final highlight = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.7, -0.9),
        radius: 1.0,
        colors: [
          const Color(0xFF34D399).withValues(alpha: 0.45),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    _drawRoundedRect(canvas, Rect.fromLTWH(0, 0, w, h), r, highlight);

    // White "card" panel inside.
    final cardInset = 18.0;
    final cardRect = Rect.fromLTWH(
      cardInset,
      110,
      w - cardInset * 2,
      h - 110 - 60,
    );
    final cardPaint = Paint()..color = Colors.white;
    _drawRoundedRect(canvas, cardRect, 22, cardPaint);

    // Score circle (centered).
    final cx = w / 2;
    final cy = cardRect.top + 130;

    final ringBg = Paint()..color = const Color(0xFFE5E7EB);
    canvas.drawCircle(Offset(cx, cy), 70, ringBg);
    final ringFg = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF10B981), Color(0xFF3B82F6)],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 70));
    final sweep = (result.accuracy * 2 * 3.14159265).clamp(0.0, 6.28);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: 70),
      -1.5708, // -90deg
      sweep,
      false,
      ringFg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round,
    );

    // Score text inside ring.
    _drawText(
      canvas,
      '${result.score}',
      Offset(cx, cy - 4),
      fontSize: 36,
      fontWeight: FontWeight.w900,
      color: const Color(0xFF0F172A),
      align: TextAlign.center,
      width: 140,
    );
    _drawText(
      canvas,
      'of ${result.totalQuestions}',
      Offset(cx, cy + 26),
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: const Color(0xFF64748B),
      align: TextAlign.center,
      width: 140,
    );

    // Stat pills row.
    final pillsY = cy + 90;
    final pillW = (cardRect.width - 32 - 16) / 3; // 3 pills w/ 8px gaps
    _drawStatPill(
      canvas,
      Rect.fromLTWH(cardRect.left + 16, pillsY, pillW, 56),
      'Accuracy',
      '${(result.accuracy * 100).toStringAsFixed(0)}%',
      const Color(0xFF10B981),
    );
    _drawStatPill(
      canvas,
      Rect.fromLTWH(cardRect.left + 16 + pillW + 8, pillsY, pillW, 56),
      'XP',
      '+${result.xpEarned}',
      const Color(0xFFF59E0B),
    );
    _drawStatPill(
      canvas,
      Rect.fromLTWH(cardRect.left + 16 + (pillW + 8) * 2, pillsY, pillW, 56),
      'Rank',
      rank == null ? '—' : '#$rank',
      const Color(0xFF3B82F6),
    );

    // Category + name.
    final metaY = pillsY + 76;
    _drawText(
      canvas,
      result.categoryName,
      Offset(cardRect.left + 20, metaY),
      fontSize: 18,
      fontWeight: FontWeight.w800,
      color: const Color(0xFF0F172A),
      width: cardRect.width - 40,
    );
    _drawText(
      canvas,
      result.userName.isEmpty ? 'Quiz Champion' : result.userName,
      Offset(cardRect.left + 20, metaY + 28),
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: const Color(0xFF64748B),
      width: cardRect.width - 40,
    );

    // Footer (Quiz_App brand + date + link).
    final footerY = h - 44;
    _drawText(
      canvas,
      'Quiz_App',
      Offset(28, footerY),
      fontSize: 16,
      fontWeight: FontWeight.w900,
      color: Colors.white,
    );
    _drawText(
      canvas,
      _formatDate(DateTime.now()),
      Offset(w - 28, footerY),
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: Colors.white.withValues(alpha: 0.85),
      align: TextAlign.right,
      width: w - 56,
    );

    // Top header inside gradient.
    _drawText(
      canvas,
      'Quiz Result',
      Offset(w / 2, 36),
      fontSize: 22,
      fontWeight: FontWeight.w900,
      color: Colors.white,
      align: TextAlign.center,
      width: w - 32,
    );
    _drawText(
      canvas,
      '${result.difficulty.toUpperCase()} · ${result.correctCount}/${result.totalQuestions} correct',
      Offset(w / 2, 70),
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: Colors.white.withValues(alpha: 0.85),
      align: TextAlign.center,
      width: w - 32,
    );

    // Public URL just inside the white card.
    final urlY = cardRect.bottom - 36;
    _drawText(
      canvas,
      publicUrl,
      Offset(cardRect.left + 20, urlY),
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: const Color(0xFF3B82F6),
      width: cardRect.width - 40,
    );
  }

  static const double _radius = 24;

  void _drawRoundedRect(Canvas c, Rect rect, double r, Paint paint) {
    c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)), paint);
  }

  void _drawStatPill(
    Canvas c,
    Rect rect,
    String label,
    String value,
    Color accent,
  ) {
    final bg = Paint()..color = accent.withValues(alpha: 0.10);
    c.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(12)), bg);
    _drawText(
      c,
      value,
      Offset(rect.center.dx, rect.top + 18),
      fontSize: 16,
      fontWeight: FontWeight.w900,
      color: accent,
      align: TextAlign.center,
      width: rect.width,
    );
    _drawText(
      c,
      label,
      Offset(rect.center.dx, rect.top + 38),
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: const Color(0xFF64748B),
      align: TextAlign.center,
      width: rect.width,
    );
  }

  /// Renders a single line of text at [offset] using `Paragraph` so we get
  /// exact alignment control without `TextPainter.layout` headaches.
  void _drawText(
    Canvas c,
    String text,
    Offset offset, {
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w500,
    Color color = Colors.black,
    TextAlign align = TextAlign.left,
    double width = 200,
  }) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: align,
              fontSize: fontSize,
              fontWeight: fontWeight,
              fontFamily: 'Roboto',
            ),
          )
          ..pushStyle(ui.TextStyle(color: color))
          ..addText(text);

    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: width));

    double dx = offset.dx;
    if (align == TextAlign.center) {
      dx = offset.dx - width / 2;
    } else if (align == TextAlign.right) {
      dx = offset.dx - width;
    }
    c.drawParagraph(paragraph, Offset(dx, offset.dy - paragraph.height / 2));
    paragraph.dispose();
  }

  static String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  bool shouldRepaint(covariant ShareCardPainter oldDelegate) {
    return oldDelegate.result.quizRunId != result.quizRunId ||
        oldDelegate.rank != rank ||
        oldDelegate.publicUrl != publicUrl;
  }
}
