import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Typography tokens pairing Plus Jakarta Sans, Instrument Sans, and Red Hat Mono.
abstract final class HomeBaseTypography {
  static TextStyle displayLg({Color? color}) => GoogleFonts.plusJakartaSans(
    fontSize: 44,
    fontWeight: FontWeight.w700,
    height: 48 / 44,
    letterSpacing: -0.5,
    color: color,
  );

  static TextStyle displayLgMobile({Color? color}) => GoogleFonts.plusJakartaSans(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    height: 36 / 32,
    letterSpacing: -0.25,
    color: color,
  );

  static TextStyle headlineLg({Color? color}) => GoogleFonts.plusJakartaSans(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 34 / 28,
    letterSpacing: -0.25,
    color: color,
  );

  static TextStyle headlineMd({Color? color}) => GoogleFonts.plusJakartaSans(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 28 / 22,
    letterSpacing: -0.15,
    color: color,
  );

  static TextStyle titleLg({Color? color}) => GoogleFonts.plusJakartaSans(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 24 / 18,
    letterSpacing: 0,
    color: color,
  );

  static TextStyle titleMd({Color? color}) => GoogleFonts.plusJakartaSans(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 22 / 16,
    letterSpacing: 0,
    color: color,
  );

  static TextStyle bodyLg({Color? color}) => GoogleFonts.instrumentSans(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 24 / 16,
    letterSpacing: 0,
    color: color,
  );

  static TextStyle bodyMd({Color? color}) => GoogleFonts.instrumentSans(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 20 / 14,
    letterSpacing: 0,
    color: color,
  );

  static TextStyle labelLg({Color? color}) => GoogleFonts.instrumentSans(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 20 / 14,
    letterSpacing: 0.1,
    color: color,
  );

  static TextStyle labelMd({Color? color}) => GoogleFonts.instrumentSans(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 16 / 12,
    letterSpacing: 0.2,
    color: color,
  );

  static TextStyle labelSm({Color? color}) => GoogleFonts.instrumentSans(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 14 / 12,
    letterSpacing: 0.2,
    color: color,
  );

  static TextStyle monoLg({Color? color}) => GoogleFonts.redHatMono(
    fontSize: 32,
    fontWeight: FontWeight.w600,
    height: 36 / 32,
    letterSpacing: -0.5,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle monoMd({Color? color}) => GoogleFonts.redHatMono(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 26 / 20,
    letterSpacing: -0.25,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle monoSm({Color? color}) => GoogleFonts.redHatMono(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 18 / 13,
    letterSpacing: 0,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}
