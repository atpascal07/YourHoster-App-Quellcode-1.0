import 'package:flutter/material.dart';

/// Gemeinsame Marken-Farbtokens beider Designsysteme
/// (aus dem bestehenden Dark-Theme der Alt-App abgeleitet).
abstract final class BrandColors {
  /// Hintergrund `#05080f`
  static const Color background = Color(0xFF05080F);

  /// Karten `#111827`
  static const Color card = Color(0xFF111827);

  /// Karten (hover/aktiv) `#182236`
  static const Color cardAlt = Color(0xFF182236);

  /// Akzent `#3d6bff`
  static const Color accent = Color(0xFF3D6BFF);

  /// Akzent-Text `#7c9bff`
  static const Color accentText = Color(0xFF7C9BFF);

  /// Text `#f3f5fa`
  static const Color text = Color(0xFFF3F5FA);

  /// Gedämpfter Text `#8d97ad`
  static const Color muted = Color(0xFF8D97AD);

  /// Erfolg `#2fd98e`
  static const Color success = Color(0xFF2FD98E);

  /// Warnung `#f5b83d`
  static const Color warning = Color(0xFFF5B83D);

  /// Fehler `#ff6b6b`
  static const Color error = Color(0xFFFF6B6B);

  /// Info `#5aa8ff`
  static const Color info = Color(0xFF5AA8FF);
}

/// Gemeinsame Abstände/Radius.
abstract final class AppMetrics {
  static const double radiusCard = 22;
  static const double radiusField = 14;
  static const double gap = 14;
}
