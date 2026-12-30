import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'app_typography.dart';

enum HomeBaseThemeId {
  forestSage,
  terracotta,
  crispCobalt,
  ochreInk,
  blushRose,
  sunlitLemon,
}

@immutable
class HomeBaseColors extends ThemeExtension<HomeBaseColors> {
  const HomeBaseColors({
    required this.surfaceVariantTint,
    required this.success,
    required this.onSuccess,
    required this.warning,
    required this.onWarning,
  });

  final Color surfaceVariantTint;
  final Color success;
  final Color onSuccess;
  final Color warning;
  final Color onWarning;

  @override
  HomeBaseColors copyWith({
    Color? surfaceVariantTint,
    Color? success,
    Color? onSuccess,
    Color? warning,
    Color? onWarning,
  }) {
    return HomeBaseColors(
      surfaceVariantTint: surfaceVariantTint ?? this.surfaceVariantTint,
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
    );
  }

  @override
  HomeBaseColors lerp(ThemeExtension<HomeBaseColors>? other, double t) {
    if (other is! HomeBaseColors) return this;
    return HomeBaseColors(
      surfaceVariantTint:
          Color.lerp(surfaceVariantTint, other.surfaceVariantTint, t) ??
          surfaceVariantTint,
      success: Color.lerp(success, other.success, t) ?? success,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t) ?? onSuccess,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      onWarning: Color.lerp(onWarning, other.onWarning, t) ?? onWarning,
    );
  }
}

@immutable
class HomeBaseThemePreset {
  const HomeBaseThemePreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.swatchPrimary,
    required this.swatchAccent,
    required this.colorScheme,
    required this.hbColors,
    required this.darkColorScheme,
    required this.darkHbColors,
  });

  final HomeBaseThemeId id;
  final String name;
  final String subtitle;
  final Color swatchPrimary;
  final Color swatchAccent;
  final ColorScheme colorScheme;
  final HomeBaseColors hbColors;
  final ColorScheme darkColorScheme;
  final HomeBaseColors darkHbColors;

  ThemeData buildTheme({Brightness brightness = Brightness.light}) {
    final isDark = brightness == Brightness.dark;
    final isMacOs = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    final scheme = isDark ? darkColorScheme : colorScheme;
    final ext = isDark ? darkHbColors : hbColors;
    final baseText = GoogleFonts.instrumentSansTextTheme(
      isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
    );
    const clickableCursor = WidgetStateMouseCursor.clickable;
    final clickableButtonStyle = isMacOs
        ? const ButtonStyle(mouseCursor: clickableCursor)
        : null;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: baseText.copyWith(
        displayLarge: HomeBaseTypography.displayLg(color: scheme.onSurface),
        headlineLarge: HomeBaseTypography.headlineLg(color: scheme.onSurface),
        headlineMedium: HomeBaseTypography.headlineMd(color: scheme.onSurface),
        titleLarge: HomeBaseTypography.titleLg(color: scheme.onSurface),
        titleMedium: HomeBaseTypography.titleMd(color: scheme.onSurface),
        bodyLarge: HomeBaseTypography.bodyLg(color: scheme.onSurface),
        bodyMedium: HomeBaseTypography.bodyMd(color: scheme.onSurfaceVariant),
        labelLarge: HomeBaseTypography.labelLg(color: scheme.onSurface),
        labelMedium: HomeBaseTypography.labelMd(color: scheme.onSurfaceVariant),
        labelSmall: HomeBaseTypography.labelSm(color: scheme.onSurfaceVariant),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: HomeBaseTypography.bodyMd(color: scheme.onSurfaceVariant),
        labelStyle: HomeBaseTypography.bodyMd(color: scheme.onSurfaceVariant),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerLowest,
        textStyle: HomeBaseTypography.bodyMd(color: scheme.onSurface),
        mouseCursor: isMacOs ? clickableCursor : null,
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: HomeBaseTypography.bodyMd(color: scheme.onSurface),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerLowest),
        ),
      ),
      textButtonTheme: isMacOs
          ? TextButtonThemeData(style: clickableButtonStyle)
          : null,
      filledButtonTheme: isMacOs
          ? FilledButtonThemeData(style: clickableButtonStyle)
          : null,
      outlinedButtonTheme: isMacOs
          ? OutlinedButtonThemeData(style: clickableButtonStyle)
          : null,
      elevatedButtonTheme: isMacOs
          ? ElevatedButtonThemeData(style: clickableButtonStyle)
          : null,
      iconButtonTheme: isMacOs
          ? IconButtonThemeData(style: clickableButtonStyle)
          : null,
      menuButtonTheme: isMacOs
          ? MenuButtonThemeData(style: clickableButtonStyle)
          : null,
      segmentedButtonTheme: isMacOs
          ? SegmentedButtonThemeData(style: clickableButtonStyle)
          : null,
      listTileTheme: isMacOs
          ? const ListTileThemeData(mouseCursor: clickableCursor)
          : null,
      checkboxTheme: isMacOs
          ? const CheckboxThemeData(mouseCursor: clickableCursor)
          : null,
      radioTheme: isMacOs
          ? const RadioThemeData(mouseCursor: clickableCursor)
          : null,
      switchTheme: isMacOs
          ? const SwitchThemeData(mouseCursor: clickableCursor)
          : null,
      extensions: [ext],
    );
  }
}

