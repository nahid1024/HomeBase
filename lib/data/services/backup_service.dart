import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/models/pomodoro_models.dart';
import '../database/app_database.dart' as db;
import '../repositories/expense_repository.dart';
import '../repositories/myday_repository.dart';
import '../repositories/pomodoro_repository.dart';
import '../repositories/settings_repository.dart';
import 'sync_change_tracker.dart';
import 'sync_merge_engine.dart';

class BackupService {
  BackupService({
    required this._database,
    required this._prefs,
    required this._settingsRepository,
    required this._pomodoroRepository,
    this._myDayRepository,
    this._changeTracker,
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final db.AppDatabase _database;
  final SharedPreferences _prefs;
  final SettingsRepository _settingsRepository;
  final PomodoroRepository _pomodoroRepository;
  final MyDayRepository? _myDayRepository;
  final SyncChangeTracker? _changeTracker;
  final DateTime Function() _nowProvider;

  static const int currentSchemaVersion = 1;

  Future<String> exportBackupJson() async {
    final settings = _settingsRepository.load();
    final pomodoroState = _pomodoroRepository.loadState(
      fallbackDnd: settings.autoDnd,
    );
    final tables = await _readAllTablesMap(includeUpdatedAt: false);

    final payload = <String, Object?>{
      'app': 'HomeBase',
      'schemaVersion': currentSchemaVersion,
      'exportedAt': _nowProvider().toUtc().toIso8601String(),
      'settings': settings.toJson(),
      'myDayState': <String, Object?>{
        'activeProfileId': _prefs.getString('hb.myday.activeProfileId'),
        'isPaused': _prefs.getBool('hb.myday.isPaused') ?? false,
        'lastResetDate': _prefs.getString('hb.myday.lastResetDate'),
      },
      'pomodoroState': <String, Object?>{
        'mode': pomodoroState.mode.name,
        'focusMinutes': pomodoroState.focusMinutes,
        'shortBreakMinutes': pomodoroState.shortBreakMinutes,
        'longBreakMinutes': pomodoroState.longBreakMinutes,
        'remainingSeconds': pomodoroState.remainingSeconds,
        'sessionIndex': pomodoroState.sessionIndex,
        'totalSessions': pomodoroState.totalSessions,
        'dndEnabled': pomodoroState.dndEnabled,
        'chimeEnabled': pomodoroState.chimeEnabled,
        'linkedTaskId': pomodoroState.linkedTaskId,
        'linkedTaskTitle': pomodoroState.linkedTaskTitle,
        'linkedTaskSubtitle': pomodoroState.linkedTaskSubtitle,
        'linkedTaskBadge': pomodoroState.linkedTaskBadge,
        'linkedTaskType': pomodoroState.linkedTaskType.name,
      },
      'data': tables,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<SyncPayload> exportSyncPayload({required String deviceId}) async {
    final nowUtc = _nowProvider().toUtc();
    final settings = _settingsRepository.load();
    final settingsAt = _settingsRepository.getSyncedSettingsUpdatedAt();

    final myDayPrefs = <String, Object?>{
      'activeProfileId': _prefs.getString('hb.myday.activeProfileId'),
      'isPaused': _prefs.getBool('hb.myday.isPaused') ?? false,
      'lastResetDate': _prefs.getString('hb.myday.lastResetDate'),
    };
    final myDayAt =
        _myDayRepository?.getMyDayPrefsUpdatedAt() ?? db.AppDatabase.epochZero;

    final pomoState = _pomodoroRepository.loadState(
      fallbackDnd: settings.autoDnd,
    );
    final pomoPrefs = <String, Object?>{
      'focusMinutes': pomoState.focusMinutes,
      'shortBreakMinutes': pomoState.shortBreakMinutes,
      'longBreakMinutes': pomoState.longBreakMinutes,
      'totalSessions': pomoState.totalSessions,
      'chimeEnabled': pomoState.chimeEnabled,
    };
    final pomoAt = _pomodoroRepository.getPomodoroPrefsUpdatedAt();

    final targetEndMs = pomoState.isRunning
        ? pomoState.targetEndTime?.toUtc().millisecondsSinceEpoch
        : null;
    final isActiveRunning = pomoState.isRunning && targetEndMs != null;
    final pomoTimerState = <String, Object?>{
      'mode': pomoState.mode.name,
      'isRunning': isActiveRunning,
      'remainingSeconds': isActiveRunning ? null : pomoState.remainingSeconds,
      'targetEndTimeMs': targetEndMs,
      'hasCompletedSession': pomoState.hasCompletedSession,
      'sessionIndex': pomoState.sessionIndex,
      'linkedTaskId': pomoState.linkedTaskId,
      'linkedTaskTitle': pomoState.linkedTaskTitle,
      'linkedTaskSubtitle': pomoState.linkedTaskSubtitle,
      'linkedTaskBadge': pomoState.linkedTaskBadge,
      'linkedTaskType': pomoState.linkedTaskType.name,
    };
    final pomoTimerAt = _pomodoroRepository.getPomodoroTimerStateUpdatedAt();

    final tables = await _readAllTablesMap(includeUpdatedAt: true);
    final tombstoneRows = await _database.select(_database.syncTombstones).get();

    return SyncPayload(
      schemaVersion: SyncPayload.currentSchemaVersion,
      exportedAt: nowUtc,
      deviceId: deviceId,
      syncedSettings: settings.toSyncedJson(),
      syncedSettingsUpdatedAt: settingsAt,
      myDayPrefs: myDayPrefs,
      myDayPrefsUpdatedAt: myDayAt,
      pomodoroPrefs: pomoPrefs,
      pomodoroPrefsUpdatedAt: pomoAt,
      pomodoroTimerState: pomoTimerState,
      pomodoroTimerStateUpdatedAt: pomoTimerAt,
      tables: tables,
      tombstones: [
        for (final t in tombstoneRows)
          SyncTombstoneRecord(
            entityType: t.entityType,
            entityId: t.entityId,
            deletedAt: t.deletedAt.toUtc(),
          ),
      ],
    );
  }

  Future<void> applySyncPayload(SyncPayload payload) async {
    final parsed = _parseTableCompanions(
      payload.tables,
      fallbackUpdatedAt: payload.exportedAt,
    );
    final parsedTombstones = [
      for (final t in payload.tombstones)
        db.SyncTombstonesCompanion.insert(
          entityType: t.entityType,
          entityId: t.entityId,
          deletedAt: t.deletedAt.toUtc(),
        ),
    ];

    final remoteSettings = AppSettings.fromJson(
      Map<String, dynamic>.from(payload.syncedSettings),
    );

    Future<void> runApply() async {
      await _replaceAllTables(parsed, tombstones: parsedTombstones);
      await _database.ensureMinimalDefaults();
      await _settingsRepository.saveSyncedSettingsOnly(
        remoteSettings,
        payload.syncedSettingsUpdatedAt,
      );

      // Apply synced MyDay prefs
      final myDayMap = payload.myDayPrefs;
      final activeId = myDayMap['activeProfileId'] as String?;
      final isPaused = myDayMap['isPaused'] as bool? ?? false;
      final lastResetDate = myDayMap['lastResetDate'] as String?;
      if (activeId != null) {
        await _prefs.setString('hb.myday.activeProfileId', activeId);
      } else {
        await _prefs.remove('hb.myday.activeProfileId');
      }
      await _prefs.setBool('hb.myday.isPaused', isPaused);
      if (lastResetDate != null) {
        await _prefs.setString('hb.myday.lastResetDate', lastResetDate);
      } else {
        await _prefs.remove('hb.myday.lastResetDate');
      }
      await (_myDayRepository?.setMyDayPrefsUpdatedAt(
            payload.myDayPrefsUpdatedAt,
          ) ??
          _prefs.setInt(
            'hb.sync.myDayPrefsUpdatedAt',
            payload.myDayPrefsUpdatedAt.toUtc().millisecondsSinceEpoch,
          ));

      // Apply synced Pomodoro config & live timer state (preserving local DND).
      final pomoMap = payload.pomodoroPrefs;
      final timerMap = payload.pomodoroTimerState;
      if (pomoMap.isNotEmpty || timerMap.isNotEmpty) {
        final localSettings = _settingsRepository.load();
        final currentPomo = _pomodoroRepository.loadState(
          fallbackDnd: localSettings.autoDnd,
        );
        var nextPomo = currentPomo;

        if (pomoMap.isNotEmpty) {
          final nextFocus =
              ((pomoMap['focusMinutes'] as num?)?.toInt() ??
                      nextPomo.focusMinutes)
                  .clamp(1, 120);
          final nextShort =
              ((pomoMap['shortBreakMinutes'] as num?)?.toInt() ??
                      nextPomo.shortBreakMinutes)
                  .clamp(1, 60);
          final nextLong =
              ((pomoMap['longBreakMinutes'] as num?)?.toInt() ??
                      nextPomo.longBreakMinutes)
                  .clamp(1, 90);
          final nextTotal =
              (pomoMap['totalSessions'] as num?)?.toInt() ??
              nextPomo.totalSessions;
          final nextChime =
              pomoMap['chimeEnabled'] as bool? ?? nextPomo.chimeEnabled;

          final wasIdleAtFullDuration =
              timerMap.isEmpty &&
              !nextPomo.isRunning &&
              nextPomo.remainingSeconds == nextPomo.totalSeconds;

          nextPomo = nextPomo.copyWith(
            focusMinutes: nextFocus,
            shortBreakMinutes: nextShort,
            longBreakMinutes: nextLong,
            totalSessions: nextTotal,
            chimeEnabled: nextChime,
          );
          if (wasIdleAtFullDuration) {
            nextPomo = nextPomo.copyWith(
              remainingSeconds: nextPomo.minutesForMode(nextPomo.mode) * 60,
            );
          }
          await _pomodoroRepository.setPomodoroPrefsUpdatedAt(
            payload.pomodoroPrefsUpdatedAt,
          );
        }

        if (timerMap.isNotEmpty) {
          final modeName = timerMap['mode'] as String?;
          final parsedMode = PomodoroMode.values.firstWhere(
            (m) => m.name == modeName,
            orElse: () => nextPomo.mode,
          );
          final nextSessionIndex =
              ((timerMap['sessionIndex'] as num?)?.toInt() ??
                      nextPomo.sessionIndex)
                  .clamp(1, 4);
          final nextHasCompleted =
              timerMap['hasCompletedSession'] as bool? ?? false;
          final rawLinkedTaskId = timerMap['linkedTaskId'] as String?;
          final nextLinkedTaskId =
              (rawLinkedTaskId != null && rawLinkedTaskId.isNotEmpty)
              ? rawLinkedTaskId
              : null;
          final nextLinkedTaskTitle =
              (timerMap['linkedTaskTitle'] as String?) ??
              nextPomo.linkedTaskTitle;
          final nextLinkedTaskSubtitle =
              (timerMap['linkedTaskSubtitle'] as String?) ??
              nextPomo.linkedTaskSubtitle;
          final nextLinkedTaskBadge =
              (timerMap['linkedTaskBadge'] as String?) ??
              nextPomo.linkedTaskBadge;
          final typeName = timerMap['linkedTaskType'] as String?;
          final nextLinkedTaskType = PomodoroFocusTargetType.values.firstWhere(
            (t) => t.name == typeName,
            orElse: () => nextPomo.linkedTaskType,
          );

          final remoteTargetEndMs =
              (timerMap['targetEndTimeMs'] as num?)?.toInt();
          final remoteTargetEnd = remoteTargetEndMs != null
              ? DateTime.fromMillisecondsSinceEpoch(remoteTargetEndMs)
              : null;
          final remoteIsRunning =
              (timerMap['isRunning'] as bool? ?? false) &&
              remoteTargetEnd != null;

          final basePomo = nextPomo.copyWith(
            mode: parsedMode,
            sessionIndex: nextSessionIndex,
            dndEnabled: currentPomo.dndEnabled,
            linkedTaskId: nextLinkedTaskId,
            clearLinkedTaskId: nextLinkedTaskId == null,
            linkedTaskTitle: nextLinkedTaskTitle,
            linkedTaskSubtitle: nextLinkedTaskSubtitle,
            linkedTaskBadge: nextLinkedTaskBadge,
            linkedTaskType: nextLinkedTaskType,
          );
          final modeTotalSeconds = basePomo.minutesForMode(parsedMode) * 60;

          if (remoteIsRunning) {
            final computedRemaining = remoteTargetEnd
                .difference(_nowProvider())
                .inSeconds
                .clamp(0, modeTotalSeconds);
            nextPomo = basePomo.copyWith(
              isRunning: true,
              hasCompletedSession: false,
              remainingSeconds: computedRemaining,
              targetEndTime: remoteTargetEnd,
            );
          } else {
            final nextRemaining =
                ((timerMap['remainingSeconds'] as num?)?.toInt() ??
                        modeTotalSeconds)
                    .clamp(0, 120 * 60);
            nextPomo = basePomo.copyWith(
              isRunning: false,
              hasCompletedSession: nextHasCompleted,
              remainingSeconds: nextRemaining,
              clearTargetEndTime: true,
            );
          }

          await _pomodoroRepository.setPomodoroTimerStateUpdatedAt(
            payload.pomodoroTimerStateUpdatedAt,
          );
        }

        await _pomodoroRepository.saveState(nextPomo, markSynced: false);
      }
    }

    final tracker = _changeTracker;
    if (tracker != null) {
      await tracker.runSuppressed(runApply);
    } else {
      await runApply();
    }
  }

  Future<void> importBackupJson(String rawJson) async {
    final normalizedJson = rawJson.startsWith('\uFEFF')
        ? rawJson.substring(1)
        : rawJson;
    final Object? decoded;
    try {
      decoded = jsonDecode(normalizedJson);
    } catch (_) {
      throw const FormatException('Invalid JSON format.');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object.');
    }
    if (decoded['app'] != 'HomeBase') {
      throw const FormatException('This file is not a HomeBase backup.');
    }
    final version = decoded['schemaVersion'];
    if (version is! int ||
        (version != currentSchemaVersion &&
            version != SyncPayload.currentSchemaVersion)) {
      throw const FormatException('Unsupported backup schema version.');
    }

    final settingsMap = decoded['settings'];
    final myDayMap = decoded['myDayState'];
    final pomoMap = decoded['pomodoroState'];
    final dataMap = decoded['data'];
    if (dataMap is! Map<String, dynamic>) {
      throw const FormatException('Backup is missing the data section.');
    }

    final importTimeUtc = _nowProvider().toUtc();
    final parsedSettings = settingsMap is Map<String, dynamic>
        ? AppSettings.fromJson(settingsMap)
        : const AppSettings();
    final parsed = _parseTableCompanions(
      dataMap,
      fallbackUpdatedAt: importTimeUtc,
    );
    final parsedPomoState = _parsePomodoroState(
      pomoMap is Map<String, dynamic> ? pomoMap : null,
      fallbackDnd: parsedSettings.autoDnd,
    );

    await _replaceAllTables(parsed);
    await _database.ensureMinimalDefaults();
    await _settingsRepository.save(parsedSettings);
    await _settingsRepository.setSyncedSettingsUpdatedAt(importTimeUtc);
    await _pomodoroRepository.saveState(parsedPomoState);
    await _pomodoroRepository.setPomodoroPrefsUpdatedAt(importTimeUtc);
    await _pomodoroRepository.setPomodoroTimerStateUpdatedAt(importTimeUtc);

    if (myDayMap is Map<String, dynamic>) {
      final activeId = myDayMap['activeProfileId'] as String?;
      final isPaused = myDayMap['isPaused'] as bool? ?? false;
      final lastResetDate = myDayMap['lastResetDate'] as String?;
      if (activeId != null) {
        await _prefs.setString('hb.myday.activeProfileId', activeId);
      } else {
        await _prefs.remove('hb.myday.activeProfileId');
      }
      await _prefs.setBool('hb.myday.isPaused', isPaused);
      if (lastResetDate != null) {
        await _prefs.setString('hb.myday.lastResetDate', lastResetDate);
      } else {
        await _prefs.remove('hb.myday.lastResetDate');
      }
      await (_myDayRepository?.setMyDayPrefsUpdatedAt(importTimeUtc) ??
          _prefs.setInt(
            'hb.sync.myDayPrefsUpdatedAt',
            importTimeUtc.millisecondsSinceEpoch,
          ));
    }
    _changeTracker?.markDirty(at: importTimeUtc);
  }

  Future<Map<String, List<Map<String, Object?>>>> _readAllTablesMap({
    required bool includeUpdatedAt,
  }) async {
    final profiles = await _database.select(_database.routineProfiles).get();
    final blocks = await _database.select(_database.routineBlocks).get();
    final todos = await _database.select(_database.todos).get();
    final pomoSessions = await _database.select(_database.pomodoroSessions).get();
    final accounts = await _database.select(_database.accounts).get();
    final budgets = await _database.select(_database.budgets).get();
    final categories = await _database.select(_database.expenseCategories).get();
    final transactions =
        await _database.select(_database.expenseTransactions).get();
    final splits = await _database.select(_database.workoutSplits).get();
    final exercises = await _database.select(_database.workoutExercises).get();
    final workoutLogs =
        await _database.select(_database.completedWorkoutLogs).get();

    Map<String, Object?> withUpdated(
      Map<String, Object?> map,
      DateTime updatedAt,
    ) {
      if (includeUpdatedAt) {
        map['updatedAt'] = updatedAt.toUtc().toIso8601String();
      }
      return map;
    }

    return <String, List<Map<String, Object?>>>{
      SyncEntityTypes.routineProfiles: [
        for (final p in profiles)
          withUpdated(
            {'id': p.id, 'name': p.name, 'sortOrder': p.sortOrder},
            p.updatedAt,
          ),
      ],
      SyncEntityTypes.routineBlocks: [
        for (final b in blocks)
          withUpdated(
            {
              'id': b.id,
              'profileId': b.profileId,
              'minutesSinceMidnight': b.minutesSinceMidnight,
              'title': b.title,
              'subtitle': b.subtitle,
              'durationMinutes': b.durationMinutes,
              'isCompleted': b.isCompleted,
              'isUpNext': b.isUpNext,
            },
            b.updatedAt,
          ),
      ],
      SyncEntityTypes.todos: [
        for (final t in todos)
          withUpdated(
            {
              'id': t.id,
              'title': t.title,
              'isCompleted': t.isCompleted,
              'reminderAt': t.reminderAt?.toIso8601String(),
              'sortOrder': t.sortOrder,
              'createdAt': t.createdAt.toIso8601String(),
            },
            t.updatedAt,
          ),
      ],
      SyncEntityTypes.pomodoroSessions: [
        for (final s in pomoSessions)
          withUpdated(
            {
              'id': s.id,
              'mode': s.mode,
              'durationSeconds': s.durationSeconds,
              'completedAt': s.completedAt.toIso8601String(),
              'linkedTaskTitle': s.linkedTaskTitle,
              'linkedTaskType': s.linkedTaskType,
            },
            s.updatedAt,
          ),
      ],
      SyncEntityTypes.accounts: [
        for (final a in accounts)
          withUpdated(
            {
              'id': a.id,
              'name': a.name,
              'balance': a.balance,
              'sortOrder': a.sortOrder,
            },
            a.updatedAt,
          ),
      ],
      SyncEntityTypes.budgets: [
        for (final b in budgets)
          withUpdated(
            {
              'id': b.id,
              'name': b.name,
              'limitAmount': b.limitAmount,
              'categoryFilter': b.categoryFilter,
              'sortOrder': b.sortOrder,
            },
            b.updatedAt,
          ),
      ],
      SyncEntityTypes.expenseCategories: [
        for (final c in categories)
          withUpdated(
            {
              'id': c.id,
              'name': c.name,
              'isIncome': c.isIncome,
              'sortOrder': c.sortOrder,
            },
            c.updatedAt,
          ),
      ],
      SyncEntityTypes.expenseTransactions: [
        for (final tx in transactions)
          withUpdated(
            {
              'id': tx.id,
              'title': tx.title,
              'category': tx.category,
              'accountId': tx.accountId,
              'accountName': tx.accountName,
              'toAccountId': tx.toAccountId,
              'toAccountName': tx.toAccountName,
              'amount': tx.amount,
              'type': tx.type,
              'iconKey': tx.iconKey,
              'createdAt': tx.createdAt.toIso8601String(),
            },
            tx.updatedAt,
          ),
      ],
      SyncEntityTypes.workoutSplits: [
        for (final s in splits)
          withUpdated(
            {
              'id': s.id,
              'name': s.name,
              'durationMinutes': s.durationMinutes,
              'scheduledWeekdaysJson': s.scheduledWeekdaysJson,
              'sortOrder': s.sortOrder,
            },
            s.updatedAt,
          ),
      ],
      SyncEntityTypes.workoutExercises: [
        for (final e in exercises)
          withUpdated(
            {
              'id': e.id,
              'splitId': e.splitId,
              'name': e.name,
              'target': e.target,
              'targetType': e.targetType,
              'sortOrder': e.sortOrder,
            },
            e.updatedAt,
          ),
      ],
      SyncEntityTypes.completedWorkoutLogs: [
        for (final l in workoutLogs)
          withUpdated(
            {
              'id': l.id,
              'splitId': l.splitId,
              'splitName': l.splitName,
              'exerciseName': l.exerciseName,
              'target': l.target,
              'elapsedSeconds': l.elapsedSeconds,
              'completedAt': l.completedAt.toIso8601String(),
              'completedSets': l.completedSets,
              'totalSets': l.totalSets,
              'totalReps': l.totalReps,
              'setLogsJson': l.setLogsJson,
            },
            l.updatedAt,
          ),
      ],
    };
  }

  _ParsedTables _parseTableCompanions(
    Map<String, dynamic> dataMap, {
    required DateTime fallbackUpdatedAt,
  }) {
    DateTime parseRowUpdatedAt(Map<String, dynamic> m) {
      final raw = m['updatedAt'] as String?;
      if (raw != null && raw.isNotEmpty) {
        return DateTime.tryParse(raw)?.toUtc() ?? fallbackUpdatedAt.toUtc();
      }
      return fallbackUpdatedAt.toUtc();
    }

    final parsedProfiles = _parseList(dataMap['routineProfiles'], (m) {
      return db.RoutineProfilesCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        sortOrder: _optInt(m, 'sortOrder', 0),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedBlocks = _parseList(dataMap['routineBlocks'], (m) {
      return db.RoutineBlocksCompanion.insert(
        id: _reqString(m, 'id'),
        profileId: _reqString(m, 'profileId'),
        minutesSinceMidnight: _reqInt(m, 'minutesSinceMidnight'),
        title: _reqString(m, 'title'),
        subtitle: _optString(m, 'subtitle', ''),
        durationMinutes: _optInt(m, 'durationMinutes', 30),
        isCompleted: Value(_optBool(m, 'isCompleted', false)),
        isUpNext: Value(_optBool(m, 'isUpNext', false)),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedTodos = _parseList(dataMap['todos'], (m) {
      final reminderRaw = m['reminderAt'] as String?;
      final createdRaw = m['createdAt'] as String?;
      return db.TodosCompanion.insert(
        id: _reqString(m, 'id'),
        title: _reqString(m, 'title'),
        isCompleted: Value(_optBool(m, 'isCompleted', false)),
        reminderAt: Value(
          reminderRaw != null ? DateTime.parse(reminderRaw) : null,
        ),
        sortOrder: _optInt(m, 'sortOrder', 0),
        createdAt: createdRaw != null
            ? DateTime.parse(createdRaw)
            : fallbackUpdatedAt,
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedPomoSessions = _parseList(dataMap['pomodoroSessions'], (m) {
      return db.PomodoroSessionsCompanion.insert(
        id: _reqString(m, 'id'),
        mode: _reqString(m, 'mode'),
        durationSeconds: _reqInt(m, 'durationSeconds'),
        completedAt: DateTime.parse(_reqString(m, 'completedAt')),
        linkedTaskTitle: _optString(m, 'linkedTaskTitle', 'Free Focus'),
        linkedTaskType: _optString(m, 'linkedTaskType', 'todo'),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedAccounts = _parseList(dataMap['accounts'], (m) {
      return db.AccountsCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        balance: _reqDouble(m, 'balance'),
        sortOrder: _optInt(m, 'sortOrder', 0),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedBudgets = _parseList(dataMap['budgets'], (m) {
      return db.BudgetsCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        limitAmount: _reqDouble(m, 'limitAmount'),
        categoryFilter: Value(_parseBudgetCategoryFilter(m)),
        sortOrder: _optInt(m, 'sortOrder', 0),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedCategories = _parseList(dataMap['expenseCategories'], (m) {
      return db.ExpenseCategoriesCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        isIncome: _optBool(m, 'isIncome', false),
        sortOrder: _optInt(m, 'sortOrder', 0),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedTransactions = _parseList(dataMap['expenseTransactions'], (m) {
      return db.ExpenseTransactionsCompanion.insert(
        id: _reqString(m, 'id'),
        title: _reqString(m, 'title'),
        category: _reqString(m, 'category'),
        accountId: Value(m['accountId'] as String?),
        accountName: _reqString(m, 'accountName'),
        toAccountId: Value(m['toAccountId'] as String?),
        toAccountName: Value(m['toAccountName'] as String?),
        amount: _reqDouble(m, 'amount'),
        type: _reqString(m, 'type'),
        iconKey: _optString(m, 'iconKey', 'receipt_long'),
        createdAt: DateTime.parse(_reqString(m, 'createdAt')),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedSplits = _parseList(dataMap['workoutSplits'], (m) {
      return db.WorkoutSplitsCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        durationMinutes: Value(_optInt(m, 'durationMinutes', 0)),
        scheduledWeekdaysJson: _optString(m, 'scheduledWeekdaysJson', '[]'),
        sortOrder: _optInt(m, 'sortOrder', 0),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedExercises = _parseList(dataMap['workoutExercises'], (m) {
      return db.WorkoutExercisesCompanion.insert(
        id: _reqString(m, 'id'),
        splitId: _reqString(m, 'splitId'),
        name: _reqString(m, 'name'),
        target: _reqString(m, 'target'),
        targetType: _optString(m, 'targetType', 'reps'),
        sortOrder: _optInt(m, 'sortOrder', 0),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    final parsedWorkoutLogs = _parseList(dataMap['completedWorkoutLogs'], (m) {
      return db.CompletedWorkoutLogsCompanion.insert(
        id: _reqString(m, 'id'),
        splitId: Value(m['splitId'] as String?),
        splitName: _reqString(m, 'splitName'),
        exerciseName: _reqString(m, 'exerciseName'),
        target: _reqString(m, 'target'),
        elapsedSeconds: _optInt(m, 'elapsedSeconds', 0),
        completedAt: DateTime.parse(_reqString(m, 'completedAt')),
        completedSets: Value((m['completedSets'] as num?)?.toInt()),
        totalSets: Value((m['totalSets'] as num?)?.toInt()),
        totalReps: Value((m['totalReps'] as num?)?.toInt()),
        setLogsJson: Value(m['setLogsJson'] as String?),
        updatedAt: Value(parseRowUpdatedAt(m)),
      );
    });

    return _ParsedTables(
      profiles: parsedProfiles,
      blocks: parsedBlocks,
      todos: parsedTodos,
      pomoSessions: parsedPomoSessions,
      accounts: parsedAccounts,
      budgets: parsedBudgets,
      categories: parsedCategories,
      transactions: parsedTransactions,
      splits: parsedSplits,
      exercises: parsedExercises,
      workoutLogs: parsedWorkoutLogs,
    );
  }

  Future<void> _replaceAllTables(
    _ParsedTables parsed, {
    List<db.SyncTombstonesCompanion> tombstones = const [],
  }) async {
    await _database.transaction(() async {
      await _database.delete(_database.routineBlocks).go();
      await _database.delete(_database.routineProfiles).go();
      await _database.delete(_database.todos).go();
      await _database.delete(_database.pomodoroSessions).go();
      await _database.delete(_database.expenseTransactions).go();
      await _database.delete(_database.budgets).go();
      await _database.delete(_database.accounts).go();
      await _database.delete(_database.expenseCategories).go();
      await _database.delete(_database.completedWorkoutLogs).go();
      await _database.delete(_database.workoutExercises).go();
      await _database.delete(_database.workoutSplits).go();
      await _database.delete(_database.syncTombstones).go();

      for (final row in parsed.profiles) {
        await _database.into(_database.routineProfiles).insert(row);
      }
      for (final row in parsed.blocks) {
        await _database.into(_database.routineBlocks).insert(row);
      }
      for (final row in parsed.todos) {
        await _database.into(_database.todos).insert(row);
      }
      for (final row in parsed.pomoSessions) {
        await _database.into(_database.pomodoroSessions).insert(row);
      }
      for (final row in parsed.accounts) {
        await _database.into(_database.accounts).insert(row);
      }
      for (final row in parsed.budgets) {
        await _database.into(_database.budgets).insert(row);
      }
      for (final row in parsed.categories) {
        await _database.into(_database.expenseCategories).insert(row);
      }
      for (final row in parsed.transactions) {
        await _database.into(_database.expenseTransactions).insert(row);
      }
      for (final row in parsed.splits) {
        await _database.into(_database.workoutSplits).insert(row);
      }
      for (final row in parsed.exercises) {
        await _database.into(_database.workoutExercises).insert(row);
      }
      for (final row in parsed.workoutLogs) {
        await _database.into(_database.completedWorkoutLogs).insert(row);
      }
      for (final t in tombstones) {
        await _database.into(_database.syncTombstones).insert(t);
      }
    });
  }

  PomodoroState _parsePomodoroState(
    Map<String, dynamic>? map, {
    required bool fallbackDnd,
  }) {
    if (map == null) {
      return PomodoroState(dndEnabled: fallbackDnd);
    }
    final modeName = map['mode'] as String?;
    final mode = PomodoroMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => PomodoroMode.focus,
    );
    final focusMinutes = ((map['focusMinutes'] as num?)?.toInt() ?? 25).clamp(
      1,
      120,
    );
    final shortMinutes =
        ((map['shortBreakMinutes'] as num?)?.toInt() ?? 5).clamp(1, 60);
    final longMinutes = ((map['longBreakMinutes'] as num?)?.toInt() ?? 15)
        .clamp(1, 90);
    final defaultRemaining = switch (mode) {
      PomodoroMode.focus => focusMinutes * 60,
      PomodoroMode.shortBreak => shortMinutes * 60,
      PomodoroMode.longBreak => longMinutes * 60,
    };
    final typeName = map['linkedTaskType'] as String?;
    final linkedType = PomodoroFocusTargetType.values.firstWhere(
      (t) => t.name == typeName,
      orElse: () => PomodoroFocusTargetType.todo,
    );

    return PomodoroState(
      mode: mode,
      focusMinutes: focusMinutes,
      shortBreakMinutes: shortMinutes,
      longBreakMinutes: longMinutes,
      remainingSeconds:
          ((map['remainingSeconds'] as num?)?.toInt() ?? defaultRemaining)
              .clamp(0, 120 * 60),
      isRunning: false,
      hasCompletedSession: false,
      sessionIndex: ((map['sessionIndex'] as num?)?.toInt() ?? 1).clamp(1, 4),
      totalSessions: (map['totalSessions'] as num?)?.toInt() ?? 4,
      dndEnabled: map['dndEnabled'] as bool? ?? fallbackDnd,
      chimeEnabled: map['chimeEnabled'] as bool? ?? true,
      linkedTaskId: map['linkedTaskId'] as String?,
      linkedTaskTitle: (map['linkedTaskTitle'] as String?) ?? 'Free Focus',
      linkedTaskSubtitle:
          (map['linkedTaskSubtitle'] as String?) ??
          'Tap to pick a routine or to-do',
      linkedTaskBadge: (map['linkedTaskBadge'] as String?) ?? '0/4',
      linkedTaskType: linkedType,
    );
  }

  String? _parseBudgetCategoryFilter(Map<String, dynamic> m) {
    final rawFilter = m['categoryFilter'];
    if (rawFilter is String) {
      return ExpenseRepository.encodeCategoryFilter(
        ExpenseRepository.decodeCategoryFilter(rawFilter),
      );
    }
    if (rawFilter is List) {
      return ExpenseRepository.encodeCategoryFilter([
        for (final item in rawFilter)
          if (item is String) item,
      ]);
    }
    final rawCategories = m['categories'];
    if (rawCategories is List) {
      return ExpenseRepository.encodeCategoryFilter([
        for (final item in rawCategories)
          if (item is String) item,
      ]);
    }
    return null;
  }

  List<T> _parseList<T>(
    Object? raw,
    T Function(Map<String, dynamic> map) mapper,
  ) {
    if (raw == null) return const [];
    if (raw is! List<dynamic>) {
      throw const FormatException('Backup table section must be a list.');
    }
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>)
          mapper(item)
        else
          throw const FormatException('Backup table entry must be an object.'),
    ];
  }

  String _reqString(Map<String, dynamic> m, String key) {
    final val = m[key];
    if (val is String && val.isNotEmpty) return val;
    throw FormatException('Missing required text field "$key".');
  }

  String _optString(Map<String, dynamic> m, String key, String fallback) {
    final val = m[key];
    return val is String ? val : fallback;
  }

  int _reqInt(Map<String, dynamic> m, String key) {
    final val = m[key];
    if (val is num) return val.toInt();
    throw FormatException('Missing required integer field "$key".');
  }

  int _optInt(Map<String, dynamic> m, String key, int fallback) {
    final val = m[key];
    return val is num ? val.toInt() : fallback;
  }

  double _reqDouble(Map<String, dynamic> m, String key) {
    final val = m[key];
    if (val is num) return val.toDouble();
    throw FormatException('Missing required numeric field "$key".');
  }

  bool _optBool(Map<String, dynamic> m, String key, bool fallback) {
    final val = m[key];
    return val is bool ? val : fallback;
  }
}

class _ParsedTables {
  const _ParsedTables({
    required this.profiles,
    required this.blocks,
    required this.todos,
    required this.pomoSessions,
    required this.accounts,
    required this.budgets,
    required this.categories,
    required this.transactions,
    required this.splits,
    required this.exercises,
    required this.workoutLogs,
  });

  final List<db.RoutineProfilesCompanion> profiles;
  final List<db.RoutineBlocksCompanion> blocks;
  final List<db.TodosCompanion> todos;
  final List<db.PomodoroSessionsCompanion> pomoSessions;
  final List<db.AccountsCompanion> accounts;
  final List<db.BudgetsCompanion> budgets;
  final List<db.ExpenseCategoriesCompanion> categories;
  final List<db.ExpenseTransactionsCompanion> transactions;
  final List<db.WorkoutSplitsCompanion> splits;
  final List<db.WorkoutExercisesCompanion> exercises;
  final List<db.CompletedWorkoutLogsCompanion> workoutLogs;
}
