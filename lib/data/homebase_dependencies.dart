import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/features/expenses/view_models/expense_view_model.dart';
import '../ui/features/myday/view_models/myday_view_model.dart';
import '../ui/features/pomodoro/view_models/pomodoro_view_model.dart';
import '../ui/features/settings/view_models/settings_view_model.dart';
import '../ui/features/workouts/view_models/workout_view_model.dart';
import 'database/app_database.dart';
import 'repositories/expense_repository.dart';
import 'repositories/myday_repository.dart';
import 'repositories/pomodoro_repository.dart';
import 'repositories/settings_repository.dart';
import 'repositories/workout_repository.dart';
import 'services/backup_service.dart';
import 'services/platform_services.dart';

class HomeBaseViewModels {
  const HomeBaseViewModels({
    required this.settings,
    required this.myDay,
    required this.pomodoro,
    required this.expense,
    required this.workout,
  });

  final SettingsViewModel settings;
  final MyDayViewModel myDay;
  final PomodoroViewModel pomodoro;
  final ExpenseViewModel expense;
  final WorkoutViewModel workout;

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
    required this.settingsRepository,
    required this.myDayRepository,
    required this.pomodoroRepository,
    required this.expenseRepository,
    required this.workoutRepository,
    required this.backupService,
    required this.notificationService,
    required this.dndService,
    required this.chimeService,
    required this.calendarService,
  });

  final AppDatabase database;
  final SharedPreferences prefs;
  final SettingsRepository settingsRepository;
  final MyDayRepository myDayRepository;
  final PomodoroRepository pomodoroRepository;
  final ExpenseRepository expenseRepository;
  final WorkoutRepository workoutRepository;
  final BackupService backupService;
  final NotificationService notificationService;
  final DndService dndService;
  final ChimeService chimeService;
  final CalendarService calendarService;

  static Future<HomeBaseDependencies> initialize({
    QueryExecutor? executor,
    SharedPreferences? prefsOverride,
    NotificationService? notificationService,
    DndService? dndService,
    ChimeService? chimeService,
    CalendarService? calendarService,
  }) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final db = AppDatabase(executor);
    await db.ensureMinimalDefaults();

    final settingsRepo = SettingsRepository(prefs);
    final myDayRepo = MyDayRepository(db, prefs);
    final pomodoroRepo = PomodoroRepository(db, prefs);
    final expenseRepo = ExpenseRepository(db);
    final workoutRepo = WorkoutRepository(db);
    final backupService = BackupService(
      database: db,
      prefs: prefs,
      settingsRepository: settingsRepo,
      pomodoroRepository: pomodoroRepo,
    );

    return HomeBaseDependencies._(
      database: db,
      prefs: prefs,
      settingsRepository: settingsRepo,
      myDayRepository: myDayRepo,
      pomodoroRepository: pomodoroRepo,
      expenseRepository: expenseRepo,
      workoutRepository: workoutRepo,
      backupService: backupService,
      notificationService: notificationService ?? PlatformNotificationService(),
      dndService: dndService ?? const PlatformDndService(),
      chimeService: chimeService ?? const PlatformChimeService(),
      calendarService: calendarService ?? const PlatformCalendarService(),
    );
  }

  static Future<HomeBaseDependencies> inMemory({
    SharedPreferences? prefsOverride,
    NotificationService? notificationService,
    DndService? dndService,
    ChimeService? chimeService,
    CalendarService? calendarService,
  }) {
    return initialize(
      executor: NativeDatabase.memory(),
      prefsOverride: prefsOverride,
      notificationService: notificationService ?? NoopNotificationService(),
      dndService: dndService ?? const NoopDndService(),
      chimeService: chimeService ?? const NoopChimeService(),
      calendarService: calendarService ?? const NoopCalendarService(),
    );
  }

  Future<HomeBaseViewModels> createHydratedViewModels({
    DateTime Function()? nowProvider,
  }) async {
    final settingsVm = SettingsViewModel(repository: settingsRepository);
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

    return HomeBaseViewModels(
      settings: settingsVm,
      myDay: myDayVm,
      pomodoro: pomodoroVm,
      expense: expenseVm,
      workout: workoutVm,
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
