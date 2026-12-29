import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class RoutineProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class RoutineBlocks extends Table {
  TextColumn get id => text()();
  TextColumn get profileId => text().customConstraint(
    'NOT NULL REFERENCES routine_profiles(id) ON DELETE CASCADE',
  )();
  IntColumn get minutesSinceMidnight => integer()();
  TextColumn get title => text()();
  TextColumn get subtitle => text()();
  IntColumn get durationMinutes => integer()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  BoolColumn get isUpNext => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Todos extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get reminderAt => dateTime().nullable()();
  IntColumn get sortOrder => integer()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PomodoroSessions extends Table {
  TextColumn get id => text()();
  TextColumn get mode => text()();
  IntColumn get durationSeconds => integer()();
  DateTimeColumn get completedAt => dateTime()();
  TextColumn get linkedTaskTitle => text()();
  TextColumn get linkedTaskType => text()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  RealColumn get balance => real()();
  IntColumn get sortOrder => integer()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Budgets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  RealColumn get limitAmount => real()();
  TextColumn get categoryFilter => text().nullable()();
  IntColumn get sortOrder => integer()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ExpenseCategories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isIncome => boolean()();
  IntColumn get sortOrder => integer()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ExpenseTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get category => text()();
  TextColumn get accountId => text().nullable().customConstraint(
    'REFERENCES accounts(id) ON DELETE SET NULL',
  )();
  TextColumn get accountName => text()();
  TextColumn get toAccountId => text().nullable().customConstraint(
    'REFERENCES accounts(id) ON DELETE SET NULL',
  )();
  TextColumn get toAccountName => text().nullable()();
  RealColumn get amount => real()();
  TextColumn get type => text()();
  TextColumn get iconKey => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class WorkoutSplits extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get durationMinutes => integer().withDefault(const Constant(0))();
  TextColumn get scheduledWeekdaysJson => text()();
  IntColumn get sortOrder => integer()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class WorkoutExercises extends Table {
  TextColumn get id => text()();
  TextColumn get splitId => text().customConstraint(
    'NOT NULL REFERENCES workout_splits(id) ON DELETE CASCADE',
  )();
  TextColumn get name => text()();
  TextColumn get target => text()();
  TextColumn get targetType => text()();
  IntColumn get sortOrder => integer()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CompletedWorkoutLogs extends Table {
  TextColumn get id => text()();
  TextColumn get splitId => text().nullable()();
  TextColumn get splitName => text()();
  TextColumn get exerciseName => text()();
  TextColumn get target => text()();
  IntColumn get elapsedSeconds => integer()();
  DateTimeColumn get completedAt => dateTime()();
  IntColumn get completedSets => integer().nullable()();
  IntColumn get totalSets => integer().nullable()();
  IntColumn get totalReps => integer().nullable()();
  TextColumn get setLogsJson => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(
    Constant(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SyncTombstones extends Table {
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  DateTimeColumn get deletedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {entityType, entityId};
}

@DriftDatabase(
  tables: [
    RoutineProfiles,
    RoutineBlocks,
    Todos,
    PomodoroSessions,
    Accounts,
    Budgets,
    ExpenseCategories,
    ExpenseTransactions,
    WorkoutSplits,
    WorkoutExercises,
    CompletedWorkoutLogs,
    SyncTombstones,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'homebase_db'));

  static const String defaultProfileId = 'default-profile';
  static const String defaultProfileName = 'My Routine';
  static final DateTime epochZero = DateTime.fromMillisecondsSinceEpoch(
    0,
    isUtc: true,
  );

  static const List<String> starterExpenseCategories = [
    'Groceries',
    'Dining',
    'Subscription',
    'Transport',
  ];

  static const List<String> starterIncomeCategories = [
    'Salary',
    'Freelance',
    'Gift',
    'Other',
  ];

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(syncTombstones);
        final migrationSeconds =
            DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
        const tableNames = [
          'routine_profiles',
          'routine_blocks',
          'todos',
          'pomodoro_sessions',
          'accounts',
          'budgets',
          'expense_categories',
          'expense_transactions',
          'workout_splits',
          'workout_exercises',
          'completed_workout_logs',
        ];
        for (final table in tableNames) {
          await customStatement(
            'ALTER TABLE $table ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
          );
          await customStatement(
            'UPDATE $table SET updated_at = $migrationSeconds',
          );
        }
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> recordTombstone(
    String entityType,
    String entityId,
    DateTime deletedAtUtc,
  ) async {
    await into(syncTombstones).insertOnConflictUpdate(
      SyncTombstonesCompanion.insert(
        entityType: entityType,
        entityId: entityId,
        deletedAt: deletedAtUtc.toUtc(),
      ),
    );
  }

  Future<void> clearTombstone(String entityType, String entityId) async {
    await (delete(syncTombstones)
          ..where(
            (t) =>
                t.entityType.equals(entityType) & t.entityId.equals(entityId),
          ))
        .go();
  }

  /// Inserts minimal blank-slate defaults when tables are empty.
  Future<void> ensureMinimalDefaults() async {
    await transaction(() async {
      final profileCount = await select(routineProfiles).get();
      if (profileCount.isEmpty) {
        await into(routineProfiles).insert(
          RoutineProfilesCompanion.insert(
            id: defaultProfileId,
            name: defaultProfileName,
            sortOrder: 0,
            updatedAt: Value(epochZero),
          ),
        );
      }

      final allCategories = await select(expenseCategories).get();
      final hasExpenseCat = allCategories.any((c) => !c.isIncome);
      final hasIncomeCat = allCategories.any((c) => c.isIncome);

      if (!hasExpenseCat) {
        for (int i = 0; i < starterExpenseCategories.length; i++) {
          final name = starterExpenseCategories[i];
          await into(expenseCategories).insert(
            ExpenseCategoriesCompanion.insert(
              id: 'cat-exp-${name.toLowerCase()}',
              name: name,
              isIncome: false,
              sortOrder: i,
              updatedAt: Value(epochZero),
            ),
            mode: InsertMode.insertOrIgnore,
          );
        }
      }

      if (!hasIncomeCat) {
        for (int i = 0; i < starterIncomeCategories.length; i++) {
          final name = starterIncomeCategories[i];
          await into(expenseCategories).insert(
            ExpenseCategoriesCompanion.insert(
              id: 'cat-inc-${name.toLowerCase()}',
              name: name,
              isIncome: true,
              sortOrder: i,
              updatedAt: Value(epochZero),
            ),
            mode: InsertMode.insertOrIgnore,
          );
        }
      }
    });
  }

  /// Wipes all tables in child-before-parent order and restores minimal defaults.
  Future<void> resetToBlankSlate() async {
    await transaction(() async {
      await delete(routineBlocks).go();
      await delete(routineProfiles).go();
      await delete(todos).go();
      await delete(pomodoroSessions).go();
      await delete(expenseTransactions).go();
      await delete(budgets).go();
      await delete(accounts).go();
      await delete(expenseCategories).go();
      await delete(completedWorkoutLogs).go();
      await delete(workoutExercises).go();
      await delete(workoutSplits).go();
      await delete(syncTombstones).go();
    });
    await ensureMinimalDefaults();
  }
}
