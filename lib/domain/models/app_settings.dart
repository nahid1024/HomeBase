import 'package:material_ui/material_ui.dart';

import '../../ui/core/theme/app_themes.dart';

enum MacOsLaunchBehavior { fullApp, menuBarOnly }

@immutable
class AppSettings {
  static const List<int> syncIntervalOptions = <int>[1, 5, 15, 30, 60, 0];

  static int normalizeSyncIntervalMinutes(int? minutes) {
    if (minutes != null && syncIntervalOptions.contains(minutes)) {
      return minutes;
    }
    return 15;
  }

  static String formatSyncInterval(int minutes) => switch (minutes) {
    <= 0 => 'Manual only',
    1 => 'Every 1 min',
    60 => 'Every 1 hour',
    _ => 'Every $minutes min',
  };

  const AppSettings({
    this.themeId = HomeBaseThemeId.forestSage,
    this.themeMode = ThemeMode.system,
    this.defaultRoutineProfile = 'My Routine',
    this.use24HourClock = false,
    this.calendarSyncConnected = false,
    this.selectedCalendarIds,
    this.autoDnd = false,
    this.chimeSoundUri,
    this.chimeSoundTitle = 'Default device chime',
    this.currencyCode = 'BDT',
    this.currencySymbol = '৳',
    this.menuBarIconEnabled = true,
    this.launchBehavior = MacOsLaunchBehavior.fullApp,
    this.syncIntervalMinutes = 15,
  });

  final HomeBaseThemeId themeId;
  final ThemeMode themeMode;
  final String defaultRoutineProfile;
  final bool use24HourClock;
  final bool calendarSyncConnected;
  final List<String>? selectedCalendarIds;
  final bool autoDnd;
  final String? chimeSoundUri;
  final String chimeSoundTitle;
  final String currencyCode;
  final String currencySymbol;
  final bool menuBarIconEnabled;
  final MacOsLaunchBehavior launchBehavior;
  final int syncIntervalMinutes;

  MacOsLaunchBehavior get effectiveLaunchBehavior =>
      menuBarIconEnabled ? launchBehavior : MacOsLaunchBehavior.fullApp;

  Duration? get syncIntervalDuration => syncIntervalMinutes > 0
      ? Duration(minutes: syncIntervalMinutes)
      : null;

  Map<String, Object?> toJson() => <String, Object?>{
    'themeId': themeId.name,
    'themeMode': themeMode.name,
    'defaultRoutineProfile': defaultRoutineProfile,
    'use24HourClock': use24HourClock,
    'calendarSyncConnected': calendarSyncConnected,
    'selectedCalendarIds': selectedCalendarIds,
    'autoDnd': autoDnd,
    'chimeSoundUri': chimeSoundUri,
    'chimeSoundTitle': chimeSoundTitle,
    'currencyCode': currencyCode,
    'currencySymbol': currencySymbol,
    'menuBarIconEnabled': menuBarIconEnabled,
    'launchBehavior': launchBehavior.name,
    'syncIntervalMinutes': syncIntervalMinutes,
  };