abstract final class HomeBaseThemes {
  static const List<HomeBaseThemePreset> presets = [
    HomeBaseThemePreset(
      id: HomeBaseThemeId.forestSage,
      name: 'Forest Sage',
      subtitle: 'Crisp sage & amber',
      swatchPrimary: Color(0xFF0F5238),
      swatchAccent: Color(0xFFD97707),
      colorScheme: ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFF0F5238),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFF2D6A4F),
        onPrimaryContainer: Color(0xFFA8E7C5),
        secondary: Color(0xFF904D00),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFFE932C),
        onSecondaryContainer: Color(0xFF663500),
        tertiary: Color(0xFF713638),
        onTertiary: Color(0xFFFFFFFF),
        tertiaryContainer: Color(0xFF8D4D4E),
        onTertiaryContainer: Color(0xFFFFCFCE),
        error: Color(0xFFBA1A1A),
        onError: Color(0xFFFFFFFF),
        errorContainer: Color(0xFFFFDAD6),
        onErrorContainer: Color(0xFF93000A),
        surface: Color(0xFFF8FAF7),
        onSurface: Color(0xFF191C1B),
        surfaceDim: Color(0xFFD8DBD8),
        surfaceBright: Color(0xFFF8FAF7),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF2F4F1),
        surfaceContainer: Color(0xFFECEEEB),
        surfaceContainerHigh: Color(0xFFE7E9E6),
        surfaceContainerHighest: Color(0xFFE1E3E0),
        onSurfaceVariant: Color(0xFF404943),
        outline: Color(0xFF707973),
        outlineVariant: Color(0xFFBFC9C1),
        inverseSurface: Color(0xFF2E312F),
        onInverseSurface: Color(0xFFEFF1EE),
        inversePrimary: Color(0xFF95D4B3),
      ),
      hbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFFDBE5DD),
        success: Color(0xFF15803D),
        onSuccess: Color(0xFFFFFFFF),
        warning: Color(0xFFB45309),
        onWarning: Color(0xFFFFFFFF),
      ),
      darkColorScheme: ColorScheme(
        brightness: Brightness.dark,
        primary: Color(0xFF95D4B3),
        onPrimary: Color(0xFF003824),
        primaryContainer: Color(0xFF2D6A4F),
        onPrimaryContainer: Color(0xFFA8E7C5),
        secondary: Color(0xFFFFB77D),
        onSecondary: Color(0xFF4D2600),
        secondaryContainer: Color(0xFFD97707),
        onSecondaryContainer: Color(0xFF3C1C00),
        tertiary: Color(0xFFFFB3B3),
        onTertiary: Color(0xFF541F22),
        tertiaryContainer: Color(0xFF8D4D4E),
        onTertiaryContainer: Color(0xFFFFCFCE),
        error: Color(0xFFFFB4AB),
        onError: Color(0xFF690005),
        errorContainer: Color(0xFF93000A),
        onErrorContainer: Color(0xFFFFDAD6),
        surface: Color(0xFF111413),
        onSurface: Color(0xFFE1E3E0),
        surfaceDim: Color(0xFF111413),
        surfaceBright: Color(0xFF373A38),
        surfaceContainerLowest: Color(0xFF181C1A),
        surfaceContainerLow: Color(0xFF212624),
        surfaceContainer: Color(0xFF2A302D),
        surfaceContainerHigh: Color(0xFF333A36),
        surfaceContainerHighest: Color(0xFF3C443F),
        onSurfaceVariant: Color(0xFFBFC9C1),
        outline: Color(0xFF8A938C),
        outlineVariant: Color(0xFF3D4640),
        inverseSurface: Color(0xFFE1E3E0),
        onInverseSurface: Color(0xFF2E312F),
        inversePrimary: Color(0xFF2C694E),
      ),
      darkHbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFF1E352B),
        success: Color(0xFF4ADE80),
        onSuccess: Color(0xFF052E16),
        warning: Color(0xFFFBBF24),
        onWarning: Color(0xFF451A03),
      ),
    ),
    HomeBaseThemePreset(
      id: HomeBaseThemeId.terracotta,
      name: 'Terracotta',
      subtitle: 'Warm clay & slate',
      swatchPrimary: Color(0xFFB84A39),
      swatchAccent: Color(0xFF2A6F97),
      colorScheme: ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFFB84A39),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFF9E3A2B),
        onPrimaryContainer: Color(0xFFFFDAD4),
        secondary: Color(0xFF2A6F97),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFD2E8F5),
        onSecondaryContainer: Color(0xFF0E3E59),
        error: Color(0xFFBA1A1A),
        onError: Color(0xFFFFFFFF),
        errorContainer: Color(0xFFFFDAD6),
        onErrorContainer: Color(0xFF93000A),
        surface: Color(0xFFFAF8F5),
        onSurface: Color(0xFF1E1A18),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF4F0EB),
        surfaceContainer: Color(0xFFEEE9E3),
        surfaceContainerHigh: Color(0xFFE8E2DB),
        surfaceContainerHighest: Color(0xFFE2DCD4),
        onSurfaceVariant: Color(0xFF514641),
        outline: Color(0xFF81746E),
        outlineVariant: Color(0xFFD3C7C1),
      ),
      hbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFFF8E2DD),
        success: Color(0xFF15803D),
        onSuccess: Color(0xFFFFFFFF),
        warning: Color(0xFFB45309),
        onWarning: Color(0xFFFFFFFF),
      ),
      darkColorScheme: ColorScheme(
        brightness: Brightness.dark,
        primary: Color(0xFFFFB4A8),
        onPrimary: Color(0xFF5B140C),
        primaryContainer: Color(0xFF8F3022),
        onPrimaryContainer: Color(0xFFFFDAD4),
        secondary: Color(0xFF8ECAE6),
        onSecondary: Color(0xFF0A334A),
        secondaryContainer: Color(0xFF1D4E6B),
        onSecondaryContainer: Color(0xFFD2E8F5),
        error: Color(0xFFFFB4AB),
        onError: Color(0xFF690005),
        errorContainer: Color(0xFF93000A),
        onErrorContainer: Color(0xFFFFDAD6),
        surface: Color(0xFF151211),
        onSurface: Color(0xFFEAE1DD),
        surfaceContainerLowest: Color(0xFF1E1A18),
        surfaceContainerLow: Color(0xFF272220),
        surfaceContainer: Color(0xFF312B28),
        surfaceContainerHigh: Color(0xFF3B3431),
        surfaceContainerHighest: Color(0xFF453D39),
        onSurfaceVariant: Color(0xFFCBBFB9),
        outline: Color(0xFF968983),
        outlineVariant: Color(0xFF4A3F3A),
      ),
      darkHbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFF3C211D),
        success: Color(0xFF4ADE80),
        onSuccess: Color(0xFF052E16),
        warning: Color(0xFFFBBF24),
        onWarning: Color(0xFF451A03),
      ),
    ),
    HomeBaseThemePreset(
      id: HomeBaseThemeId.crispCobalt,
      name: 'Crisp Cobalt',
      subtitle: 'Cool blue & teal',
      swatchPrimary: Color(0xFF1D4ED8),
      swatchAccent: Color(0xFF0D9488),
      colorScheme: ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFF1D4ED8),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFF1E40AF),
        onPrimaryContainer: Color(0xFFDBEAFE),
        secondary: Color(0xFF0D9488),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFCCFBF1),
        onSecondaryContainer: Color(0xFF115E59),
        error: Color(0xFFBA1A1A),
        onError: Color(0xFFFFFFFF),
        errorContainer: Color(0xFFFFDAD6),
        onErrorContainer: Color(0xFF93000A),
        surface: Color(0xFFF8FAFC),
        onSurface: Color(0xFF0F172A),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF1F5F9),
        surfaceContainer: Color(0xFFE2E8F0),
        surfaceContainerHigh: Color(0xFFDCE3EC),
        surfaceContainerHighest: Color(0xFFD1DAE6),
        onSurfaceVariant: Color(0xFF475569),
        outline: Color(0xFF64748B),
        outlineVariant: Color(0xFFCBD5E1),
      ),
      hbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFFE0EAFF),
        success: Color(0xFF15803D),
        onSuccess: Color(0xFFFFFFFF),
        warning: Color(0xFFB45309),
        onWarning: Color(0xFFFFFFFF),
      ),
      darkColorScheme: ColorScheme(
        brightness: Brightness.dark,
        primary: Color(0xFF93C5FD),
        onPrimary: Color(0xFF0B2A6F),
        primaryContainer: Color(0xFF1E40AF),
        onPrimaryContainer: Color(0xFFDBEAFE),
        secondary: Color(0xFF5EEAD4),
        onSecondary: Color(0xFF043832),
        secondaryContainer: Color(0xFF115E59),
        onSecondaryContainer: Color(0xFFCCFBF1),
        error: Color(0xFFFFB4AB),
        onError: Color(0xFF690005),
        errorContainer: Color(0xFF93000A),
        onErrorContainer: Color(0xFFFFDAD6),
        surface: Color(0xFF0E131A),
        onSurface: Color(0xFFE2E8F0),
        surfaceContainerLowest: Color(0xFF151C26),
        surfaceContainerLow: Color(0xFF1D2633),
        surfaceContainer: Color(0xFF263140),
        surfaceContainerHigh: Color(0xFF303D4F),
        surfaceContainerHighest: Color(0xFF3A495E),
        onSurfaceVariant: Color(0xFF94A3B8),
        outline: Color(0xFF64748B),
        outlineVariant: Color(0xFF364457),
      ),
      darkHbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFF1A2D4D),
        success: Color(0xFF4ADE80),
        onSuccess: Color(0xFF052E16),
        warning: Color(0xFFFBBF24),
        onWarning: Color(0xFF451A03),
      ),
    ),
    HomeBaseThemePreset(
      id: HomeBaseThemeId.ochreInk,
      name: 'Ochre & Ink',
      subtitle: 'Paper cream & gold',
      swatchPrimary: Color(0xFFB45309),
      swatchAccent: Color(0xFF1E293B),
      colorScheme: ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFFB45309),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFF92400E),
        onPrimaryContainer: Color(0xFFFEF3C7),
        secondary: Color(0xFF1E293B),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFE2E8F0),
        onSecondaryContainer: Color(0xFF0F172A),
        error: Color(0xFFBA1A1A),
        onError: Color(0xFFFFFFFF),
        errorContainer: Color(0xFFFFDAD6),
        onErrorContainer: Color(0xFF93000A),
        surface: Color(0xFFFBF9F4),
        onSurface: Color(0xFF1C1917),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF5F1E8),
        surfaceContainer: Color(0xFFEDE8DC),
        surfaceContainerHigh: Color(0xFFE7E1D4),
        surfaceContainerHighest: Color(0xFFDFD8CA),
        onSurfaceVariant: Color(0xFF57534E),
        outline: Color(0xFF78716C),
        outlineVariant: Color(0xFFD6CFC2),
      ),
      hbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFFF7E7CE),
        success: Color(0xFF15803D),
        onSuccess: Color(0xFFFFFFFF),
        warning: Color(0xFFB45309),
        onWarning: Color(0xFFFFFFFF),
      ),
      darkColorScheme: ColorScheme(
        brightness: Brightness.dark,
        primary: Color(0xFFFBBF24),
        onPrimary: Color(0xFF451A03),
        primaryContainer: Color(0xFF92400E),
        onPrimaryContainer: Color(0xFFFEF3C7),
        secondary: Color(0xFFCBD5E1),
        onSecondary: Color(0xFF0F172A),
        secondaryContainer: Color(0xFF334155),
        onSecondaryContainer: Color(0xFFE2E8F0),
        error: Color(0xFFFFB4AB),
        onError: Color(0xFF690005),
        errorContainer: Color(0xFF93000A),
        onErrorContainer: Color(0xFFFFDAD6),
        surface: Color(0xFF141210),
        onSurface: Color(0xFFE7E5E4),
        surfaceContainerLowest: Color(0xFF1D1A17),
        surfaceContainerLow: Color(0xFF26221E),
        surfaceContainer: Color(0xFF302B26),
        surfaceContainerHigh: Color(0xFF3A342E),
        surfaceContainerHighest: Color(0xFF453E37),
        onSurfaceVariant: Color(0xFFA8A29E),
        outline: Color(0xFF78716C),
        outlineVariant: Color(0xFF484138),
      ),
      darkHbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFF3B2B14),
        success: Color(0xFF4ADE80),
        onSuccess: Color(0xFF052E16),
        warning: Color(0xFFFBBF24),
        onWarning: Color(0xFF451A03),
      ),
    ),
    HomeBaseThemePreset(
      id: HomeBaseThemeId.blushRose,
      name: 'Blush Rose',
      subtitle: 'Soft petal & berry',
      swatchPrimary: Color(0xFFBE185D),
      swatchAccent: Color(0xFFF472B6),
      colorScheme: ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFFBE185D),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFF9D174D),
        onPrimaryContainer: Color(0xFFFCE7F3),
        secondary: Color(0xFF9D174D),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFFBCFE8),
        onSecondaryContainer: Color(0xFF500724),
        error: Color(0xFFBA1A1A),
        onError: Color(0xFFFFFFFF),
        errorContainer: Color(0xFFFFDAD6),
        onErrorContainer: Color(0xFF93000A),
        surface: Color(0xFFFDF8FA),
        onSurface: Color(0xFF1F161A),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF7EFF3),
        surfaceContainer: Color(0xFFF0E5EB),
        surfaceContainerHigh: Color(0xFFEADCE3),
        surfaceContainerHighest: Color(0xFFE2D2DA),
        onSurfaceVariant: Color(0xFF55424B),
        outline: Color(0xFF836F79),
        outlineVariant: Color(0xFFDEC8D2),
      ),
      hbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFFFCE4EE),
        success: Color(0xFF15803D),
        onSuccess: Color(0xFFFFFFFF),
        warning: Color(0xFFB45309),
        onWarning: Color(0xFFFFFFFF),
      ),
      darkColorScheme: ColorScheme(
        brightness: Brightness.dark,
        primary: Color(0xFFF9A8D4),
        onPrimary: Color(0xFF5A0A2E),
        primaryContainer: Color(0xFF9D174D),
        onPrimaryContainer: Color(0xFFFCE7F3),
        secondary: Color(0xFFF472B6),
        onSecondary: Color(0xFF500724),
        secondaryContainer: Color(0xFF831843),
        onSecondaryContainer: Color(0xFFFBCFE8),
        error: Color(0xFFFFB4AB),
        onError: Color(0xFF690005),
        errorContainer: Color(0xFF93000A),
        onErrorContainer: Color(0xFFFFDAD6),
        surface: Color(0xFF161114),
        onSurface: Color(0xFFF3E7ED),
        surfaceContainerLowest: Color(0xFF20181C),
        surfaceContainerLow: Color(0xFF2A2025),
        surfaceContainer: Color(0xFF34282E),
        surfaceContainerHigh: Color(0xFF3E3037),
        surfaceContainerHighest: Color(0xFF493941),
        onSurfaceVariant: Color(0xFFD1BFC8),
        outline: Color(0xFF99848F),
        outlineVariant: Color(0xFF4E3D46),
      ),
      darkHbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFF401B2E),
        success: Color(0xFF4ADE80),
        onSuccess: Color(0xFF052E16),
        warning: Color(0xFFFBBF24),
        onWarning: Color(0xFF451A03),
      ),
    ),
    HomeBaseThemePreset(
      id: HomeBaseThemeId.sunlitLemon,
      name: 'Sunlit Lemon',
      subtitle: 'Bright citrus & honey',
      swatchPrimary: Color(0xFFEAB308),
      swatchAccent: Color(0xFFFDE047),
      colorScheme: ColorScheme(
        brightness: Brightness.light,
        primary: Color(0xFFA16207),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFF854D0E),
        onPrimaryContainer: Color(0xFFFEF08A),
        secondary: Color(0xFFCA8A04),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFFEF08A),
        onSecondaryContainer: Color(0xFF713F12),
        error: Color(0xFFBA1A1A),
        onError: Color(0xFFFFFFFF),
        errorContainer: Color(0xFFFFDAD6),
        onErrorContainer: Color(0xFF93000A),
        surface: Color(0xFFFEFDF6),
        onSurface: Color(0xFF1D1B12),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF8F6EA),
        surfaceContainer: Color(0xFFF2EEDF),
        surfaceContainerHigh: Color(0xFFECE8D6),
        surfaceContainerHighest: Color(0xFFE5E0CC),
        onSurfaceVariant: Color(0xFF524E3B),
        outline: Color(0xFF7E7862),
        outlineVariant: Color(0xFFDAD4B8),
      ),
      hbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFFFEF3C7),
        success: Color(0xFF15803D),
        onSuccess: Color(0xFFFFFFFF),
        warning: Color(0xFFB45309),
        onWarning: Color(0xFFFFFFFF),
      ),
      darkColorScheme: ColorScheme(
        brightness: Brightness.dark,
        primary: Color(0xFFFDE047),
        onPrimary: Color(0xFF3F2E00),
        primaryContainer: Color(0xFF854D0E),
        onPrimaryContainer: Color(0xFFFEF08A),
        secondary: Color(0xFFFACC15),
        onSecondary: Color(0xFF3B2D00),
        secondaryContainer: Color(0xFF713F12),
        onSecondaryContainer: Color(0xFFFEF08A),
        error: Color(0xFFFFB4AB),
        onError: Color(0xFF690005),
        errorContainer: Color(0xFF93000A),
        onErrorContainer: Color(0xFFFFDAD6),
        surface: Color(0xFF14130E),
        onSurface: Color(0xFFEBE7D8),
        surfaceContainerLowest: Color(0xFF1D1B14),
        surfaceContainerLow: Color(0xFF26241B),
        surfaceContainer: Color(0xFF302D22),
        surfaceContainerHigh: Color(0xFF3A3629),
        surfaceContainerHighest: Color(0xFF454031),
        onSurfaceVariant: Color(0xFFC9C3AE),
        outline: Color(0xFF928C77),
        outlineVariant: Color(0xFF494534),
      ),
      darkHbColors: HomeBaseColors(
        surfaceVariantTint: Color(0xFF3A3214),
        success: Color(0xFF4ADE80),
        onSuccess: Color(0xFF052E16),
        warning: Color(0xFFFBBF24),
        onWarning: Color(0xFF451A03),
      ),
    ),
  ];

  static HomeBaseThemePreset byId(HomeBaseThemeId id) {
    return presets.firstWhere((preset) => preset.id == id);
  }
}

extension HomeBaseThemeContext on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  HomeBaseColors get hbColors =>
      Theme.of(this).extension<HomeBaseColors>() ??
      HomeBaseThemes.presets.first.hbColors;
}
