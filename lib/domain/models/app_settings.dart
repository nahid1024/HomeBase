import 'package:material_ui/material_ui.dart';

import '../../ui/core/theme/app_themes.dart';

@immutable
class AppSettings {
  const AppSettings({
    this.themeId = HomeBaseThemeId.forestSage,
    this.themeMode = ThemeMode.system,
    this.defaultRoutineProfile = 'Weekday Focus',
    this.use24HourClock = false,
    this.calendarSyncConnected = true,
    this.autoDnd = true,
    this.currencyCode = 'USD',
    this.currencySymbol = r'$',
  });

  final HomeBaseThemeId themeId;
  final ThemeMode themeMode;
  final String defaultRoutineProfile;
  final bool use24HourClock;
  final bool calendarSyncConnected;
  final bool autoDnd;
  final String currencyCode;
  final String currencySymbol;

  AppSettings copyWith({
    HomeBaseThemeId? themeId,
    ThemeMode? themeMode,
    String? defaultRoutineProfile,
    bool? use24HourClock,
    bool? calendarSyncConnected,
    bool? autoDnd,
    String? currencyCode,
    String? currencySymbol,
  }) {
    return AppSettings(
      themeId: themeId ?? this.themeId,
      themeMode: themeMode ?? this.themeMode,
      defaultRoutineProfile:
          defaultRoutineProfile ?? this.defaultRoutineProfile,
      use24HourClock: use24HourClock ?? this.use24HourClock,
      calendarSyncConnected:
          calendarSyncConnected ?? this.calendarSyncConnected,
      autoDnd: autoDnd ?? this.autoDnd,
      currencyCode: currencyCode ?? this.currencyCode,
      currencySymbol: currencySymbol ?? this.currencySymbol,
    );
  }
}
