import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/settings_repository.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../core/theme/app_themes.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({SettingsRepository? repository})
    : _repository = repository,
      _settings = repository?.load() ?? const AppSettings();

  final SettingsRepository? _repository;
  AppSettings _settings;
  Future<void> _pendingWrite = Future<void>.value();

  AppSettings get settings => _settings;

  HomeBaseThemePreset get activeThemePreset =>
      HomeBaseThemes.byId(_settings.themeId);

  Future<void> init() async {
    await reload();
  }

  Future<void> reload() async {
    final repo = _repository;
    if (repo == null) return;
    _settings = repo.load();
    notifyListeners();
  }

  Future<void> flush() => _pendingWrite;

  void _persist() {
    final repo = _repository;
    if (repo == null) return;
    final snapshot = _settings;
    _pendingWrite = _pendingWrite
        .then((_) => repo.save(snapshot))
        .catchError((_) {});
  }

  void selectTheme(HomeBaseThemeId themeId) {
    if (_settings.themeId == themeId) return;
    _settings = _settings.copyWith(themeId: themeId);
    _persist();
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    if (_settings.themeMode == mode) return;
    _settings = _settings.copyWith(themeMode: mode);
    _persist();
    notifyListeners();
  }

  void setDefaultProfile(String profileName) {
    if (_settings.defaultRoutineProfile == profileName) return;
    _settings = _settings.copyWith(defaultRoutineProfile: profileName);
    _persist();
    notifyListeners();
  }

  void toggle24HourClock(bool value) {
    if (_settings.use24HourClock == value) return;
    _settings = _settings.copyWith(use24HourClock: value);
    _persist();
    notifyListeners();
  }

  void toggleCalendarSync(bool value) {
    if (_settings.calendarSyncConnected == value) return;
    _settings = _settings.copyWith(calendarSyncConnected: value);
    _persist();
    notifyListeners();
  }

  void setSelectedCalendarIds(List<String>? ids) {
    final normalized = ids != null ? List<String>.unmodifiable(ids) : null;
    _settings = normalized == null
        ? _settings.copyWith(clearSelectedCalendarIds: true)
        : _settings.copyWith(selectedCalendarIds: normalized);
    _persist();
    notifyListeners();
  }

  void toggleAutoDnd(bool value) {
    if (_settings.autoDnd == value) return;
    _settings = _settings.copyWith(autoDnd: value);
    _persist();
    notifyListeners();
  }

  void setChimeSound({String? uri, required String title}) {
    final cleanTitle = title.trim().isEmpty
        ? 'Default device chime'
        : title.trim();
    _settings = uri == null || uri.trim().isEmpty
        ? _settings.copyWith(
            clearChimeSoundUri: true,
            chimeSoundTitle: cleanTitle,
          )
        : _settings.copyWith(
            chimeSoundUri: uri,
            chimeSoundTitle: cleanTitle,
          );
    _persist();
    notifyListeners();
  }

  void setCurrency(String code, String symbol) {
    if (_settings.currencyCode == code && _settings.currencySymbol == symbol) {
      return;
    }
    _settings = _settings.copyWith(currencyCode: code, currencySymbol: symbol);
    _persist();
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
      'settings': _settings.toJson(),
      'summary': {
        'routineProfiles': routineCount,
        'todos': todoCount,
        'transactions': txCount,
        'workouts': workoutCount,
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> resetSettings() async {
    _settings = const AppSettings();
    final repo = _repository;
    if (repo != null) {
      _pendingWrite = _pendingWrite
          .then((_) => repo.reset())
          .catchError((_) {});
      await _pendingWrite;
    }
    notifyListeners();
  }
}
