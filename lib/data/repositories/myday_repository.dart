import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/routine_models.dart';
import '../database/app_database.dart' as db;

class MyDaySnapshot {
  const MyDaySnapshot({
    required this.profiles,
    required this.todos,
    required this.activeProfileId,
    required this.isPaused,
    required this.lastResetDate,
  });

  final List<RoutineProfile> profiles;
  final List<TodoItem> todos;
  final String? activeProfileId;
  final bool isPaused;
  final String? lastResetDate;
}

class MyDayRepository {
  MyDayRepository(this._database, this._prefs);

  final db.AppDatabase _database;
  final SharedPreferences _prefs;

  static const String _kActiveProfileId = 'hb.myday.activeProfileId';
  static const String _kIsPaused = 'hb.myday.isPaused';
  static const String _kLastResetDate = 'hb.myday.lastResetDate';

  static String formatDayKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<bool> applyDailyRolloverIfNeeded(DateTime now) async {
    final todayKey = formatDayKey(now);
    final lastKey = _prefs.getString(_kLastResetDate);
    if (lastKey == todayKey) return false;

    if (lastKey != null) {
      await _database.update(_database.routineBlocks).write(
        const db.RoutineBlocksCompanion(isCompleted: Value(false)),
      );
    }
    await _prefs.setString(_kLastResetDate, todayKey);
    return lastKey != null;
  }

  Future<MyDaySnapshot> loadSnapshot({DateTime? now}) async {
    await _database.ensureMinimalDefaults();
    await applyDailyRolloverIfNeeded(now ?? DateTime.now());

    final profileRows = await (_database.select(_database.routineProfiles)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final blockRows = await (_database.select(_database.routineBlocks)
          ..orderBy([(t) => OrderingTerm.asc(t.minutesSinceMidnight)]))
        .get();
    final todoRows = await (_database.select(_database.todos)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();

    final blocksByProfile = <String, List<RoutineBlock>>{};
    for (final row in blockRows) {
      final list = blocksByProfile.putIfAbsent(row.profileId, () => []);
      list.add(
        RoutineBlock(
          id: row.id,
          time: TimeOfDay(
            hour: row.minutesSinceMidnight ~/ 60,
            minute: row.minutesSinceMidnight % 60,
          ),
          title: row.title,
          subtitle: row.subtitle,
          durationMinutes: row.durationMinutes,
          isCompleted: row.isCompleted,
          isUpNext: row.isUpNext,
        ),
      );
    }

    final profiles = [
      for (final p in profileRows)
        RoutineProfile(
          id: p.id,
          name: p.name,
          blocks: blocksByProfile[p.id] ?? const [],
        ),
    ];

    final todos = [
      for (final t in todoRows)
        TodoItem(
          id: t.id,
          title: t.title,
          isCompleted: t.isCompleted,
          reminder: t.reminderAt,
        ),
    ];

    return MyDaySnapshot(
      profiles: profiles,
      todos: todos,
      activeProfileId: _prefs.getString(_kActiveProfileId),
      isPaused: _prefs.getBool(_kIsPaused) ?? false,
      lastResetDate: _prefs.getString(_kLastResetDate),
    );
  }

  Future<void> saveActiveProfileState({
    required String profileId,
    required bool isPaused,
  }) async {
    await Future.wait([
      _prefs.setString(_kActiveProfileId, profileId),
      _prefs.setBool(_kIsPaused, isPaused),
    ]);
  }

  Future<void> saveLastResetDate(String dayKey) async {
    await _prefs.setString(_kLastResetDate, dayKey);
  }

  Future<void> insertProfile(RoutineProfile profile, int sortOrder) async {
    await _database.transaction(() async {
      await _database.into(_database.routineProfiles).insert(
        db.RoutineProfilesCompanion.insert(
          id: profile.id,
          name: profile.name,
          sortOrder: sortOrder,
        ),
        mode: InsertMode.insertOrReplace,
      );
      for (final block in profile.blocks) {
        await _database.into(_database.routineBlocks).insert(
          _blockCompanion(profile.id, block),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  Future<void> renameProfile({
    required String id,
    required String name,
  }) async {
    await (_database.update(_database.routineProfiles)
          ..where((t) => t.id.equals(id)))
        .write(db.RoutineProfilesCompanion(name: Value(name)));
  }

  Future<void> deleteProfile(String id) async {
    await (_database.delete(_database.routineProfiles)
          ..where((t) => t.id.equals(id)))
        .go();
  }

  Future<void> upsertBlock({
    required String profileId,
    required RoutineBlock block,
  }) async {
    await _database.into(_database.routineBlocks).insertOnConflictUpdate(
      _blockCompanion(profileId, block),
    );
  }

  Future<void> deleteBlock(String id) async {
    await (_database.delete(_database.routineBlocks)
          ..where((t) => t.id.equals(id)))
        .go();
  }

  Future<void> replaceBlocksForProfile({
    required String profileId,
    required List<RoutineBlock> blocks,
  }) async {
    await _database.transaction(() async {
      await (_database.delete(_database.routineBlocks)
            ..where((t) => t.profileId.equals(profileId)))
          .go();
      for (final block in blocks) {
        await _database.into(_database.routineBlocks).insert(
          _blockCompanion(profileId, block),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  Future<void> upsertTodo(
    TodoItem item, {
    required int sortOrder,
    DateTime? createdAt,
  }) async {
    final existing = await (_database.select(_database.todos)
          ..where((t) => t.id.equals(item.id)))
        .getSingleOrNull();
    await _database.into(_database.todos).insertOnConflictUpdate(
      db.TodosCompanion.insert(
        id: item.id,
        title: item.title,
        isCompleted: Value(item.isCompleted),
        reminderAt: Value(item.reminder),
        sortOrder: sortOrder,
        createdAt: existing?.createdAt ?? createdAt ?? DateTime.now(),
      ),
    );
  }

  Future<void> saveTodoOrder(List<TodoItem> todos) async {
    await _database.transaction(() async {
      for (int i = 0; i < todos.length; i++) {
        final item = todos[i];
        await (_database.update(_database.todos)
              ..where((t) => t.id.equals(item.id)))
            .write(db.TodosCompanion(sortOrder: Value(i)));
      }
    });
  }

  Future<void> deleteTodo(String id) async {
    await (_database.delete(_database.todos)..where((t) => t.id.equals(id)))
        .go();
  }

  Future<void> clearPrefs() async {
    await Future.wait([
      _prefs.remove(_kActiveProfileId),
      _prefs.remove(_kIsPaused),
      _prefs.remove(_kLastResetDate),
    ]);
  }

  db.RoutineBlocksCompanion _blockCompanion(
    String profileId,
    RoutineBlock block,
  ) {
    return db.RoutineBlocksCompanion.insert(
      id: block.id,
      profileId: profileId,
      minutesSinceMidnight: block.minutesSinceMidnight,
      title: block.title,
      subtitle: block.subtitle,
      durationMinutes: block.durationMinutes,
      isCompleted: Value(block.isCompleted),
      isUpNext: Value(block.isUpNext),
    );
  }
}
