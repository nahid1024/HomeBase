import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/app_settings.dart';
import '../../ui/core/theme/app_themes.dart';

class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static const String _kThemeId = 'hb.settings.themeId';
  static const String _kThemeMode = 'hb.settings.themeMode';
  static const String _kDefaultProfile = 'hb.settings.defaultRoutineProfile';
  static const String _kUse24Hour = 'hb.settings.use24HourClock';
  static const String _kCalendarSync = 'hb.settings.calendarSyncConnected';
  static const String _kSelectedCalendarIds = 'hb.settings.selectedCalendarIds';
  static const String _kAutoDnd = 'hb.settings.autoDnd';
  static const String _kChimeSoundUri = 'hb.settings.chimeSoundUri';
  static const String _kChimeSoundTitle = 'hb.settings.chimeSoundTitle';
  static const String _kCurrencyCode = 'hb.settings.currencyCode';
  static const String _kCurrencySymbol = 'hb.settings.currencySymbol';
  static const String _kMenuBarIconEnabled = 'hb.settings.menuBarIconEnabled';
  static const String _kLaunchBehavior = 'hb.settings.launchBehavior';
  static const String _kSyncIntervalMinutes = 'hb.settings.syncIntervalMinutes';
  static const String _kSyncedSettingsUpdatedAt = 'hb.sync.settingsUpdatedAt';

  AppSettings load() {
    const defaults = AppSettings();
    final themeName = _prefs.getString(_kThemeId);
    final modeName = _prefs.getString(_kThemeMode);
    final defaultProfile = _prefs.getString(_kDefaultProfile);
    final menuBarIconEnabled =
        _prefs.getBool(_kMenuBarIconEnabled) ?? defaults.menuBarIconEnabled;
    final launchName = _prefs.getString(_kLaunchBehavior);
    final parsedLaunchBehavior = MacOsLaunchBehavior.values.firstWhere(
      (b) => b.name == launchName,
      orElse: () => defaults.launchBehavior,
    );

    return AppSettings(
      themeId: HomeBaseThemeId.values.firstWhere(
        (t) => t.name == themeName,
        orElse: () => defaults.themeId,
      ),
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => defaults.themeMode,
      ),
      defaultRoutineProfile:
          defaultProfile != null && defaultProfile.trim().isNotEmpty
          ? defaultProfile
          : defaults.defaultRoutineProfile,
      use24HourClock: _prefs.getBool(_kUse24Hour) ?? defaults.use24HourClock,
      calendarSyncConnected:
          _prefs.getBool(_kCalendarSync) ?? defaults.calendarSyncConnected,
      selectedCalendarIds: _prefs.getStringList(_kSelectedCalendarIds),
      autoDnd: _prefs.getBool(_kAutoDnd) ?? defaults.autoDnd,
      chimeSoundUri: _prefs.getString(_kChimeSoundUri),
      chimeSoundTitle:
          _prefs.getString(_kChimeSoundTitle) ?? defaults.chimeSoundTitle,
      currencyCode: _prefs.getString(_kCurrencyCode) ?? defaults.currencyCode,
      currencySymbol:
          _prefs.getString(_kCurrencySymbol) ?? defaults.currencySymbol,
      menuBarIconEnabled: menuBarIconEnabled,
      launchBehavior: menuBarIconEnabled
          ? parsedLaunchBehavior
          : MacOsLaunchBehavior.fullApp,
      syncIntervalMinutes: AppSettings.normalizeSyncIntervalMinutes(
        _prefs.getInt(_kSyncIntervalMinutes),
      ),
    );
  }

  DateTime getSyncedSettingsUpdatedAt() {
    final ms = _prefs.getInt(_kSyncedSettingsUpdatedAt);
    if (ms == null) {
      return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> setSyncedSettingsUpdatedAt(DateTime utc) async {
    await _prefs.setInt(
      _kSyncedSettingsUpdatedAt,
      utc.toUtc().millisecondsSinceEpoch,
    );
  }

  Future<void> save(AppSettings settings) async {
    await Future.wait([
      _prefs.setString(_kThemeId, settings.themeId.name),
      _prefs.setString(_kThemeMode, settings.themeMode.name),
      _prefs.setString(_kDefaultProfile, settings.defaultRoutineProfile),
      _prefs.setBool(_kUse24Hour, settings.use24HourClock),
      _prefs.setBool(_kCalendarSync, settings.calendarSyncConnected),
      if (settings.selectedCalendarIds != null)
        _prefs.setStringList(
          _kSelectedCalendarIds,
          settings.selectedCalendarIds!,
        )
      else
        _prefs.remove(_kSelectedCalendarIds),
      _prefs.setBool(_kAutoDnd, settings.autoDnd),
      if (settings.chimeSoundUri != null)
        _prefs.setString(_kChimeSoundUri, settings.chimeSoundUri!)
      else
        _prefs.remove(_kChimeSoundUri),
      _prefs.setString(_kChimeSoundTitle, settings.chimeSoundTitle),
      _prefs.setString(_kCurrencyCode, settings.currencyCode),
      _prefs.setString(_kCurrencySymbol, settings.currencySymbol),
      _prefs.setBool(_kMenuBarIconEnabled, settings.menuBarIconEnabled),
      _prefs.setString(
        _kLaunchBehavior,
        settings.effectiveLaunchBehavior.name,
      ),
      _prefs.setInt(_kSyncIntervalMinutes, settings.syncIntervalMinutes),
    ]);
  }

  /// Applies cross-device synced settings while preserving all device-local
  /// settings (macOS menu bar / launch behavior, Auto-DND, chime URI, calendars).
  Future<void> saveSyncedSettingsOnly(
    AppSettings remoteSettings,
    DateTime updatedAtUtc,
  ) async {
    final current = load();
    final merged = current.copyWith(
      themeId: remoteSettings.themeId,
      themeMode: remoteSettings.themeMode,
      defaultRoutineProfile: remoteSettings.defaultRoutineProfile,
      use24HourClock: remoteSettings.use24HourClock,
      currencyCode: remoteSettings.currencyCode,
      currencySymbol: remoteSettings.currencySymbol,
    );
    await save(merged);
    await setSyncedSettingsUpdatedAt(updatedAtUtc);
  }

  Future<void> reset() async {
    await Future.wait([
      _prefs.remove(_kThemeId),
      _prefs.remove(_kThemeMode),
      _prefs.remove(_kDefaultProfile),
      _prefs.remove(_kUse24Hour),
      _prefs.remove(_kCalendarSync),
      _prefs.remove(_kSelectedCalendarIds),
      _prefs.remove(_kAutoDnd),
      _prefs.remove(_kChimeSoundUri),
      _prefs.remove(_kChimeSoundTitle),
      _prefs.remove(_kCurrencyCode),
      _prefs.remove(_kCurrencySymbol),
      _prefs.remove(_kMenuBarIconEnabled),
      _prefs.remove(_kLaunchBehavior),
      _prefs.remove(_kSyncIntervalMinutes),
      _prefs.remove(_kSyncedSettingsUpdatedAt),
    ]);
  }
}
