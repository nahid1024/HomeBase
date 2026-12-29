import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/features/expenses/view_models/expense_view_model.dart';
import '../ui/features/myday/view_models/myday_view_model.dart';
import '../ui/features/pomodoro/view_models/pomodoro_view_model.dart';
import '../ui/features/settings/view_models/settings_view_model.dart';
import '../ui/features/sync/google_drive_sync_controller.dart';
import '../ui/features/workouts/view_models/workout_view_model.dart';
import 'database/app_database.dart';
import 'repositories/expense_repository.dart';
import 'repositories/myday_repository.dart';
import 'repositories/pomodoro_repository.dart';
import 'repositories/settings_repository.dart';
import 'repositories/workout_repository.dart';
import 'services/backup_service.dart';
import 'services/google_drive_auth_service.dart';
import 'services/google_drive_remote_store.dart';
import 'services/platform_services.dart';
import 'services/sync_change_tracker.dart';

class HomeBaseViewModels {
  const HomeBaseViewModels({
    required this.settings,
    required this.myDay,
    required this.pomodoro,
    required this.expense,
    required this.workout,
    this.syncController,
    this.onDispose,
  });

  final SettingsViewModel settings;
  final MyDayViewModel myDay;
  final PomodoroViewModel pomodoro;
  final ExpenseViewModel expense;
  final WorkoutViewModel workout;
  final GoogleDriveSyncController? syncController;
  final VoidCallback? onDispose;

  Future<void> reloadAll() async {
    await settings.reload();
    await Future.wait([
      myDay.reload(
        defaultProfileName: settings.settings.defaultRoutineProfile,
      ),
      pomodoro.reload(initialAutoDnd: settings.settings.autoDnd),
      expense.reload(),
      workout.reload(),
    ]);
  }

  Future<void> flushAll() async {
    await Future.wait([
      settings.flush(),
      myDay.flush(),
      pomodoro.flush(),
      expense.flush(),
      workout.flush(),
    ]);
  }

  void dispose() {
    onDispose?.call();
    syncController?.dispose();
    settings.dispose();
    myDay.dispose();
    pomodoro.dispose();
    expense.dispose();
    workout.dispose();
  }
}

class HomeBaseDependencies {
  HomeBaseDependencies._({
    required this.database,
    required this.prefs,
    required this.changeTracker,
    required this.settingsRepository,
    required this.myDayRepository,
    required this.pomodoroRepository,
    required this.expenseRepository,
    required this.workoutRepository,
    required this.backupService,
    required this.googleDriveAuthService,
    required this.googleDriveRemoteStore,
    required this.notificationService,
    required this.dndService,
    required this.chimeService,
    required this.calendarService,
  });

  final AppDatabase database;
  final SharedPreferences prefs;
  final SyncChangeTracker changeTracker;
  final SettingsRepository settingsRepository;
  final MyDayRepository myDayRepository;
  final PomodoroRepository pomodoroRepository;
  final ExpenseRepository expenseRepository;
  final WorkoutRepository workoutRepository;
  final BackupService backupService;
  final GoogleDriveAuthService googleDriveAuthService;
  final GoogleDriveRemoteStore googleDriveRemoteStore;
  final NotificationService notificationService;
  final DndService dndService;
  final ChimeService chimeService;
  final CalendarService calendarService;

  static Future<HomeBaseDependencies> initialize({
    QueryExecutor? executor,
    SharedPreferences? prefsOverride,
    GoogleDriveAuthService? googleDriveAuthService,
    GoogleDriveRemoteStore? googleDriveRemoteStore,
    NotificationService? notificationService,
    DndService? dndService,
    ChimeService? chimeService,
    CalendarService? calendarService,
    DateTime Function()? nowProvider,
  }) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final db = AppDatabase(executor);
    await db.ensureMinimalDefaults();

    final changeTracker = SyncChangeTracker();
    final settingsRepo = SettingsRepository(prefs);
    final myDayRepo = MyDayRepository(
      db,
      prefs,
      changeTracker: changeTracker,
      nowProvider: nowProvider,
    );
    final pomodoroRepo = PomodoroRepository(
      db,
      prefs,
      changeTracker: changeTracker,
      nowProvider: nowProvider,
    );
    final expenseRepo = ExpenseRepository(
      db,
      changeTracker: changeTracker,
      nowProvider: nowProvider,
    );
    final workoutRepo = WorkoutRepository(
      db,
      changeTracker: changeTracker,
      nowProvider: nowProvider,
    );
    final backupService = BackupService(
      database: db,
      prefs: prefs,
      settingsRepository: settingsRepo,
      pomodoroRepository: pomodoroRepo,
      myDayRepository: myDayRepo,
      changeTracker: changeTracker,
      nowProvider: nowProvider,
    );

