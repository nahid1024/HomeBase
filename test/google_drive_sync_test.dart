import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:homebase/data/database/app_database.dart' as db;
import 'package:homebase/data/homebase_dependencies.dart';
import 'package:homebase/data/services/google_drive_auth_service.dart';
import 'package:homebase/data/services/google_drive_remote_store.dart';
import 'package:homebase/data/services/sync_merge_engine.dart';
import 'package:homebase/domain/models/app_settings.dart';
import 'package:homebase/domain/models/pomodoro_models.dart';
import 'package:homebase/ui/core/theme/app_themes.dart';
import 'package:homebase/ui/features/sync/google_drive_sync_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGoogleDriveAuthService implements GoogleDriveAuthService {
  _FakeGoogleDriveAuthService({
    this.throwConfigError = false,
  });

  final GoogleDriveAccount account = const GoogleDriveAccount(
    email: 'alex@example.com',
    displayName: 'Alex',
  );
  final bool throwConfigError;
  bool signedIn = false;
  int signInCalls = 0;
  int signOutCalls = 0;
  int lightweightCalls = 0;

  @override
  bool get isSupported => true;

  @override
  Future<GoogleDriveAccount?> attemptLightweightRestore() async {
    lightweightCalls += 1;
    return signedIn ? account : null;
  }

  @override
  Future<GoogleDriveAccount?> signIn() async {
    signInCalls += 1;
    if (throwConfigError) {
      throw const GoogleDriveConfigException('Missing OAuth Client ID');
    }
    signedIn = true;
    return account;
  }

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
    signedIn = false;
  }

  @override
  Future<String?> getAccessToken({bool interactive = false}) async {
    return signedIn ? 'fake-access-token' : null;
  }

  @override
  Future<void> clearAccessToken(String accessToken) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Drift v1 -> v2 migration', () {
    test('preserves existing v1 rows with updatedAt and creates sync_tombstones', () async {
      final executor = NativeDatabase.memory(
        setup: (rawDb) {
          rawDb.execute('''
            CREATE TABLE routine_profiles (
              id TEXT NOT NULL PRIMARY KEY,
              name TEXT NOT NULL,
              sort_order INTEGER NOT NULL
            );
            CREATE TABLE routine_blocks (
              id TEXT NOT NULL PRIMARY KEY,
              profile_id TEXT NOT NULL REFERENCES routine_profiles(id) ON DELETE CASCADE,
              minutes_since_midnight INTEGER NOT NULL,
              title TEXT NOT NULL,
              subtitle TEXT NOT NULL,
              duration_minutes INTEGER NOT NULL,
              is_completed INTEGER NOT NULL DEFAULT 0 CHECK (is_completed IN (0, 1)),
              is_up_next INTEGER NOT NULL DEFAULT 0 CHECK (is_up_next IN (0, 1))
            );
            CREATE TABLE todos (
              id TEXT NOT NULL PRIMARY KEY,
              title TEXT NOT NULL,
              is_completed INTEGER NOT NULL DEFAULT 0 CHECK (is_completed IN (0, 1)),
              reminder_at INTEGER NULL,
              sort_order INTEGER NOT NULL,
              created_at INTEGER NOT NULL
            );
            CREATE TABLE pomodoro_sessions (
              id TEXT NOT NULL PRIMARY KEY,
              mode TEXT NOT NULL,
              duration_seconds INTEGER NOT NULL,
              completed_at INTEGER NOT NULL,
              linked_task_title TEXT NOT NULL,
              linked_task_type TEXT NOT NULL
            );
            CREATE TABLE accounts (
              id TEXT NOT NULL PRIMARY KEY,
              name TEXT NOT NULL,
              balance REAL NOT NULL,
              sort_order INTEGER NOT NULL
            );
            CREATE TABLE budgets (
              id TEXT NOT NULL PRIMARY KEY,
              name TEXT NOT NULL,
              limit_amount REAL NOT NULL,
              category_filter TEXT NULL,
              sort_order INTEGER NOT NULL
            );
            CREATE TABLE expense_categories (
              id TEXT NOT NULL PRIMARY KEY,
              name TEXT NOT NULL,
              is_income INTEGER NOT NULL CHECK (is_income IN (0, 1)),
              sort_order INTEGER NOT NULL
            );
            CREATE TABLE expense_transactions (
              id TEXT NOT NULL PRIMARY KEY,
              title TEXT NOT NULL,
              category TEXT NOT NULL,
              account_id TEXT NULL REFERENCES accounts(id) ON DELETE SET NULL,
              account_name TEXT NOT NULL,
              to_account_id TEXT NULL REFERENCES accounts(id) ON DELETE SET NULL,
              to_account_name TEXT NULL,
              amount REAL NOT NULL,
              type TEXT NOT NULL,
              icon_key TEXT NOT NULL,
              created_at INTEGER NOT NULL
            );
            CREATE TABLE workout_splits (
              id TEXT NOT NULL PRIMARY KEY,
              name TEXT NOT NULL,
              duration_minutes INTEGER NOT NULL DEFAULT 0,
              scheduled_weekdays_json TEXT NOT NULL,
              sort_order INTEGER NOT NULL
            );
            CREATE TABLE workout_exercises (
              id TEXT NOT NULL PRIMARY KEY,
              split_id TEXT NOT NULL REFERENCES workout_splits(id) ON DELETE CASCADE,
              name TEXT NOT NULL,
              target TEXT NOT NULL,
              target_type TEXT NOT NULL,
              sort_order INTEGER NOT NULL
            );
            CREATE TABLE completed_workout_logs (
              id TEXT NOT NULL PRIMARY KEY,
              split_id TEXT NULL,
              split_name TEXT NOT NULL,
              exercise_name TEXT NOT NULL,
              target TEXT NOT NULL,
              elapsed_seconds INTEGER NOT NULL,
              completed_at INTEGER NOT NULL,
              completed_sets INTEGER NULL,
              total_sets INTEGER NULL,
              total_reps INTEGER NULL,
              set_logs_json TEXT NULL
            );
            INSERT INTO routine_profiles (id, name, sort_order) VALUES ('p-1', 'Workday', 0);
            INSERT INTO todos (id, title, is_completed, sort_order, created_at)
              VALUES ('t-1', 'Ship macOS sync', 0, 0, 1700000000);
            PRAGMA user_version = 1;
          ''');
        },
      );

      final database = db.AppDatabase(executor);
      addTearDown(database.close);

      final profiles = await database.select(database.routineProfiles).get();
      final todos = await database.select(database.todos).get();
      final tombstones = await database.select(database.syncTombstones).get();

      expect(profiles.map((p) => p.name), ['Workday']);
      expect(profiles.first.updatedAt.isAfter(db.AppDatabase.epochZero), isTrue);
      expect(todos.map((t) => t.title), ['Ship macOS sync']);
      expect(todos.first.updatedAt.isAfter(db.AppDatabase.epochZero), isTrue);
      expect(tombstones, isEmpty);
    });
  });

  group('SyncMergeEngine', () {
    SyncPayload makePayload({
      required String deviceId,
      DateTime? exportedAt,
      Map<String, Object?> syncedSettings = const {},
      DateTime? syncedSettingsUpdatedAt,
      Map<String, Object?> myDayPrefs = const {},
      DateTime? myDayPrefsUpdatedAt,
      Map<String, Object?> pomodoroPrefs = const {},
      DateTime? pomodoroPrefsUpdatedAt,
      Map<String, List<Map<String, Object?>>> tables = const {},
      List<SyncTombstoneRecord> tombstones = const [],
    }) {
      final epoch = db.AppDatabase.epochZero;
      return SyncPayload(
        exportedAt: exportedAt ?? DateTime.utc(2026, 12, 29, 10, 0, 0),
        deviceId: deviceId,
        syncedSettings: syncedSettings,
        syncedSettingsUpdatedAt: syncedSettingsUpdatedAt ?? epoch,
        myDayPrefs: myDayPrefs,
        myDayPrefsUpdatedAt: myDayPrefsUpdatedAt ?? epoch,
        pomodoroPrefs: pomodoroPrefs,
        pomodoroPrefsUpdatedAt: pomodoroPrefsUpdatedAt ?? epoch,
        tables: tables,
        tombstones: tombstones,
      );
    }

    test('merges concurrent offline additions from phone and Mac without data loss', () {
      final t1 = DateTime.utc(2026, 12, 29, 10, 5, 0);
      final t2 = DateTime.utc(2026, 12, 29, 10, 6, 0);

      final phone = makePayload(
        deviceId: 'android',
        tables: {
          SyncEntityTypes.expenseTransactions: [
            {
              'id': 'tx-coffee',
              'title': 'Coffee',
              'category': 'Dining',
              'accountId': null,
              'accountName': 'Cash',
              'toAccountId': null,
              'toAccountName': null,
              'amount': 4.5,
              'type': 'expense',
              'iconKey': 'coffee',
              'createdAt': t1.toIso8601String(),
              'updatedAt': t1.toIso8601String(),
            },
          ],
        },
      );

      final mac = makePayload(
        deviceId: 'macos',
        tables: {
          SyncEntityTypes.todos: [
            {
              'id': 'todo-1',
              'title': 'Review PR',
              'isCompleted': false,
              'reminderAt': null,
              'sortOrder': 0,
              'createdAt': t2.toIso8601String(),
              'updatedAt': t2.toIso8601String(),
            },
          ],
        },
      );

      final result = SyncMergeEngine.merge(phone, mac, now: t2);
      expect(result.localChanged, isTrue);
      expect(result.remoteChanged, isTrue);
      expect(
        result.mergedPayload.tables[SyncEntityTypes.expenseTransactions]!.length,
        1,
      );
      expect(result.mergedPayload.tables[SyncEntityTypes.todos]!.length, 1);
    });

    test('resolves newer edit, delete tombstone, and resurrection after delete', () {
      final tOld = DateTime.utc(2026, 12, 29, 9, 0, 0);
      final tDelete = DateTime.utc(2026, 12, 29, 10, 0, 0);
      final tNewer = DateTime.utc(2026, 12, 29, 11, 0, 0);

      final local = makePayload(
        deviceId: 'macos',
        tables: {
          SyncEntityTypes.todos: [
            {
              'id': 'todo-edit',
              'title': 'Old title',
              'isCompleted': false,
              'reminderAt': null,
              'sortOrder': 0,
              'createdAt': tOld.toIso8601String(),
              'updatedAt': tOld.toIso8601String(),
            },
            {
              'id': 'todo-deleted',
              'title': 'Should be deleted',
              'isCompleted': false,
              'reminderAt': null,
              'sortOrder': 1,
              'createdAt': tOld.toIso8601String(),
              'updatedAt': tOld.toIso8601String(),
            },
            {
              'id': 'todo-resurrected',
              'title': 'Restored newer edit',
              'isCompleted': true,
              'reminderAt': null,
              'sortOrder': 2,
              'createdAt': tOld.toIso8601String(),
              'updatedAt': tNewer.toIso8601String(),
            },
          ],
        },
      );

      final remote = makePayload(
        deviceId: 'android',
        tables: {
          SyncEntityTypes.todos: [
            {
              'id': 'todo-edit',
              'title': 'Newer title',
              'isCompleted': true,
              'reminderAt': null,
              'sortOrder': 0,
              'createdAt': tOld.toIso8601String(),
              'updatedAt': tNewer.toIso8601String(),
            },
          ],
        },
        tombstones: [
          SyncTombstoneRecord(
            entityType: SyncEntityTypes.todos,
            entityId: 'todo-deleted',
            deletedAt: tDelete,
          ),
          SyncTombstoneRecord(
            entityType: SyncEntityTypes.todos,
            entityId: 'todo-resurrected',
            deletedAt: tDelete,
          ),
        ],
      );

      final result = SyncMergeEngine.merge(local, remote, now: tNewer);
      final todos = result.mergedPayload.tables[SyncEntityTypes.todos]!;
      expect(todos.map((t) => t['id']).toList(), [
        'todo-edit',
        'todo-resurrected',
      ]);
      expect(todos.first['title'], 'Newer title');
      expect(
        result.mergedPayload.tombstones.map((t) => t.entityId).toList(),
        ['todo-deleted'],
      );
    });

    test('enforces foreign-key integrity when parent profile or account is deleted', () {
      final tOld = DateTime.utc(2026, 12, 29, 9, 0, 0);
      final tDelete = DateTime.utc(2026, 12, 29, 10, 0, 0);

      final local = makePayload(
        deviceId: 'macos',
        tables: {
          SyncEntityTypes.routineProfiles: [
            {
              'id': 'p-del',
              'name': 'Deleted Profile',
              'sortOrder': 0,
              'updatedAt': tOld.toIso8601String(),
            },
          ],
          SyncEntityTypes.routineBlocks: [
            {
              'id': 'b-orphan',
              'profileId': 'p-del',
              'minutesSinceMidnight': 480,
              'title': 'Orphan block',
              'subtitle': '',
              'durationMinutes': 30,
              'isCompleted': false,
              'isUpNext': false,
              'updatedAt': tDelete.toIso8601String(),
            },
          ],
          SyncEntityTypes.accounts: [
            {
              'id': 'acc-del',
              'name': 'Old Card',
              'balance': 100.0,
              'sortOrder': 0,
              'updatedAt': tOld.toIso8601String(),
            },
          ],
          SyncEntityTypes.expenseTransactions: [
            {
              'id': 'tx-1',
              'title': 'Lunch',
              'category': 'Dining',
              'accountId': 'acc-del',
              'accountName': 'Old Card',
              'toAccountId': null,
              'toAccountName': null,
              'amount': 15.0,
              'type': 'expense',
              'iconKey': 'restaurant',
              'createdAt': tOld.toIso8601String(),
              'updatedAt': tDelete.toIso8601String(),
            },
          ],
        },
      );

      final remote = makePayload(
        deviceId: 'android',
        tombstones: [
          SyncTombstoneRecord(
            entityType: SyncEntityTypes.routineProfiles,
            entityId: 'p-del',
            deletedAt: tDelete,
          ),
          SyncTombstoneRecord(
            entityType: SyncEntityTypes.accounts,
            entityId: 'acc-del',
            deletedAt: tDelete,
          ),
        ],
      );

      final result = SyncMergeEngine.merge(local, remote, now: tDelete);
      expect(
        result.mergedPayload.tables[SyncEntityTypes.routineProfiles],
        isEmpty,
      );
      expect(
        result.mergedPayload.tables[SyncEntityTypes.routineBlocks],
        isEmpty,
      );
      final txs =
          result.mergedPayload.tables[SyncEntityTypes.expenseTransactions]!;
      expect(txs.length, 1);
      expect(txs.first['accountId'], isNull);
    });

    test('fresh blank-slate defaults never overwrite remote data and local-only settings are preserved', () async {
      final remoteTime = DateTime.utc(2026, 12, 29, 10, 0, 0);
      final localTime = DateTime.utc(2026, 12, 29, 10, 1, 0);
      final deps = await HomeBaseDependencies.inMemory();
      addTearDown(deps.dispose);

      // Local device has macOS-specific settings and Auto-DND turned on.
      final localSettings = const AppSettings(
        menuBarIconEnabled: false,
        launchBehavior: MacOsLaunchBehavior.fullApp,
        autoDnd: true,
        chimeSoundUri: 'content://local-chime',
        chimeSoundTitle: 'Local Bell',
        calendarSyncConnected: true,
      );
      await deps.settingsRepository.save(localSettings);

      final localPayload = await deps.backupService.exportSyncPayload(
        deviceId: 'fresh-mac',
      );
      final remotePayload = makePayload(
        deviceId: 'phone',
        syncedSettings: const AppSettings(
          themeId: HomeBaseThemeId.crispCobalt,
          themeMode: ThemeMode.dark,
          defaultRoutineProfile: 'Deep Work',
          use24HourClock: true,
          currencyCode: 'USD',
          currencySymbol: r'$',
          // Should be ignored during synced-only apply:
          menuBarIconEnabled: true,
          autoDnd: false,
        ).toSyncedJson(),
        syncedSettingsUpdatedAt: remoteTime,
        tables: {
          SyncEntityTypes.routineProfiles: [
            {
              'id': db.AppDatabase.defaultProfileId,
              'name': 'Deep Work',
              'sortOrder': 0,
              'updatedAt': remoteTime.toIso8601String(),
            },
          ],
        },
      );

      final merged = SyncMergeEngine.merge(
        localPayload,
        remotePayload,
        now: localTime,
      );
      expect(merged.localChanged, isTrue);
      await deps.backupService.applySyncPayload(merged.mergedPayload);

      final savedSettings = deps.settingsRepository.load();
      expect(savedSettings.themeId, HomeBaseThemeId.crispCobalt);
      expect(savedSettings.themeMode, ThemeMode.dark);
      expect(savedSettings.defaultRoutineProfile, 'Deep Work');
      expect(savedSettings.use24HourClock, isTrue);
      expect(savedSettings.currencyCode, 'USD');
      // Device-local settings stayed intact!
      expect(savedSettings.menuBarIconEnabled, isFalse);
      expect(savedSettings.autoDnd, isTrue);
      expect(savedSettings.chimeSoundUri, 'content://local-chime');
      expect(savedSettings.calendarSyncConnected, isTrue);

      final profiles = await deps.database
          .select(deps.database.routineProfiles)
          .get();
      expect(profiles.single.name, 'Deep Work');
    });
  });

  group('GoogleDriveSyncController', () {
    test('connects, pulls remote data, debounces local edits, and preserves running Pomodoro', () async {
      final now = DateTime.utc(2026, 12, 29, 12, 0, 0);
      final remoteStore = InMemoryGoogleDriveRemoteStore();
      final authService = _FakeGoogleDriveAuthService();

      // Seed remote store with an existing todo from another device.
      final remotePayload = SyncPayload(
        exportedAt: now.subtract(const Duration(minutes: 5)),
        deviceId: 'other-device',
        syncedSettings: const AppSettings(
          themeId: HomeBaseThemeId.terracotta,
        ).toSyncedJson(),
        syncedSettingsUpdatedAt: now.subtract(const Duration(minutes: 5)),
        myDayPrefs: const {},
        myDayPrefsUpdatedAt: db.AppDatabase.epochZero,
        pomodoroPrefs: const {'focusMinutes': 30},
        pomodoroPrefsUpdatedAt: now.subtract(const Duration(minutes: 5)),
        tables: {
          SyncEntityTypes.todos: [
            {
              'id': 'todo-remote',
              'title': 'Synced from phone',
              'isCompleted': false,
              'reminderAt': null,
              'sortOrder': 0,
              'createdAt': now.subtract(const Duration(minutes: 5)).toIso8601String(),
              'updatedAt': now.subtract(const Duration(minutes: 5)).toIso8601String(),
            },
          ],
        },
        tombstones: const [],
      );
      remoteStore.seedRawContent(remotePayload.toJsonString());

      final deps = await HomeBaseDependencies.inMemory(
        googleDriveAuthService: authService,
        googleDriveRemoteStore: remoteStore,
      );
      addTearDown(deps.dispose);

      final vms = await deps.createHydratedViewModels(nowProvider: () => now);
      addTearDown(vms.dispose);

      // Start a Pomodoro timer locally before sync runs!
      vms.pomodoro.startTimer();
      expect(vms.pomodoro.state.isRunning, isTrue);
      final initialRemaining = vms.pomodoro.state.remainingSeconds;

      final controller = GoogleDriveSyncController(
        authService: authService,
        remoteStore: remoteStore,
        backupService: deps.backupService,
        changeTracker: deps.changeTracker,
        prefs: deps.prefs,
        nowProvider: () => now,
        debounceDuration: const Duration(milliseconds: 30),
        periodicInterval: const Duration(milliseconds: 80),
        onBeforeSync: vms.flushAll,
        onRemoteApplied: vms.reloadAll,
      );
      addTearDown(controller.dispose);

      final connected = await controller.connect();
      expect(connected, isTrue);
      expect(controller.isConnected, isTrue);
      expect(controller.state, GoogleDriveSyncState.idle);
      expect(controller.account?.email, 'alex@example.com');
      expect(controller.lastSyncedAt, now);

      // Remote todo & theme applied, and active Pomodoro timer stayed running!
      expect(vms.myDay.todos.map((t) => t.title), contains('Synced from phone'));
      expect(vms.settings.settings.themeId, HomeBaseThemeId.terracotta);
      expect(vms.pomodoro.state.isRunning, isTrue);
      expect(vms.pomodoro.state.remainingSeconds, initialRemaining);
      expect(vms.pomodoro.state.focusMinutes, 30);

      // Local edit triggers debounced auto-upload.
      vms.expense.addAccount(name: 'Wallet', initialBalance: 250);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      final uploadedPayload = SyncPayload.fromJsonString(
        remoteStore.currentFile!.content,
      );
      expect(
        uploadedPayload.tables[SyncEntityTypes.accounts]!.map((a) => a['name']),
        contains('Wallet'),
      );

      await controller.disconnect();
      expect(controller.isConnected, isFalse);
      expect(controller.state, GoogleDriveSyncState.disconnected);
      expect(authService.signOutCalls, 1);
      // Local data remains intact after disconnect.
      expect(vms.expense.accounts.map((a) => a.name), contains('Wallet'));
    });

    test('surfaces GoogleDriveConfigException cleanly when OAuth is unconfigured', () async {
      final authService = _FakeGoogleDriveAuthService(throwConfigError: true);
      final remoteStore = InMemoryGoogleDriveRemoteStore();
      final deps = await HomeBaseDependencies.inMemory(
        googleDriveAuthService: authService,
        googleDriveRemoteStore: remoteStore,
      );
      addTearDown(deps.dispose);

      final controller = GoogleDriveSyncController(
        authService: authService,
        remoteStore: remoteStore,
        backupService: deps.backupService,
        changeTracker: deps.changeTracker,
        prefs: deps.prefs,
      );
      addTearDown(controller.dispose);

      await expectLater(
        controller.connect(),
        throwsA(isA<GoogleDriveConfigException>()),
      );
      expect(controller.isConnected, isFalse);
      expect(controller.state, GoogleDriveSyncState.disconnected);
    });

    test('live Pomodoro timer state syncs running timer, linked task, pause, and deduplicates completion across devices', () async {
      var nowA = DateTime.utc(2026, 12, 29, 14, 0, 0);
      var nowB = nowA.add(const Duration(seconds: 10));
      final remoteStore = InMemoryGoogleDriveRemoteStore();
      final authService = _FakeGoogleDriveAuthService();

      final depsA = await HomeBaseDependencies.inMemory(
        prefsOverride: _MemorySharedPreferences(),
        googleDriveAuthService: authService,
        googleDriveRemoteStore: remoteStore,
        nowProvider: () => nowA,
      );
      addTearDown(depsA.dispose);
      final vmsA = await depsA.createHydratedViewModels(nowProvider: () => nowA);
      addTearDown(vmsA.dispose);

      final depsB = await HomeBaseDependencies.inMemory(
        prefsOverride: _MemorySharedPreferences(),
        googleDriveAuthService: authService,
        googleDriveRemoteStore: remoteStore,
        nowProvider: () => nowB,
      );
      addTearDown(depsB.dispose);
      final vmsB = await depsB.createHydratedViewModels(nowProvider: () => nowB);
      addTearDown(vmsB.dispose);

      // Device A turns on local DND, links a task, and starts focus timer.
      vmsA.settings.toggleAutoDnd(true);
      vmsA.pomodoro.setDnd(true);
      vmsA.pomodoro.setFocusTarget(
        id: 'todo-1',
        title: 'Write Spec',
        subtitle: 'MyDay To-Do',
        badge: '1/4',
        type: PomodoroFocusTargetType.todo,
      );
      vmsA.pomodoro.startTimer();
      final expectedEndMs =
          vmsA.pomodoro.state.targetEndTime!.millisecondsSinceEpoch;

      final ctrlA = GoogleDriveSyncController(
        authService: authService,
        remoteStore: remoteStore,
        backupService: depsA.backupService,
        changeTracker: depsA.changeTracker,
        prefs: depsA.prefs,
        nowProvider: () => nowA,
        onBeforeSync: vmsA.flushAll,
        onRemoteApplied: vmsA.reloadAll,
      );
      addTearDown(ctrlA.dispose);
      expect(await ctrlA.connect(), isTrue);

      final ctrlB = GoogleDriveSyncController(
        authService: authService,
        remoteStore: remoteStore,
        backupService: depsB.backupService,
        changeTracker: depsB.changeTracker,
        prefs: depsB.prefs,
        nowProvider: () => nowB,
        onBeforeSync: vmsB.flushAll,
        onRemoteApplied: vmsB.reloadAll,
      );
      addTearDown(ctrlB.dispose);
      expect(await ctrlB.connect(), isTrue);

      // Device B adopts running timer (10s elapsed -> 1490s remaining) and linked task,
      // while keeping its own local DND setting false.
      expect(vmsB.pomodoro.state.isRunning, isTrue);
      expect(vmsB.pomodoro.state.remainingSeconds, 1490);
      expect(
        vmsB.pomodoro.state.targetEndTime?.millisecondsSinceEpoch,
        expectedEndMs,
      );
      expect(vmsB.pomodoro.state.linkedTaskTitle, 'Write Spec');
      expect(vmsB.pomodoro.state.linkedTaskId, 'todo-1');
      expect(vmsB.pomodoro.state.dndEnabled, isFalse);

      // Immediate re-sync on Device B must not cause ping-pong local/remote writes.
      final exportedBefore = await depsB.backupService.exportSyncPayload(
        deviceId: 'b',
      );
      final remoteCurrent = SyncPayload.fromJsonString(
        remoteStore.currentFile!.content,
      );
      final noOpMerge = SyncMergeEngine.merge(
        exportedBefore,
        remoteCurrent,
        now: nowB,
      );
      expect(noOpMerge.localChanged, isFalse);
      expect(noOpMerge.remoteChanged, isFalse);

      // Device A pauses at t+20s -> Device B adopts paused state on sync.
      nowA = nowA.add(const Duration(seconds: 20));
      vmsA.pomodoro.pauseTimer();
      nowA = nowA.add(const Duration(seconds: 1));
      expect(await ctrlA.syncNow(userInitiated: true), isTrue);

      nowB = nowA.add(const Duration(seconds: 2));
      expect(await ctrlB.syncNow(userInitiated: true), isTrue);
      expect(vmsB.pomodoro.state.isRunning, isFalse);
      expect(vmsB.pomodoro.state.remainingSeconds, 1480);
      expect(vmsB.pomodoro.state.targetEndTime, isNull);

      // Resuming on Device A and letting both devices complete produces one deduplicated session log.
      vmsA.pomodoro.startTimer();
      nowA = nowA.add(const Duration(seconds: 1));
      expect(await ctrlA.syncNow(userInitiated: true), isTrue);
      nowB = nowA.add(const Duration(seconds: 1));
      expect(await ctrlB.syncNow(userInitiated: true), isTrue);

      nowA = nowA.add(const Duration(seconds: 1485));
      nowB = nowA;
      vmsA.pomodoro.syncFromClock();
      vmsB.pomodoro.syncFromClock();
      await vmsA.flushAll();
      await vmsB.flushAll();

      expect(await ctrlA.syncNow(userInitiated: true), isTrue);
      expect(await ctrlB.syncNow(userInitiated: true), isTrue);
      final sessionsA = await depsA.pomodoroRepository.loadSessions();
      final sessionsB = await depsB.pomodoroRepository.loadSessions();
      expect(sessionsA.length, 1);
      expect(sessionsB.length, 1);
      expect(sessionsA.single.id, sessionsB.single.id);
    });

    test('sync interval setting persists locally, excludes toSyncedJson, and updates periodic timer dynamically', () async {
      final deps = await HomeBaseDependencies.inMemory(
        googleDriveAuthService: _FakeGoogleDriveAuthService(),
        googleDriveRemoteStore: InMemoryGoogleDriveRemoteStore(),
      );
      addTearDown(deps.dispose);
      final vms = await deps.createHydratedViewModels();
      addTearDown(vms.dispose);

      expect(vms.settings.settings.syncIntervalMinutes, 15);
      expect(
        vms.syncController!.periodicInterval,
        const Duration(minutes: 15),
      );
      expect(
        vms.settings.settings.toSyncedJson().containsKey('syncIntervalMinutes'),
        isFalse,
      );

      vms.settings.setSyncIntervalMinutes(1);
      await vms.flushAll();
      expect(vms.settings.settings.syncIntervalMinutes, 1);
      expect(vms.syncController!.periodicInterval, const Duration(minutes: 1));
      expect(deps.settingsRepository.load().syncIntervalMinutes, 1);

      // Manual-only (0) disables periodic timer cleanly.
      vms.settings.setSyncIntervalMinutes(0);
      await vms.flushAll();
      expect(vms.settings.settings.syncIntervalMinutes, 0);
      expect(vms.settings.settings.syncIntervalDuration, isNull);
      expect(vms.syncController!.periodicInterval, isNull);
    });

    test('quitting while running and relaunching stays paused even when remote Google Drive still holds running state', () async {
      var now = DateTime.utc(2026, 12, 29, 13, 0, 0);
      final remoteStore = InMemoryGoogleDriveRemoteStore();
      final authService = _FakeGoogleDriveAuthService();

      final deps = await HomeBaseDependencies.inMemory(
        googleDriveAuthService: authService,
        googleDriveRemoteStore: remoteStore,
        nowProvider: () => now,
      );
      addTearDown(deps.dispose);

      // Session 1: start timer and sync running state to Drive.
      final vms1 = await deps.createHydratedViewModels(nowProvider: () => now);
      vms1.pomodoro.startTimer();
      await vms1.flushAll();
      expect(vms1.pomodoro.state.isRunning, isTrue);

      final ctrl1 = GoogleDriveSyncController(
        authService: authService,
        remoteStore: remoteStore,
        backupService: deps.backupService,
        changeTracker: deps.changeTracker,
        prefs: deps.prefs,
        nowProvider: () => now,
        onBeforeSync: vms1.flushAll,
        onRemoteApplied: vms1.reloadAll,
      );
      expect(await ctrl1.connect(), isTrue);
      ctrl1.dispose();
      vms1.dispose();

      // Simulate app quit (without syncing pause) and relaunch 30 seconds later.
      now = now.add(const Duration(seconds: 30));
      final vms2 = await deps.createHydratedViewModels(nowProvider: () => now);
      addTearDown(vms2.dispose);
      expect(vms2.pomodoro.state.isRunning, isFalse);
      expect(vms2.pomodoro.state.targetEndTime, isNull);

      final ctrl2 = GoogleDriveSyncController(
        authService: authService,
        remoteStore: remoteStore,
        backupService: deps.backupService,
        changeTracker: deps.changeTracker,
        prefs: deps.prefs,
        nowProvider: () => now,
        onBeforeSync: vms2.flushAll,
        onRemoteApplied: vms2.reloadAll,
      );
      addTearDown(ctrl2.dispose);
      await ctrl2.init();
      expect(await ctrl2.syncNow(userInitiated: true), isTrue);

      // Relaunch sync must NOT resurrect the remote running state; remote is updated to paused.
      expect(vms2.pomodoro.state.isRunning, isFalse);
      expect(vms2.pomodoro.state.targetEndTime, isNull);
      final uploaded = SyncPayload.fromJsonString(
        remoteStore.currentFile!.content,
      );
      expect(uploaded.pomodoroTimerState['isRunning'], isFalse);
      expect(uploaded.pomodoroTimerState['targetEndTimeMs'], isNull);
    });
  });

  group('MacOsOAuthDriveAuthService', () {
    test('performs PKCE sign-in, decodes id_token email, refreshes expired token, and signs out', () async {
      var now = DateTime.utc(2026, 12, 29, 15, 0, 0);
      final prefs = await SharedPreferences.getInstance();
      final tokenCalls = <Map<String, String>>[];
      var revoked = false;

      String makeJwt(Map<String, Object?> payload) {
        final header = base64Url
            .encode(utf8.encode(jsonEncode({'alg': 'RS256', 'typ': 'JWT'})))
            .replaceAll('=', '');
        final body = base64Url
            .encode(utf8.encode(jsonEncode(payload)))
            .replaceAll('=', '');
        return '$header.$body.sig';
      }

      final mockClient = MockClient((request) async {
        if (request.url.path == '/token') {
          final bodyFields = Uri.splitQueryString(request.body);
          tokenCalls.add(bodyFields);
          if (bodyFields['grant_type'] == 'authorization_code') {
            return http.Response(
              jsonEncode({
                'access_token': 'access-1',
                'refresh_token': 'refresh-1',
                'expires_in': 3600,
                'id_token': makeJwt({
                  'email': 'nahid@example.com',
                  'name': 'Nahid',
                }),
              }),
              200,
            );
          }
          if (bodyFields['grant_type'] == 'refresh_token') {
            return http.Response(
              jsonEncode({
                'access_token': 'access-2',
                'expires_in': 3600,
              }),
              200,
            );
          }
        }
        if (request.url.path == '/revoke') {
          revoked = true;
          return http.Response('', 200);
        }
        return http.Response('Not found', 404);
      });

      final service = MacOsOAuthDriveAuthService(
        prefs: prefs,
        macOsClientId: '12345-abc.apps.googleusercontent.com',
        client: mockClient,
        nowProvider: () => now,
        authenticator: ({required authUrl, required callbackScheme}) async {
          expect(
            callbackScheme,
            'com.googleusercontent.apps.12345-abc',
          );
          final parsed = Uri.parse(authUrl);
          expect(parsed.queryParameters['code_challenge_method'], 'S256');
          expect(
            parsed.queryParameters['scope'],
            contains(kGoogleDriveAppDataScope),
          );
          final state = parsed.queryParameters['state'];
          return '$callbackScheme:/oauthredirect?code=auth-code-99&state=$state';
        },
      );

      final account = await service.signIn();
      expect(account, isNotNull);
      expect(account!.email, 'nahid@example.com');
      expect(account.displayName, 'Nahid');
      expect(tokenCalls.length, 1);
      expect(tokenCalls.first['code'], 'auth-code-99');

      // Before expiry -> returns cached access-1 without network call.
      expect(await service.getAccessToken(), 'access-1');
      expect(tokenCalls.length, 1);

      // Lightweight restore works across service instances.
      final restored = await service.attemptLightweightRestore();
      expect(restored?.email, 'nahid@example.com');

      // Advance past expiry -> refreshes automatically using refresh-1.
      now = now.add(const Duration(hours: 2));
      expect(await service.getAccessToken(), 'access-2');
      expect(tokenCalls.length, 2);
      expect(tokenCalls.last['grant_type'], 'refresh_token');
      expect(tokenCalls.last['refresh_token'], 'refresh-1');

      await service.signOut();
      expect(revoked, isTrue);
      expect(await service.attemptLightweightRestore(), isNull);
    });
  });

  group('GoogleSignInDriveAuthService (Android persistent silent auth)', () {
    test('restores saved account and obtains token silently without triggering attemptLightweightAuthentication', () async {
      final previousPlatform = GoogleSignInPlatform.instance;
      final fakePlatform = _FakeAndroidGoogleSignInPlatform();
      GoogleSignInPlatform.instance = fakePlatform;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        GoogleSignInPlatform.instance = previousPlatform;
      });

      SharedPreferences.setMockInitialValues({
        'hb.sync.accountEmail': 'android@example.com',
        'hb.sync.accountName': 'Nahid Mobile',
      });
      final prefs = await SharedPreferences.getInstance();

      final service = GoogleSignInDriveAuthService(
        prefs: prefs,
        serverClientId: 'web-client-id',
      );

      final restored = await service.attemptLightweightRestore();
      expect(restored?.email, 'android@example.com');
      expect(restored?.displayName, 'Nahid Mobile');
      expect(fakePlatform.lightweightAuthCalls, 0);
      expect(fakePlatform.clientAuthCalls.length, 1);
      expect(fakePlatform.clientAuthCalls.first.email, 'android@example.com');
      expect(fakePlatform.clientAuthCalls.first.promptIfUnauthorized, isFalse);

      final token = await service.getAccessToken(interactive: false);
      expect(token, 'silent-android-token');
      expect(fakePlatform.lightweightAuthCalls, 0);
      expect(fakePlatform.clientAuthCalls.length, 2);
      expect(fakePlatform.clientAuthCalls.last.email, 'android@example.com');
    });
  });
}

