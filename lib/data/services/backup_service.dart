import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/models/pomodoro_models.dart';
import '../database/app_database.dart' as db;
import '../repositories/expense_repository.dart';
import '../repositories/pomodoro_repository.dart';
import '../repositories/settings_repository.dart';

class BackupService {
  BackupService({
    required this._database,
    required this._prefs,
    required this._settingsRepository,
    required this._pomodoroRepository,
  });

  final db.AppDatabase _database;
  final SharedPreferences _prefs;
  final SettingsRepository _settingsRepository;
  final PomodoroRepository _pomodoroRepository;

  static const int currentSchemaVersion = 1;

  Future<String> exportBackupJson() async {
    final settings = _settingsRepository.load();
    final pomodoroState = _pomodoroRepository.loadState(
      fallbackDnd: settings.autoDnd,
    );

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

    final payload = <String, Object?>{
      'app': 'HomeBase',
      'schemaVersion': currentSchemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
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
      'data': <String, Object?>{
        'routineProfiles': [
          for (final p in profiles)
            {'id': p.id, 'name': p.name, 'sortOrder': p.sortOrder},
        ],
        'routineBlocks': [
          for (final b in blocks)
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
        ],
        'todos': [
          for (final t in todos)
            {
              'id': t.id,
              'title': t.title,
              'isCompleted': t.isCompleted,
              'reminderAt': t.reminderAt?.toIso8601String(),
              'sortOrder': t.sortOrder,
              'createdAt': t.createdAt.toIso8601String(),
            },
        ],
        'pomodoroSessions': [
          for (final s in pomoSessions)
            {
              'id': s.id,
              'mode': s.mode,
              'durationSeconds': s.durationSeconds,
              'completedAt': s.completedAt.toIso8601String(),
              'linkedTaskTitle': s.linkedTaskTitle,
              'linkedTaskType': s.linkedTaskType,
            },
        ],
        'accounts': [
          for (final a in accounts)
            {
              'id': a.id,
              'name': a.name,
              'balance': a.balance,
              'sortOrder': a.sortOrder,
            },
        ],
        'budgets': [
          for (final b in budgets)
            {
              'id': b.id,
              'name': b.name,
              'limitAmount': b.limitAmount,
              'categoryFilter': b.categoryFilter,
              'sortOrder': b.sortOrder,
            },
        ],
        'expenseCategories': [
          for (final c in categories)
            {
              'id': c.id,
              'name': c.name,
              'isIncome': c.isIncome,
              'sortOrder': c.sortOrder,
            },
        ],
        'expenseTransactions': [
          for (final tx in transactions)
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
        ],
        'workoutSplits': [
          for (final s in splits)
            {
              'id': s.id,
              'name': s.name,
              'durationMinutes': s.durationMinutes,
              'scheduledWeekdaysJson': s.scheduledWeekdaysJson,
              'sortOrder': s.sortOrder,
            },
        ],
        'workoutExercises': [
          for (final e in exercises)
            {
              'id': e.id,
              'splitId': e.splitId,
              'name': e.name,
              'target': e.target,
              'targetType': e.targetType,
              'sortOrder': e.sortOrder,
            },
        ],
        'completedWorkoutLogs': [
          for (final l in workoutLogs)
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
        ],
      },
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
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
    if (version is! int || version != currentSchemaVersion) {
      throw const FormatException('Unsupported backup schema version.');
    }

    final settingsMap = decoded['settings'];
    final myDayMap = decoded['myDayState'];
    final pomoMap = decoded['pomodoroState'];
    final dataMap = decoded['data'];
    if (dataMap is! Map<String, dynamic>) {
      throw const FormatException('Backup is missing the data section.');
    }

    // Parse everything before mutating the database.
    final parsedSettings = settingsMap is Map<String, dynamic>
        ? AppSettings.fromJson(settingsMap)
        : const AppSettings();

    final parsedProfiles = _parseList(dataMap['routineProfiles'], (m) {
      return db.RoutineProfilesCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        sortOrder: _optInt(m, 'sortOrder', 0),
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
            : DateTime.now(),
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
      );
    });

    final parsedAccounts = _parseList(dataMap['accounts'], (m) {
      return db.AccountsCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        balance: _reqDouble(m, 'balance'),
        sortOrder: _optInt(m, 'sortOrder', 0),
      );
    });

    final parsedBudgets = _parseList(dataMap['budgets'], (m) {
      return db.BudgetsCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        limitAmount: _reqDouble(m, 'limitAmount'),
        categoryFilter: Value(_parseBudgetCategoryFilter(m)),
        sortOrder: _optInt(m, 'sortOrder', 0),
      );
    });

    final parsedCategories = _parseList(dataMap['expenseCategories'], (m) {
      return db.ExpenseCategoriesCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        isIncome: _optBool(m, 'isIncome', false),
        sortOrder: _optInt(m, 'sortOrder', 0),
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
      );
    });

    final parsedSplits = _parseList(dataMap['workoutSplits'], (m) {
      return db.WorkoutSplitsCompanion.insert(
        id: _reqString(m, 'id'),
        name: _reqString(m, 'name'),
        durationMinutes: Value(_optInt(m, 'durationMinutes', 0)),
        scheduledWeekdaysJson: _optString(m, 'scheduledWeekdaysJson', '[]'),
        sortOrder: _optInt(m, 'sortOrder', 0),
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
      );
    });

    final parsedPomoState = _parsePomodoroState(
      pomoMap is Map<String, dynamic> ? pomoMap : null,
      fallbackDnd: parsedSettings.autoDnd,
    );

    // Apply all DB writes atomically.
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

      for (final row in parsedProfiles) {
        await _database.into(_database.routineProfiles).insert(row);
      }
      for (final row in parsedBlocks) {
        await _database.into(_database.routineBlocks).insert(row);
      }
      for (final row in parsedTodos) {
        await _database.into(_database.todos).insert(row);
      }
      for (final row in parsedPomoSessions) {
        await _database.into(_database.pomodoroSessions).insert(row);
      }
      for (final row in parsedAccounts) {
        await _database.into(_database.accounts).insert(row);
      }
      for (final row in parsedBudgets) {
        await _database.into(_database.budgets).insert(row);
      }
      for (final row in parsedCategories) {
        await _database.into(_database.expenseCategories).insert(row);
      }
      for (final row in parsedTransactions) {
        await _database.into(_database.expenseTransactions).insert(row);
      }
      for (final row in parsedSplits) {
        await _database.into(_database.workoutSplits).insert(row);
      }
      for (final row in parsedExercises) {
        await _database.into(_database.workoutExercises).insert(row);
      }
      for (final row in parsedWorkoutLogs) {
        await _database.into(_database.completedWorkoutLogs).insert(row);
      }
    });

    await _database.ensureMinimalDefaults();
    await _settingsRepository.save(parsedSettings);
    await _pomodoroRepository.saveState(parsedPomoState);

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
    }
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
