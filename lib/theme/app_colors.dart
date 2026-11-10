import 'package:flutter/material.dart';

class AppColors {
  // Light Text
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);
  static const Color lightTextTertiary = Color(0xFF64748B);

  // Dark Text
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFFCBD5E1);
  static const Color darkTextTertiary = Color(0xFF94A3B8);

  // Accents
  static const Color lightAccent = Color(0xFF2563EB);
  static const Color darkAccent = Color(0xFF5B9DFF);

  // Accent Gradient
  static const Color gradientStart = Color(0xFF38BDF8);
  static const Color gradientEnd = Color(0xFF6366F1);
  static const LinearGradient accentGradient = LinearGradient(
    colors: [gradientStart, gradientEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Status Colors (Light / Dark)
  static const Color lightSuccess = Color(0xFF16A34A);
  static const Color darkSuccess = Color(0xFF4ADE80);

  static const Color lightWarning = Color(0xFFD97706);
  static const Color darkWarning = Color(0xFFFBBF24);

  static const Color lightDanger = Color(0xFFDC2626);
  static const Color darkDanger = Color(0xFFF87171);

  // Background Light Base & Blobs
  static const Color lightBgBase = Color(0xFFEAF4FF);
  static const Color lightBlob1 = Color(0xFF7CC8FF);
  static const Color lightBlob2 = Color(0xFFB9A6FF);
  static const Color lightBlob3 = Color(0xFFFFC2E2);

  // Background Dark Base & Blobs
  static const Color darkBgBase = Color(0xFF0B1020);
  static const Color darkBlob1 = Color(0x731E6BFF); // 45%
  static const Color darkBlob2 = Color(0x667A3CFF); // 40%
  static const Color darkBlob3 = Color(0x4D00B8D9); // 30%
}