class _FakeAndroidGoogleSignInPlatform extends GoogleSignInPlatform {
  int lightweightAuthCalls = 0;
  final List<AuthorizationRequestDetails> clientAuthCalls = [];

  @override
  Future<void> init(InitParameters params) async {}

  @override
  Future<AuthenticationResults?> attemptLightweightAuthentication(
    AttemptLightweightAuthenticationParameters params,
  ) async {
    lightweightAuthCalls += 1;
    return null;
  }

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(
    AuthenticateParameters params,
  ) async {
    throw UnimplementedError();
  }

  @override
  bool authorizationRequiresUserInteraction() => false;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async {
    clientAuthCalls.add(params.request);
    if (params.request.email == 'android@example.com') {
      return const ClientAuthorizationTokenData(
        accessToken: 'silent-android-token',
      );
    }
    return null;
  }

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) async {
    return null;
  }

  @override
  Future<void> clearAuthorizationToken(
    ClearAuthorizationTokenParams params,
  ) async {}

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  Future<void> disconnect(DisconnectParams params) async {}
}

class _MemorySharedPreferences implements SharedPreferences {
  final Map<String, Object> _store = <String, Object>{};

  @override
  bool containsKey(String key) => _store.containsKey(key);

  @override
  Object? get(String key) => _store[key];

