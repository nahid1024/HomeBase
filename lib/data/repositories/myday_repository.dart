import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/routine_models.dart';
import '../database/app_database.dart' as db;
import '../services/sync_change_tracker.dart';
import '../services/sync_merge_engine.dart';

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
  MyDayRepository(
    this._database,
    this._prefs, {
    this._changeTracker,
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final db.AppDatabase _database;
  final SharedPreferences _prefs;
  final SyncChangeTracker? _changeTracker;
  final DateTime Function() _nowProvider;

  static const String _kActiveProfileId = 'hb.myday.activeProfileId';
  static const String _kIsPaused = 'hb.myday.isPaused';
  static const String _kLastResetDate = 'hb.myday.lastResetDate';
  static const String _kMyDayPrefsUpdatedAt = 'hb.sync.myDayPrefsUpdatedAt';

  DateTime _nowUtc() => _nowProvider().toUtc();

  DateTime getMyDayPrefsUpdatedAt() {
    final ms = _prefs.getInt(_kMyDayPrefsUpdatedAt);
    if (ms == null) return db.AppDatabase.epochZero;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> setMyDayPrefsUpdatedAt(DateTime utc) async {
    await _prefs.setInt(
      _kMyDayPrefsUpdatedAt,
      utc.toUtc().millisecondsSinceEpoch,
    );
  }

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

    final nowUtc = now.toUtc();
    if (lastKey != null) {
      await _database.update(_database.routineBlocks).write(
        db.RoutineBlocksCompanion(
          isCompleted: const Value(false),
          updatedAt: Value(nowUtc),
        ),
      );
      await _prefs.setString(_kLastResetDate, todayKey);
      await setMyDayPrefsUpdatedAt(nowUtc);
      _changeTracker?.markDirty(at: nowUtc);
      return true;
    }
    await _prefs.setString(_kLastResetDate, todayKey);
    return false;
  }

  Future<MyDaySnapshot> loadSnapshot({DateTime? now}) async {
    await _database.ensureMinimalDefaults();
    await applyDailyRolloverIfNeeded(now ?? _nowProvider());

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
    final nowUtc = _nowUtc();
    await Future.wait([
      _prefs.setString(_kActiveProfileId, profileId),
      _prefs.setBool(_kIsPaused, isPaused),
      setMyDayPrefsUpdatedAt(nowUtc),
    ]);
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> saveLastResetDate(String dayKey) async {
    final nowUtc = _nowUtc();
    await Future.wait([
      _prefs.setString(_kLastResetDate, dayKey),
      setMyDayPrefsUpdatedAt(nowUtc),
    ]);
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> insertProfile(RoutineProfile profile, int sortOrder) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      await _database.clearTombstone(SyncEntityTypes.routineProfiles, profile.id);
      await _database.into(_database.routineProfiles).insert(
        db.RoutineProfilesCompanion.insert(
          id: profile.id,
          name: profile.name,
          sortOrder: sortOrder,
          updatedAt: Value(nowUtc),
        ),
        mode: InsertMode.insertOrReplace,
      );
      for (final block in profile.blocks) {
        await _database.clearTombstone(SyncEntityTypes.routineBlocks, block.id);
        await _database.into(_database.routineBlocks).insert(
          _blockCompanion(profile.id, block, nowUtc),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> renameProfile({
    required String id,
    required String name,
  }) async {
    final nowUtc = _nowUtc();
    await (_database.update(_database.routineProfiles)
          ..where((t) => t.id.equals(id)))
        .write(
          db.RoutineProfilesCompanion(
            name: Value(name),
            updatedAt: Value(nowUtc),
          ),
        );
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> deleteProfile(String id) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      final childBlocks = await (_database.select(_database.routineBlocks)
            ..where((t) => t.profileId.equals(id)))
          .get();
      for (final block in childBlocks) {
        await _database.recordTombstone(
          SyncEntityTypes.routineBlocks,
          block.id,
          nowUtc,
        );
      }
      await _database.recordTombstone(
        SyncEntityTypes.routineProfiles,
        id,
        nowUtc,
      );
      await (_database.delete(_database.routineProfiles)
            ..where((t) => t.id.equals(id)))
          .go();
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> upsertBlock({
    required String profileId,
    required RoutineBlock block,
  }) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      await _database.clearTombstone(SyncEntityTypes.routineBlocks, block.id);
      await _database.into(_database.routineBlocks).insertOnConflictUpdate(
        _blockCompanion(profileId, block, nowUtc),
      );
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> deleteBlock(String id) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      await _database.recordTombstone(
        SyncEntityTypes.routineBlocks,
        id,
        nowUtc,
      );
      await (_database.delete(_database.routineBlocks)
            ..where((t) => t.id.equals(id)))
          .go();
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> replaceBlocksForProfile({
    required String profileId,
    required List<RoutineBlock> blocks,
  }) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      final existing = await (_database.select(_database.routineBlocks)
            ..where((t) => t.profileId.equals(profileId)))
          .get();
      final incomingIds = {for (final b in blocks) b.id};
      for (final old in existing) {
        if (!incomingIds.contains(old.id)) {
          await _database.recordTombstone(
            SyncEntityTypes.routineBlocks,
            old.id,
            nowUtc,
          );
        }
      }
      await (_database.delete(_database.routineBlocks)
            ..where((t) => t.profileId.equals(profileId)))
          .go();
      for (final block in blocks) {
        await _database.clearTombstone(SyncEntityTypes.routineBlocks, block.id);
        await _database.into(_database.routineBlocks).insert(
          _blockCompanion(profileId, block, nowUtc),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> upsertTodo(
    TodoItem item, {
    required int sortOrder,
    DateTime? createdAt,
  }) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      await _database.clearTombstone(SyncEntityTypes.todos, item.id);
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
          createdAt: existing?.createdAt ?? createdAt ?? nowUtc,
          updatedAt: Value(nowUtc),
        ),
      );
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> saveTodoOrder(List<TodoItem> todos) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      for (int i = 0; i < todos.length; i++) {
        final item = todos[i];
        await (_database.update(_database.todos)
              ..where((t) => t.id.equals(item.id)))
            .write(
              db.TodosCompanion(
                sortOrder: Value(i),
                updatedAt: Value(nowUtc),
              ),
            );
      }
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> deleteTodo(String id) async {
    final nowUtc = _nowUtc();
    await _database.transaction(() async {
      await _database.recordTombstone(SyncEntityTypes.todos, id, nowUtc);
      await (_database.delete(_database.todos)..where((t) => t.id.equals(id)))
          .go();
    });
    _changeTracker?.markDirty(at: nowUtc);
  }

  Future<void> clearPrefs() async {
    await Future.wait([
      _prefs.remove(_kActiveProfileId),
      _prefs.remove(_kIsPaused),
      _prefs.remove(_kLastResetDate),
      _prefs.remove(_kMyDayPrefsUpdatedAt),
    ]);
  }

  db.RoutineBlocksCompanion _blockCompanion(
    String profileId,
    RoutineBlock block,
    DateTime updatedAtUtc,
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
      updatedAt: Value(updatedAtUtc),
    );
  }
}
