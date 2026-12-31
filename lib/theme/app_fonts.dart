import 'package:flutter/material.dart';

/// The fonts bundled with the app — see the `fonts:` section of `pubspec.yaml`.
///
/// Bundling replaces `google_fonts`' runtime network fetch, so Ethiopic glyphs
/// render correctly offline (including the very first launch). Both families
/// ship under the SIL Open Font License; see `assets/fonts/OFL-*.txt`.
class AppFonts {
  const AppFonts._();

  /// Ethiopic-capable UI font, used for all app text.
  static const String ethiopic = 'NotoSansEthiopic';

  /// Display font used for branding (splash screen, challenge banner).
  static const String poppins = 'Poppins';

  /// [base] re-typeset with the bundled Ethiopic font.
  static TextStyle ethiopicStyle([TextStyle? base]) =>
      (base ?? const TextStyle()).copyWith(fontFamily: ethiopic);

  /// [base] re-typeset with the bundled Poppins font.
  static TextStyle poppinsStyle([TextStyle? base]) =>
      (base ?? const TextStyle()).copyWith(fontFamily: poppins);

  /// [base] with every style re-typeset using the bundled Ethiopic font.
  static TextTheme ethiopicTextTheme(TextTheme base) =>
      base.apply(fontFamily: ethiopic);
}
