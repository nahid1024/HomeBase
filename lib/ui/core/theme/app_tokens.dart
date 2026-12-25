import 'package:flutter/widgets.dart';

/// Spacing, radius, and motion tokens matching HomeBase DESIGN.md and tailwind.config.js.
abstract final class AppTokens {
  static const double gutterXs = 4;
  static const double gutterSm = 8;
  static const double gutterMd = 16;
  static const double gutterLg = 24;
  static const double gutterXl = 32;
  static const double pageMargin = 16;
  static const double sectionGap = 24;
  static const double cardGap = 12;

  static const EdgeInsets dialogInsetPaddingCompact = EdgeInsets.symmetric(
    horizontal: 32,
    vertical: 24,
  );
  static const double dialogMaxWidthCompact = 340;

  static const EdgeInsets dialogInsetPaddingMedium = EdgeInsets.symmetric(
    horizontal: 24,
    vertical: 24,
  );
  static const double dialogMaxWidthMedium = 380;

  static const EdgeInsets dialogInsetPaddingWide = EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 24,
  );
  static const double dialogMaxWidthWide = 440;

  static const double radiusSm = 4;
  static const double radiusDefault = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 24;
  static const double radiusFull = 9999;

  static const Duration stateChange = Duration(milliseconds: 100);
  static const Duration surfaceEnter = Duration(milliseconds: 240);
  static const Duration surfaceExit = Duration(milliseconds: 160);

  static const Curve stateCurve = Curves.easeOut;
}
