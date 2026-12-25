import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/app_settings.dart';
import '../../../core/theme/app_themes.dart';

class SettingsViewModel extends ChangeNotifier {
  AppSettings _settings = const AppSettings();

  AppSettings get settings => _settings;

  HomeBaseThemePreset get activeThemePreset =>
      HomeBaseThemes.byId(_settings.themeId);

  void selectTheme(HomeBaseThemeId themeId) {
    if (_settings.themeId == themeId) return;
    _settings = _settings.copyWith(themeId: themeId);
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    if (_settings.themeMode == mode) return;
    _settings = _settings.copyWith(themeMode: mode);
    notifyListeners();
  }

  void setDefaultProfile(String profileName) {
    if (_settings.defaultRoutineProfile == profileName) return;
    _settings = _settings.copyWith(defaultRoutineProfile: profileName);
    notifyListeners();
  }

  void toggle24HourClock(bool value) {
    if (_settings.use24HourClock == value) return;
    _settings = _settings.copyWith(use24HourClock: value);
    notifyListeners();
  }

  void toggleCalendarSync(bool value) {
    if (_settings.calendarSyncConnected == value) return;
    _settings = _settings.copyWith(calendarSyncConnected: value);
    notifyListeners();
  }

  void toggleAutoDnd(bool value) {
    if (_settings.autoDnd == value) return;
    _settings = _settings.copyWith(autoDnd: value);
    notifyListeners();
  }

  void setCurrency(String code, String symbol) {
    if (_settings.currencyCode == code && _settings.currencySymbol == symbol) {
      return;
    }
    _settings = _settings.copyWith(currencyCode: code, currencySymbol: symbol);
    notifyListeners();
  }

  String exportBackupJson({
    required int routineCount,
    required int todoCount,
    required int txCount,
    required int workoutCount,
  }) {
    final payload = <String, Object?>{
      'app': 'HomeBase',
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': {
        'theme': _settings.themeId.name,
        'themeMode': _settings.themeMode.name,
        'defaultRoutineProfile': _settings.defaultRoutineProfile,
        'use24HourClock': _settings.use24HourClock,
        'calendarSyncConnected': _settings.calendarSyncConnected,
        'autoDnd': _settings.autoDnd,
        'currencyCode': _settings.currencyCode,
      },
      'summary': {
        'routineProfiles': routineCount,
        'todos': todoCount,
        'transactions': txCount,
        'workouts': workoutCount,
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  void resetSettings() {
    _settings = const AppSettings();
    notifyListeners();
  }
}
