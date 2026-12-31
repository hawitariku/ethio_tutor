import 'package:flutter/material.dart';

/// Ethiopian-inspired color palette
class AppColors {
  // Ethiopian flag colors
  static const Color ethiopianGreen = Color(0xFF009639);
  static const Color ethiopianYellow = Color(0xFFFCDC04);
  static const Color ethiopianRed = Color(0xFFDA031E);

  // Primary colors - Changed to blue for better appeal
  static const Color primary = Color(0xFF1976D2); // Material Blue
  static const Color primaryLight = Color(0xFF42A5F5);
  static const Color primaryDark = Color(0xFF0D47A1);
  static const Color secondary = ethiopianYellow;

  // Accent colors
  static const Color accent = Color(0xFFFFD700); // Gold for achievements
  static const Color accentLight = Color(0xFFFFE555);

  // Semantic colors.
  //
  // `success` and `warning` are retuned (A2/UX-4) so the token clears WCAG AA as
  // body text in *both* directions: a white label on the solid token and the token
  // itself as a dark label on [chipSurfaceLight]. Contrast vs white:
  //   success #2E7D32 → 5.1:1, warning #B45309 → 5.0:1, error #DA031E → 5.2:1.
  // The previous `success` (#4CAF50, 2.8:1) and `warning` (#FCDC04, 1.1:1) failed.
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFB45309);
  static const Color error = ethiopianRed;
  static const Color info = Color(0xFF2196F3);

  /// Light chip surface paired with a semantic foreground so status chips keep
  /// their hue while staying legible in light *and* dark themes (A2).
  static const Color chipSurfaceLight = Color(0xFFFAFAFA);

  // Background gradients
  static const List<Color> backgroundGradientLight = [
    Color(0xFFFAFAFA),
    Color(0xFFF5F5F5),
  ];

  static const List<Color> backgroundGradientDark = [
    Color(0xFF1A1A1A),
    Color(0xFF2D2D2D),
  ];

  // Card colors
  static const Color cardLight = Colors.white;
  static const Color cardDark = Color(0xFF2C2C2C);

  // Text colors
  static const Color textPrimary = Color(0xFF212121);
  static const Color textSecondary = Color(0xFF757575);
  static const Color textLight = Colors.white;

  // Progress colors (gradient)
  static const List<Color> progressGradient = [
    ethiopianGreen,
    Color(0xFF00C14C),
    ethiopianYellow,
  ];

  // Achievement badge colors
  static const Color achievementGold = Color(0xFFFFD700);
  static const Color achievementSilver = Color(0xFFC0C0C0);
  static const Color achievementBronze = Color(0xFFCD7F32);
  static const Color achievementLocked = Color(0xFF9E9E9E);
}
