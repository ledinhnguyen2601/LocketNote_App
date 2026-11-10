import 'dart:ui';
import 'package:flutter/material.dart';

class GlassTheme extends ThemeExtension<GlassTheme> {
  final Color fillColor;
  final Color borderColorStart;
  final Color borderColorEnd;
  final double blurSigma;
  final List<BoxShadow> shadows;
  final Color listRowFillColor;

  const GlassTheme({
    required this.fillColor,
    required this.borderColorStart,
    required this.borderColorEnd,
    required this.blurSigma,
    required this.shadows,
    required this.listRowFillColor,
  });

  static const GlassTheme light = GlassTheme(
    fillColor: Color(0x24FFFFFF), // White 14%
    borderColorStart: Color(0xB3FFFFFF), // White 70%
    borderColorEnd: Color(0x1AFFFFFF), // White 10%
    blurSigma: 20.0,
    listRowFillColor: Color(0x1FEEF4FC), // Plain semi-transparent fill for list rows
    shadows: [
      BoxShadow(
        color: Color(0x140F172A),
        offset: Offset(0, 8),
        blurRadius: 32,
      ),
    ],
  );

  static const GlassTheme dark = GlassTheme(
    fillColor: Color(0x14FFFFFF), // White 8%
    borderColorStart: Color(0x4DFFFFFF), // White 30%
    borderColorEnd: Color(0x0DFFFFFF), // White 5%
    blurSigma: 20.0,
    listRowFillColor: Color(0x1A1E293B), // Plain semi-transparent fill for list rows
    shadows: [
      BoxShadow(
        color: Color(0x4D000000),
        offset: Offset(0, 8),
        blurRadius: 32,
      ),
    ],
  );

  @override
  GlassTheme copyWith({
    Color? fillColor,
    Color? borderColorStart,
    Color? borderColorEnd,
    double? blurSigma,
    List<BoxShadow>? shadows,
    Color? listRowFillColor,
  }) {
    return GlassTheme(
      fillColor: fillColor ?? this.fillColor,
      borderColorStart: borderColorStart ?? this.borderColorStart,
      borderColorEnd: borderColorEnd ?? this.borderColorEnd,
      blurSigma: blurSigma ?? this.blurSigma,
      shadows: shadows ?? this.shadows,
      listRowFillColor: listRowFillColor ?? this.listRowFillColor,
    );
  }

  @override
  GlassTheme lerp(ThemeExtension<GlassTheme>? other, double t) {
    if (other is! GlassTheme) return this;
    return GlassTheme(
      fillColor: Color.lerp(fillColor, other.fillColor, t)!,
      borderColorStart: Color.lerp(borderColorStart, other.borderColorStart, t)!,
      borderColorEnd: Color.lerp(borderColorEnd, other.borderColorEnd, t)!,
      blurSigma: lerpDouble(blurSigma, other.blurSigma, t)!,
      shadows: BoxShadow.lerpList(shadows, other.shadows, t) ?? shadows,
      listRowFillColor: Color.lerp(listRowFillColor, other.listRowFillColor, t)!,
    );
  }
}