  @override
  bool? getBool(String key) => _store[key] as bool?;

  @override
  double? getDouble(String key) => _store[key] as double?;

  @override
  int? getInt(String key) => _store[key] as int?;

  @override
  Set<String> getKeys() => Set<String>.from(_store.keys);

  @override
  String? getString(String key) => _store[key] as String?;

  @override
  List<String>? getStringList(String key) =>
      (_store[key] as List<dynamic>?)?.cast<String>().toList();

  @override
  Future<bool> setBool(String key, bool value) async {
    _store[key] = value;
    return true;
  }

  @override
  Future<bool> setDouble(String key, double value) async {
    _store[key] = value;
    return true;
  }

  @override
  Future<bool> setInt(String key, int value) async {
    _store[key] = value;
    return true;
  }

  @override
  Future<bool> setString(String key, String value) async {
    _store[key] = value;
    return true;
  }

  @override
  Future<bool> setStringList(String key, List<String> value) async {
    _store[key] = List<String>.from(value);
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _store.remove(key);
    return true;
  }

  @override
  Future<bool> clear() async {
    _store.clear();
    return true;
  }

  @override
  @Deprecated('This method is now a no-op, and should no longer be called.')
  Future<bool> commit() async => true;

  @override
  Future<void> reload() async {}
}