  /// Serializes only cross-device preferences (excludes device-local macOS,
  /// Android DND/chime, and local calendar settings).
  Map<String, Object?> toSyncedJson() => <String, Object?>{
    'themeId': themeId.name,
    'themeMode': themeMode.name,
    'defaultRoutineProfile': defaultRoutineProfile,
    'use24HourClock': use24HourClock,
    'currencyCode': currencyCode,
    'currencySymbol': currencySymbol,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final themeName = json['themeId'] as String? ?? json['theme'] as String?;
    final modeName = json['themeMode'] as String?;
    final rawCalIds = json['selectedCalendarIds'];
    final parsedCalIds = rawCalIds is List<dynamic>
        ? rawCalIds.whereType<String>().toList()
        : null;
    final rawChimeTitle = json['chimeSoundTitle'] as String?;
    final launchName = json['launchBehavior'] as String?;
    final menuBarEnabled = json['menuBarIconEnabled'] as bool? ?? true;
    final parsedLaunchBehavior = MacOsLaunchBehavior.values.firstWhere(
      (b) => b.name == launchName,
      orElse: () => MacOsLaunchBehavior.fullApp,
    );
    return AppSettings(
      themeId: HomeBaseThemeId.values.firstWhere(
        (t) => t.name == themeName,
        orElse: () => HomeBaseThemeId.forestSage,
      ),
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => ThemeMode.system,
      ),
      defaultRoutineProfile:
          (json['defaultRoutineProfile'] as String?)?.trim().isNotEmpty == true
          ? (json['defaultRoutineProfile'] as String).trim()
          : 'My Routine',
      use24HourClock: json['use24HourClock'] as bool? ?? false,
      calendarSyncConnected: json['calendarSyncConnected'] as bool? ?? false,
      selectedCalendarIds: parsedCalIds,
      autoDnd: json['autoDnd'] as bool? ?? false,
      chimeSoundUri: json['chimeSoundUri'] as String?,
      chimeSoundTitle:
          rawChimeTitle != null && rawChimeTitle.trim().isNotEmpty
          ? rawChimeTitle.trim()
          : 'Default device chime',
      currencyCode: (json['currencyCode'] as String?) ?? 'BDT',
      currencySymbol: (json['currencySymbol'] as String?) ?? '৳',
      menuBarIconEnabled: menuBarEnabled,
      launchBehavior: menuBarEnabled
          ? parsedLaunchBehavior
          : MacOsLaunchBehavior.fullApp,
      syncIntervalMinutes: normalizeSyncIntervalMinutes(
        (json['syncIntervalMinutes'] as num?)?.toInt(),
      ),
    );
  }

  AppSettings copyWith({
    HomeBaseThemeId? themeId,
    ThemeMode? themeMode,
    String? defaultRoutineProfile,
    bool? use24HourClock,
    bool? calendarSyncConnected,
    List<String>? selectedCalendarIds,
    bool clearSelectedCalendarIds = false,
    bool? autoDnd,
    String? chimeSoundUri,
    bool clearChimeSoundUri = false,
    String? chimeSoundTitle,
    String? currencyCode,
    String? currencySymbol,
    bool? menuBarIconEnabled,
    MacOsLaunchBehavior? launchBehavior,
    int? syncIntervalMinutes,
  }) {
    final nextMenuBarEnabled = menuBarIconEnabled ?? this.menuBarIconEnabled;
    final nextLaunchBehavior = launchBehavior ?? this.launchBehavior;
    return AppSettings(
      themeId: themeId ?? this.themeId,
      themeMode: themeMode ?? this.themeMode,
      defaultRoutineProfile:
          defaultRoutineProfile ?? this.defaultRoutineProfile,
      use24HourClock: use24HourClock ?? this.use24HourClock,
      calendarSyncConnected:
          calendarSyncConnected ?? this.calendarSyncConnected,
      selectedCalendarIds: clearSelectedCalendarIds
          ? null
          : (selectedCalendarIds ?? this.selectedCalendarIds),
      autoDnd: autoDnd ?? this.autoDnd,
      chimeSoundUri: clearChimeSoundUri
          ? null
          : (chimeSoundUri ?? this.chimeSoundUri),
      chimeSoundTitle: chimeSoundTitle ?? this.chimeSoundTitle,
      currencyCode: currencyCode ?? this.currencyCode,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      menuBarIconEnabled: nextMenuBarEnabled,
      launchBehavior: nextMenuBarEnabled
          ? nextLaunchBehavior
          : MacOsLaunchBehavior.fullApp,
      syncIntervalMinutes: syncIntervalMinutes != null
          ? normalizeSyncIntervalMinutes(syncIntervalMinutes)
          : this.syncIntervalMinutes,
    );
  }
}
