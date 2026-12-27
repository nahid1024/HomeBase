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

  AppSettings load() {
    const defaults = AppSettings();
    final themeName = _prefs.getString(_kThemeId);
    final modeName = _prefs.getString(_kThemeMode);
    final defaultProfile = _prefs.getString(_kDefaultProfile);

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
    ]);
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
    ]);
  }
}
