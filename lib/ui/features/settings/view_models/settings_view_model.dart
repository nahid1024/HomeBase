import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/settings_repository.dart';
import '../../../../data/services/sync_change_tracker.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../core/theme/app_themes.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({
    SettingsRepository? repository,
    this._changeTracker,
    DateTime Function()? nowProvider,
  }) : _repository = repository,
       _nowProvider = nowProvider ?? DateTime.now,
       _settings = repository?.load() ?? const AppSettings();

  final SettingsRepository? _repository;
  final SyncChangeTracker? _changeTracker;
  final DateTime Function() _nowProvider;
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

  void _persist({bool markSynced = false}) {
    final repo = _repository;
    final snapshot = _settings;
    final nowUtc = _nowProvider().toUtc();
    if (repo != null) {
      _pendingWrite = _pendingWrite
          .then((_) async {
            await repo.save(snapshot);
            if (markSynced) {
              await repo.setSyncedSettingsUpdatedAt(nowUtc);
            }
          })
          .catchError((_) {});
    }
    if (markSynced) {
      _changeTracker?.markDirty(at: nowUtc);
    }
  }

  void selectTheme(HomeBaseThemeId themeId) {
    if (_settings.themeId == themeId) return;
    _settings = _settings.copyWith(themeId: themeId);
    _persist(markSynced: true);
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    if (_settings.themeMode == mode) return;
    _settings = _settings.copyWith(themeMode: mode);
    _persist(markSynced: true);
    notifyListeners();
  }

  void setDefaultProfile(String profileName) {
    if (_settings.defaultRoutineProfile == profileName) return;
    _settings = _settings.copyWith(defaultRoutineProfile: profileName);
    _persist(markSynced: true);
    notifyListeners();
  }

  void toggle24HourClock(bool value) {
    if (_settings.use24HourClock == value) return;
    _settings = _settings.copyWith(use24HourClock: value);
    _persist(markSynced: true);
    notifyListeners();
  }

  void toggleCalendarSync(bool value) {
    if (_settings.calendarSyncConnected == value) return;
    _settings = _settings.copyWith(calendarSyncConnected: value);
    _persist(markSynced: false);
    notifyListeners();
  }

  void setSelectedCalendarIds(List<String>? ids) {
    final normalized = ids != null ? List<String>.unmodifiable(ids) : null;
    _settings = normalized == null
        ? _settings.copyWith(clearSelectedCalendarIds: true)
        : _settings.copyWith(selectedCalendarIds: normalized);
    _persist(markSynced: false);
    notifyListeners();
  }

  void toggleAutoDnd(bool value) {
    if (_settings.autoDnd == value) return;
    _settings = _settings.copyWith(autoDnd: value);
    _persist(markSynced: false);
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
    _persist(markSynced: false);
    notifyListeners();
  }

  void setCurrency(String code, String symbol) {
    if (_settings.currencyCode == code && _settings.currencySymbol == symbol) {
      return;
    }
    _settings = _settings.copyWith(currencyCode: code, currencySymbol: symbol);
    _persist(markSynced: true);
    notifyListeners();
  }

  void setMenuBarIconEnabled(bool enabled) {
    final nextBehavior = enabled
        ? _settings.launchBehavior
        : MacOsLaunchBehavior.fullApp;
    if (_settings.menuBarIconEnabled == enabled &&
        _settings.launchBehavior == nextBehavior) {
      return;
    }
    _settings = _settings.copyWith(
      menuBarIconEnabled: enabled,
      launchBehavior: nextBehavior,
    );
    _persist(markSynced: false);
    notifyListeners();
  }

  void setLaunchBehavior(MacOsLaunchBehavior behavior) {
    if (!_settings.menuBarIconEnabled &&
        behavior == MacOsLaunchBehavior.menuBarOnly) {
      return;
    }
    if (_settings.launchBehavior == behavior) return;
    _settings = _settings.copyWith(launchBehavior: behavior);
    _persist(markSynced: false);
    notifyListeners();
  }

  void setSyncIntervalMinutes(int minutes) {
    final normalized = AppSettings.normalizeSyncIntervalMinutes(minutes);
    if (_settings.syncIntervalMinutes == normalized) return;
    _settings = _settings.copyWith(syncIntervalMinutes: normalized);
    _persist(markSynced: false);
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
