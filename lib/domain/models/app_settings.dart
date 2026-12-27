import 'package:material_ui/material_ui.dart';

import '../../ui/core/theme/app_themes.dart';

@immutable
class AppSettings {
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
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final themeName = json['themeId'] as String? ?? json['theme'] as String?;
    final modeName = json['themeMode'] as String?;
    final rawCalIds = json['selectedCalendarIds'];
    final parsedCalIds = rawCalIds is List<dynamic>
        ? rawCalIds.whereType<String>().toList()
        : null;
    final rawChimeTitle = json['chimeSoundTitle'] as String?;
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
  }) {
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
    );
  }
}
