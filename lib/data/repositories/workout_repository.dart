import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/models/workout_models.dart';
import '../database/app_database.dart' as db;
import '../services/sync_change_tracker.dart';
import '../services/sync_merge_engine.dart';

class WorkoutSnapshot {
  const WorkoutSnapshot({
    required this.splits,
    required this.completedToday,
    required this.completedThisWeek,
    required this.streakDays,
  });

  final List<WorkoutRoutine> splits;
  final List<CompletedWorkoutLog> completedToday;
  final int completedThisWeek;
  final int streakDays;
}

class WorkoutRepository {
  WorkoutRepository(
    this._database, {
    this._changeTracker,
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final db.AppDatabase _database;
  final SyncChangeTracker? _changeTracker;
  final DateTime Function() _nowProvider;

  DateTime _nowUtc() => _nowProvider().toUtc();

  static DateTime _dayOnly(DateTime d) {
    final local = d.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static ({
    List<CompletedWorkoutLog> completedToday,
    int completedThisWeek,
    int streakDays,
  }) computeStats(List<CompletedWorkoutLog> logs, DateTime now) {
    final today = _dayOnly(now);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final weekEnd = weekStart.add(const Duration(days: 7));

    final completedToday = <CompletedWorkoutLog>[];
    var completedThisWeek = 0;
    final activeDays = <DateTime>{};

    for (final log in logs) {
      final day = _dayOnly(log.completedAt);
      activeDays.add(day);
      if (day == today) {
        completedToday.add(log);
      }
      if (!day.isBefore(weekStart) && day.isBefore(weekEnd)) {
        completedThisWeek += 1;
      }
    }

    var streak = 0;
    DateTime? cursor;
    if (activeDays.contains(today)) {
      cursor = today;
    } else {
      final yesterday = today.subtract(const Duration(days: 1));
      if (activeDays.contains(yesterday)) {
        cursor = yesterday;
      }
    }
    while (cursor != null && activeDays.contains(cursor)) {
      streak += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    return (
      completedToday: completedToday,
      completedThisWeek: completedThisWeek,
      streakDays: streak,
    );
  }

  Future<WorkoutSnapshot> loadSnapshot({DateTime? now}) async {
    final current = now ?? _nowProvider();

    final splitRows = await (_database.select(_database.workoutSplits)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final exerciseRows = await (_database.select(_database.workoutExercises)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final logRows = await (_database.select(_database.completedWorkoutLogs)
          ..orderBy([(t) => OrderingTerm.desc(t.completedAt)]))
        .get();

    final exercisesBySplit = <String, List<WorkoutExercise>>{};
    for (final row in exerciseRows) {
      final list = exercisesBySplit.putIfAbsent(row.splitId, () => []);
      list.add(
        WorkoutExercise(
          id: row.id,
          name: row.name,
          target: row.target,
          targetType: WorkoutTargetType.values.firstWhere(
            (e) => e.name == row.targetType,
            orElse: () => WorkoutTargetType.reps,
          ),
        ),
      );
    }

    final splits = [
      for (final s in splitRows)
        WorkoutRoutine(
          id: s.id,
          name: s.name,
          durationMinutes: s.durationMinutes,
          scheduledWeekdays: _decodeWeekdays(s.scheduledWeekdaysJson),
          exercises: exercisesBySplit[s.id] ?? const [],
        ),
    ];

    final allLogs = [
      for (final l in logRows)
        CompletedWorkoutLog(
          id: l.id,
          splitId: l.splitId,
          splitName: l.splitName,
          exerciseName: l.exerciseName,
          target: l.target,
          elapsedSeconds: l.elapsedSeconds,
          completedAt: l.completedAt,
          completedSets: l.completedSets,
          totalSets: l.totalSets,
          totalReps: l.totalReps,
          setLogs: decodeSetLogs(l.setLogsJson),
        ),
    ];

    final stats = computeStats(allLogs, current);

    return WorkoutSnapshot(
      splits: splits,
      completedToday: stats.completedToday,
      completedThisWeek: stats.completedThisWeek,
      streakDays: stats.streakDays,
    );
  }

  Future<void> upsertSplit(WorkoutRoutine split, {required int sortOrder}) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      await _database.clearTombstone(SyncEntityTypes.workoutSplits, split.id);
      await _database.into(_database.workoutSplits).insertOnConflictUpdate(
        db.WorkoutSplitsCompanion.insert(
          id: split.id,
          name: split.name,
          durationMinutes: Value(split.durationMinutes),
          scheduledWeekdaysJson: jsonEncode(split.scheduledWeekdays),
          sortOrder: sortOrder,
          updatedAt: Value(nowUtc),
        ),
      );

      final existingExercises = await (_database.select(_database.workoutExercises)
            ..where((t) => t.splitId.equals(split.id)))
          .get();

      final incomingIds = <String>{};
      final assignedIds = <String>[];
      for (int i = 0; i < split.exercises.length; i++) {
        final ex = split.exercises[i];
        final id =
            ex.id ?? 'ex-${split.id}-$i-${nowUtc.microsecondsSinceEpoch}';
        incomingIds.add(id);
        assignedIds.add(id);
      }

      for (final old in existingExercises) {
        if (!incomingIds.contains(old.id)) {
          await _database.recordTombstone(
            SyncEntityTypes.workoutExercises,
            old.id,
            nowUtc,
          );
        }
      }

      await (_database.delete(_database.workoutExercises)
            ..where((t) => t.splitId.equals(split.id)))
          .go();

      for (int i = 0; i < split.exercises.length; i++) {
        final ex = split.exercises[i];
        final exId = assignedIds[i];
        await _database.clearTombstone(SyncEntityTypes.workoutExercises, exId);
        await _database.into(_database.workoutExercises).insert(
          db.WorkoutExercisesCompanion.insert(
            id: exId,
            splitId: split.id,
            name: ex.name,
            target: ex.target,
            targetType: ex.targetType.name,
            sortOrder: i,
            updatedAt: Value(nowUtc),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> deleteSplit(String splitId) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      final childExercises = await (_database.select(_database.workoutExercises)
            ..where((t) => t.splitId.equals(splitId)))
          .get();
      for (final ex in childExercises) {
        await _database.recordTombstone(
          SyncEntityTypes.workoutExercises,
          ex.id,
          nowUtc,
        );
      }
      await _database.recordTombstone(
        SyncEntityTypes.workoutSplits,
        splitId,
        nowUtc,
      );
      await (_database.delete(_database.workoutSplits)
            ..where((t) => t.id.equals(splitId)))
          .go();
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> insertCompletedLog(CompletedWorkoutLog log) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      await _database.clearTombstone(
        SyncEntityTypes.completedWorkoutLogs,
        log.id,
      );
      await _database.into(_database.completedWorkoutLogs).insert(
        _logCompanion(log, nowUtc),
        mode: InsertMode.insertOrReplace,
      );
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> updateCompletedLog(CompletedWorkoutLog log) async {
    final nowUtc = _nowUtc();
    await (_database.update(_database.completedWorkoutLogs)
          ..where((t) => t.id.equals(log.id)))
        .write(_logCompanion(log, nowUtc));
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> deleteCompletedLog(String logId) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      await _database.recordTombstone(
        SyncEntityTypes.completedWorkoutLogs,
        logId,
        nowUtc,
      );
      await (_database.delete(_database.completedWorkoutLogs)
            ..where((t) => t.id.equals(logId)))
          .go();
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  db.CompletedWorkoutLogsCompanion _logCompanion(
    CompletedWorkoutLog log,
    DateTime updatedAtUtc,
  ) {
    return db.CompletedWorkoutLogsCompanion.insert(
      id: log.id,
      splitId: Value(log.splitId),
      splitName: log.splitName,
      exerciseName: log.exerciseName,
      target: log.target,
      elapsedSeconds: log.elapsedSeconds,
      completedAt: log.completedAt,
      completedSets: Value(log.completedSets),
      totalSets: Value(log.totalSets),
      totalReps: Value(log.totalReps),
      setLogsJson: Value(encodeSetLogs(log.setLogs)),
      updatedAt: Value(updatedAtUtc),
    );
  }

  static List<int> _decodeWeekdays(String raw) {
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.whereType<int>().toList();
    } catch (_) {
      return const [];
    }
  }

  static String? encodeSetLogs(List<({int reps, bool done})>? setLogs) {
    if (setLogs == null) return null;
    return jsonEncode([
      for (final s in setLogs) {'reps': s.reps, 'done': s.done},
    ]);
  }

  static List<({int reps, bool done})>? decodeSetLogs(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return [
        for (final item in decoded)
          if (item is Map<String, dynamic>)
            (
              reps: (item['reps'] as num?)?.toInt() ?? 0,
              done: item['done'] as bool? ?? false,
            ),
      ];
    } catch (_) {
      return null;
    }
  }
}
