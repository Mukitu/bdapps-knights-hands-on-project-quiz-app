import 'package:flutter/material.dart';

/// Quiz_App — Premium brand palette.
///
/// The palette pairs a primary emerald with a royal blue accent and
/// warm neutrals. Glass surfaces and subtle gradients are layered on
/// top to deliver a 2026 SaaS aesthetic.
class AppColors {
  AppColors._();

  // Primary — Emerald
  static const Color emerald50 = Color(0xFFECFDF5);
  static const Color emerald100 = Color(0xFFD1FAE5);
  static const Color emerald200 = Color(0xFFA7F3D0);
  static const Color emerald300 = Color(0xFF6EE7B7);
  static const Color emerald400 = Color(0xFF34D399);
  static const Color emerald500 = Color(0xFF10B981);
  static const Color emerald600 = Color(0xFF059669);
  static const Color emerald700 = Color(0xFF047857);
  static const Color emerald800 = Color(0xFF065F46);
  static const Color emerald900 = Color(0xFF064E3B);

  // Accent — Royal Blue
  static const Color blue50 = Color(0xFFEFF6FF);
  static const Color blue100 = Color(0xFFDBEAFE);
  static const Color blue200 = Color(0xFFBFDBFE);
  static const Color blue400 = Color(0xFF60A5FA);
  static const Color blue500 = Color(0xFF2563EB);
  static const Color blue600 = Color(0xFF1D4ED8);
  static const Color blue700 = Color(0xFF1E40AF);
  static const Color blue900 = Color(0xFF0B1F4E);

  // Neutrals
  static const Color white = Color(0xFFFFFFFF);
  static const Color offWhite = Color(0xFFF8FAFC);
  static const Color slate50 = Color(0xFFF1F5F9);
  static const Color slate100 = Color(0xFFE2E8F0);
  static const Color slate200 = Color(0xFFCBD5E1);
  static const Color slate300 = Color(0xFF94A3B8);
  static const Color slate400 = Color(0xFF64748B);
  static const Color slate500 = Color(0xFF475569);
  static const Color slate600 = Color(0xFF334155);
  static const Color slate700 = Color(0xFF1E293B);
  static const Color slate800 = Color(0xFF0F172A);
  static const Color slate900 = Color(0xFF020617);

  // Semantic
  static const Color success = emerald500;
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = blue500;

  // Amber (used by the subscription-required screen)
  static const Color amber500 = Color(0xFFF59E0B);
  static const Color amber600 = Color(0xFFD97706);

  // Glass tokens
  static const Color glassSurface = Color(0xCCFFFFFF);
  static const Color glassSurfaceMuted = Color(0x99FFFFFF);
  static const Color glassBorder = Color(0x33FFFFFF);
  static const Color shadowSoft = Color(0x141F2937);

  // Gradients
  static const Gradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [emerald500, blue500],
  );

  static const Gradient brandGradientSoft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [emerald50, blue50],
  );

  static const Gradient brandGradientBold = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [emerald600, blue600],
  );

  static const Gradient auroraGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF10B981),
      Color(0xFF34D399),
      Color(0xFF60A5FA),
      Color(0xFF2563EB),
    ],
    stops: [0.0, 0.4, 0.75, 1.0],
  );
}
