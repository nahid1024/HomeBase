import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/pomodoro_models.dart';
import '../database/app_database.dart' as db;
import '../services/sync_change_tracker.dart';
import '../services/sync_merge_engine.dart';

class PomodoroRepository {
  PomodoroRepository(
    this._database,
    this._prefs, {
    this._changeTracker,
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final db.AppDatabase _database;
  final SharedPreferences _prefs;
  final SyncChangeTracker? _changeTracker;
  final DateTime Function() _nowProvider;

  static const String _kMode = 'hb.pomodoro.mode';
  static const String _kFocusMinutes = 'hb.pomodoro.focusMinutes';
  static const String _kShortBreakMinutes = 'hb.pomodoro.shortBreakMinutes';
  static const String _kLongBreakMinutes = 'hb.pomodoro.longBreakMinutes';
  static const String _kRemainingSeconds = 'hb.pomodoro.remainingSeconds';
  static const String _kIsRunning = 'hb.pomodoro.isRunning';
  static const String _kHasCompleted = 'hb.pomodoro.hasCompletedSession';
  static const String _kSessionIndex = 'hb.pomodoro.sessionIndex';
  static const String _kTotalSessions = 'hb.pomodoro.totalSessions';
  static const String _kDndEnabled = 'hb.pomodoro.dndEnabled';
  static const String _kChimeEnabled = 'hb.pomodoro.chimeEnabled';
  static const String _kLinkedTaskId = 'hb.pomodoro.linkedTaskId';
  static const String _kLinkedTaskTitle = 'hb.pomodoro.linkedTaskTitle';
  static const String _kLinkedTaskSubtitle = 'hb.pomodoro.linkedTaskSubtitle';
  static const String _kLinkedTaskBadge = 'hb.pomodoro.linkedTaskBadge';
  static const String _kLinkedTaskType = 'hb.pomodoro.linkedTaskType';
  static const String _kTargetEndTimeMs = 'hb.pomodoro.targetEndTimeMs';
  static const String _kPomodoroPrefsUpdatedAt =
      'hb.sync.pomodoroPrefsUpdatedAt';
  static const String _kPomodoroTimerStateUpdatedAt =
      'hb.sync.pomodoroTimerStateUpdatedAt';

  DateTime _nowUtc() => _nowProvider().toUtc();

  DateTime getPomodoroPrefsUpdatedAt() {
    final ms = _prefs.getInt(_kPomodoroPrefsUpdatedAt);
    if (ms == null) return db.AppDatabase.epochZero;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> setPomodoroPrefsUpdatedAt(DateTime utc) async {
    await _prefs.setInt(
      _kPomodoroPrefsUpdatedAt,
      utc.toUtc().millisecondsSinceEpoch,
    );
  }

  DateTime getPomodoroTimerStateUpdatedAt() {
    final ms = _prefs.getInt(_kPomodoroTimerStateUpdatedAt);
    if (ms == null) return db.AppDatabase.epochZero;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> setPomodoroTimerStateUpdatedAt(DateTime utc) async {
    await _prefs.setInt(
      _kPomodoroTimerStateUpdatedAt,
      utc.toUtc().millisecondsSinceEpoch,
    );
  }

  PomodoroState loadState({bool? fallbackDnd}) {
    const defaults = PomodoroState();
    final modeName = _prefs.getString(_kMode);
    final mode = PomodoroMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => defaults.mode,
    );
    final focusMins =
        (_prefs.getInt(_kFocusMinutes) ?? defaults.focusMinutes).clamp(1, 120);
    final shortMins =
        (_prefs.getInt(_kShortBreakMinutes) ?? defaults.shortBreakMinutes)
            .clamp(1, 60);
    final longMins =
        (_prefs.getInt(_kLongBreakMinutes) ?? defaults.longBreakMinutes)
            .clamp(1, 90);
    final defaultRemaining = switch (mode) {
      PomodoroMode.focus => focusMins * 60,
      PomodoroMode.shortBreak => shortMins * 60,
      PomodoroMode.longBreak => longMins * 60,
    };
    final remaining = _prefs.getInt(_kRemainingSeconds) ?? defaultRemaining;
    final targetEndMs = _prefs.getInt(_kTargetEndTimeMs);
    final targetEndTime = targetEndMs != null
        ? DateTime.fromMillisecondsSinceEpoch(targetEndMs)
        : null;
    final typeName = _prefs.getString(_kLinkedTaskType);
    final linkedType = PomodoroFocusTargetType.values.firstWhere(
      (t) => t.name == typeName,
      orElse: () => defaults.linkedTaskType,
    );

    return PomodoroState(
      mode: mode,
      focusMinutes: focusMins,
      shortBreakMinutes: shortMins,
      longBreakMinutes: longMins,
      remainingSeconds: remaining.clamp(0, 120 * 60),
      isRunning: _prefs.getBool(_kIsRunning) ?? false,
      hasCompletedSession: _prefs.getBool(_kHasCompleted) ?? false,
      sessionIndex: (_prefs.getInt(_kSessionIndex) ?? defaults.sessionIndex)
          .clamp(1, 4),
      totalSessions: _prefs.getInt(_kTotalSessions) ?? defaults.totalSessions,
      dndEnabled: _prefs.getBool(_kDndEnabled) ?? fallbackDnd ?? defaults.dndEnabled,
      chimeEnabled: _prefs.getBool(_kChimeEnabled) ?? defaults.chimeEnabled,
      linkedTaskId: _prefs.getString(_kLinkedTaskId),
      linkedTaskTitle:
          _prefs.getString(_kLinkedTaskTitle) ?? defaults.linkedTaskTitle,
      linkedTaskSubtitle:
          _prefs.getString(_kLinkedTaskSubtitle) ?? defaults.linkedTaskSubtitle,
      linkedTaskBadge:
          _prefs.getString(_kLinkedTaskBadge) ?? defaults.linkedTaskBadge,
      linkedTaskType: linkedType,
      targetEndTime: targetEndTime,
    );
  }

  Future<void> saveState(PomodoroState state, {bool markSynced = true}) async {
    const defaults = PomodoroState();
    final prevMode = _prefs.getString(_kMode) ?? defaults.mode.name;
    final prevFocus = _prefs.getInt(_kFocusMinutes) ?? defaults.focusMinutes;
    final prevShort =
        _prefs.getInt(_kShortBreakMinutes) ?? defaults.shortBreakMinutes;
    final prevLong =
        _prefs.getInt(_kLongBreakMinutes) ?? defaults.longBreakMinutes;
    final prevRemaining =
        _prefs.getInt(_kRemainingSeconds) ?? defaults.remainingSeconds;
    final prevIsRunning = _prefs.getBool(_kIsRunning) ?? defaults.isRunning;
    final prevHasCompleted =
        _prefs.getBool(_kHasCompleted) ?? defaults.hasCompletedSession;
    final prevSessionIndex =
        _prefs.getInt(_kSessionIndex) ?? defaults.sessionIndex;
    final prevTotal = _prefs.getInt(_kTotalSessions) ?? defaults.totalSessions;
    final prevChime = _prefs.getBool(_kChimeEnabled) ?? defaults.chimeEnabled;
    final prevLinkedTaskId = _prefs.getString(_kLinkedTaskId);
    final prevLinkedTaskTitle =
        _prefs.getString(_kLinkedTaskTitle) ?? defaults.linkedTaskTitle;
    final prevLinkedTaskSubtitle =
        _prefs.getString(_kLinkedTaskSubtitle) ?? defaults.linkedTaskSubtitle;
    final prevLinkedTaskBadge =
        _prefs.getString(_kLinkedTaskBadge) ?? defaults.linkedTaskBadge;
    final prevLinkedTaskType =
        _prefs.getString(_kLinkedTaskType) ?? defaults.linkedTaskType.name;
    final prevTargetEndMs = _prefs.getInt(_kTargetEndTimeMs);
    final nextTargetEndMs = state.targetEndTime?.millisecondsSinceEpoch;

    final remainingChanged =
        (!state.isRunning || prevIsRunning != state.isRunning) &&
        prevRemaining != state.remainingSeconds;

    final syncedPrefsChanged =
        prevFocus != state.focusMinutes ||
        prevShort != state.shortBreakMinutes ||
        prevLong != state.longBreakMinutes ||
        prevTotal != state.totalSessions ||
        prevChime != state.chimeEnabled;

    final syncedTimerStateChanged =
        prevMode != state.mode.name ||
        remainingChanged ||
        prevIsRunning != state.isRunning ||
        prevHasCompleted != state.hasCompletedSession ||
        prevSessionIndex != state.sessionIndex ||
        prevLinkedTaskId != state.linkedTaskId ||
        prevLinkedTaskTitle != state.linkedTaskTitle ||
        prevLinkedTaskSubtitle != state.linkedTaskSubtitle ||
        prevLinkedTaskBadge != state.linkedTaskBadge ||
        prevLinkedTaskType != state.linkedTaskType.name ||
        prevTargetEndMs != nextTargetEndMs;

    final nowUtc = _nowUtc();
    final futures = <Future<bool>>[
      _prefs.setString(_kMode, state.mode.name),
      _prefs.setInt(_kFocusMinutes, state.focusMinutes),
      _prefs.setInt(_kShortBreakMinutes, state.shortBreakMinutes),
      _prefs.setInt(_kLongBreakMinutes, state.longBreakMinutes),
      _prefs.setInt(_kRemainingSeconds, state.remainingSeconds),
      _prefs.setBool(_kIsRunning, state.isRunning),
      _prefs.setBool(_kHasCompleted, state.hasCompletedSession),
      _prefs.setInt(_kSessionIndex, state.sessionIndex),
      _prefs.setInt(_kTotalSessions, state.totalSessions),
      _prefs.setBool(_kDndEnabled, state.dndEnabled),
      _prefs.setBool(_kChimeEnabled, state.chimeEnabled),
      _prefs.setString(_kLinkedTaskTitle, state.linkedTaskTitle),
      _prefs.setString(_kLinkedTaskSubtitle, state.linkedTaskSubtitle),
      _prefs.setString(_kLinkedTaskBadge, state.linkedTaskBadge),
      _prefs.setString(_kLinkedTaskType, state.linkedTaskType.name),
      if (state.linkedTaskId != null)
        _prefs.setString(_kLinkedTaskId, state.linkedTaskId!)
      else
        _prefs.remove(_kLinkedTaskId),
      if (state.targetEndTime != null)
        _prefs.setInt(
          _kTargetEndTimeMs,
          state.targetEndTime!.millisecondsSinceEpoch,
        )
      else
        _prefs.remove(_kTargetEndTimeMs),
    ];
    await Future.wait(futures);
    if (markSynced) {
      if (syncedPrefsChanged) {
        await setPomodoroPrefsUpdatedAt(nowUtc);
      }
      if (syncedTimerStateChanged) {
        await setPomodoroTimerStateUpdatedAt(nowUtc);
      }
      if (syncedPrefsChanged || syncedTimerStateChanged) {
        _changeTracker?.markDirty(at: nowUtc);
      }
    }
  }

  Future<void> recordSession(PomodoroSessionLog log) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      await _database.clearTombstone(SyncEntityTypes.pomodoroSessions, log.id);
      await _database.into(_database.pomodoroSessions).insert(
        db.PomodoroSessionsCompanion.insert(
          id: log.id,
          mode: log.mode.name,
          durationSeconds: log.durationSeconds,
          completedAt: log.completedAt,
          linkedTaskTitle: log.linkedTaskTitle,
          linkedTaskType: log.linkedTaskType.name,
          updatedAt: Value(nowUtc),
        ),
        mode: InsertMode.insertOrReplace,
      );
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<List<PomodoroSessionLog>> loadSessions() async {
    final rows = await (_database.select(_database.pomodoroSessions)
          ..orderBy([(t) => OrderingTerm.desc(t.completedAt)]))
        .get();
    return [
      for (final row in rows)
        PomodoroSessionLog(
          id: row.id,
          mode: PomodoroMode.values.firstWhere(
            (m) => m.name == row.mode,
            orElse: () => PomodoroMode.focus,
          ),
          durationSeconds: row.durationSeconds,
          completedAt: row.completedAt,
          linkedTaskTitle: row.linkedTaskTitle,
          linkedTaskType: PomodoroFocusTargetType.values.firstWhere(
            (t) => t.name == row.linkedTaskType,
            orElse: () => PomodoroFocusTargetType.todo,
          ),
        ),
    ];
  }

  Future<int> countFocusSessionsToday(DateTime now) async {
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    final rows = await (_database.select(_database.pomodoroSessions)
          ..where(
            (t) =>
                t.mode.equals(PomodoroMode.focus.name) &
                t.completedAt.isBiggerOrEqualValue(start) &
                t.completedAt.isSmallerThanValue(end),
          ))
        .get();
    return rows.length;
  }

  Future<void> clearPrefs() async {
    await Future.wait([
      _prefs.remove(_kMode),
      _prefs.remove(_kFocusMinutes),
      _prefs.remove(_kShortBreakMinutes),
      _prefs.remove(_kLongBreakMinutes),
      _prefs.remove(_kRemainingSeconds),
      _prefs.remove(_kIsRunning),
      _prefs.remove(_kHasCompleted),
      _prefs.remove(_kSessionIndex),
      _prefs.remove(_kTotalSessions),
      _prefs.remove(_kDndEnabled),
      _prefs.remove(_kChimeEnabled),
      _prefs.remove(_kLinkedTaskId),
      _prefs.remove(_kLinkedTaskTitle),
      _prefs.remove(_kLinkedTaskSubtitle),
      _prefs.remove(_kLinkedTaskBadge),
      _prefs.remove(_kLinkedTaskType),
      _prefs.remove(_kTargetEndTimeMs),
      _prefs.remove(_kPomodoroPrefsUpdatedAt),
      _prefs.remove(_kPomodoroTimerStateUpdatedAt),
    ]);
  }
}