    return HomeBaseDependencies._(
      database: db,
      prefs: prefs,
      changeTracker: changeTracker,
      settingsRepository: settingsRepo,
      myDayRepository: myDayRepo,
      pomodoroRepository: pomodoroRepo,
      expenseRepository: expenseRepo,
      workoutRepository: workoutRepo,
      backupService: backupService,
      googleDriveAuthService:
          googleDriveAuthService ??
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS
              ? MacOsOAuthDriveAuthService(prefs: prefs)
              : GoogleSignInDriveAuthService(prefs: prefs)),
      googleDriveRemoteStore:
          googleDriveRemoteStore ?? HttpGoogleDriveRemoteStore(),
      notificationService: notificationService ?? PlatformNotificationService(),
      dndService: dndService ?? const PlatformDndService(),
      chimeService: chimeService ?? const PlatformChimeService(),
      calendarService: calendarService ?? const PlatformCalendarService(),
    );
  }

  static Future<HomeBaseDependencies> inMemory({
    SharedPreferences? prefsOverride,
    GoogleDriveAuthService? googleDriveAuthService,
    GoogleDriveRemoteStore? googleDriveRemoteStore,
    NotificationService? notificationService,
    DndService? dndService,
    ChimeService? chimeService,
    CalendarService? calendarService,
    DateTime Function()? nowProvider,
  }) {
    return initialize(
      executor: NativeDatabase.memory(),
      prefsOverride: prefsOverride,
      googleDriveAuthService:
          googleDriveAuthService ?? const NoopGoogleDriveAuthService(),
      googleDriveRemoteStore:
          googleDriveRemoteStore ?? InMemoryGoogleDriveRemoteStore(),
      notificationService: notificationService ?? NoopNotificationService(),
      dndService: dndService ?? const NoopDndService(),
      chimeService: chimeService ?? const NoopChimeService(),
      calendarService: calendarService ?? const NoopCalendarService(),
      nowProvider: nowProvider,
    );
  }

  Future<HomeBaseViewModels> createHydratedViewModels({
    DateTime Function()? nowProvider,
  }) async {
    final settingsVm = SettingsViewModel(
      repository: settingsRepository,
      changeTracker: changeTracker,
      nowProvider: nowProvider,
    );
    await settingsVm.init();

    final myDayVm = MyDayViewModel(
      repository: myDayRepository,
      notificationService: notificationService,
      calendarService: calendarService,
      nowProvider: nowProvider,
    );
    final pomodoroVm = PomodoroViewModel(
      repository: pomodoroRepository,
      notificationService: notificationService,
      dndService: dndService,
      chimeService: chimeService,
      chimeSoundUriProvider: () => settingsVm.settings.chimeSoundUri,
      nowProvider: nowProvider,
    );
    final expenseVm = ExpenseViewModel(
      repository: expenseRepository,
      nowProvider: nowProvider,
    );
    final workoutVm = WorkoutViewModel(
      repository: workoutRepository,
      chimeService: chimeService,
      chimeSoundUriProvider: () => settingsVm.settings.chimeSoundUri,
      nowProvider: nowProvider,
    );

    await Future.wait([
      myDayVm.init(
        defaultProfileName: settingsVm.settings.defaultRoutineProfile,
      ),
      pomodoroVm.init(initialAutoDnd: settingsVm.settings.autoDnd),
      expenseVm.init(),
      workoutVm.init(),
    ]);

    final syncController = GoogleDriveSyncController(
      authService: googleDriveAuthService,
      remoteStore: googleDriveRemoteStore,
      backupService: backupService,
      changeTracker: changeTracker,
      prefs: prefs,
      nowProvider: nowProvider,
      periodicInterval: settingsVm.settings.syncIntervalDuration,
      onBeforeSync: () => Future.wait([
        settingsVm.flush(),
        myDayVm.flush(),
        pomodoroVm.flush(),
        expenseVm.flush(),
        workoutVm.flush(),
      ]),
      onRemoteApplied: () async {
        await settingsVm.reload();
        await Future.wait([
          myDayVm.reload(
            defaultProfileName: settingsVm.settings.defaultRoutineProfile,
          ),
          pomodoroVm.reload(initialAutoDnd: settingsVm.settings.autoDnd),
          expenseVm.reload(),
          workoutVm.reload(),
        ]);
      },
    );

    void syncIntervalListener() {
      syncController.setPeriodicInterval(settingsVm.settings.syncIntervalDuration);
    }

    settingsVm.addListener(syncIntervalListener);

    return HomeBaseViewModels(
      settings: settingsVm,
      myDay: myDayVm,
      pomodoro: pomodoroVm,
      expense: expenseVm,
      workout: workoutVm,
      syncController: syncController,
      onDispose: () => settingsVm.removeListener(syncIntervalListener),
    );
  }

  Future<void> resetAll() async {
    await notificationService.cancelAll();
    await dndService.restorePreviousDnd();
    await database.resetToBlankSlate();
    await Future.wait([
      settingsRepository.reset(),
      myDayRepository.clearPrefs(),
      pomodoroRepository.clearPrefs(),
    ]);
  }

  Future<void> dispose() async {
    await database.close();
  }
}
