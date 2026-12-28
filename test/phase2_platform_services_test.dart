import 'package:flutter_test/flutter_test.dart';
import 'package:homebase/data/homebase_dependencies.dart';
import 'package:homebase/data/services/platform_services.dart';
import 'package:homebase/domain/models/pomodoro_models.dart';
import 'package:homebase/domain/models/routine_models.dart';
import 'package:homebase/domain/models/workout_models.dart';
import 'package:homebase/ui/features/myday/view_models/myday_view_model.dart';
import 'package:homebase/ui/features/pomodoro/view_models/pomodoro_view_model.dart';
import 'package:homebase/ui/features/workouts/view_models/workout_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNotificationService implements NotificationService {
  bool permissionGranted = true;
  bool exactAlarmsAllowed = true;
  bool ignoringBatteryOptimizations = true;
  int requestPermissionCalls = 0;
  int openExactAlarmSettingsCalls = 0;
  int requestIgnoreBatteryCalls = 0;
  final Map<String, ({String title, DateTime triggerAt})> scheduledTodos = {};
  final List<String> cancelledTodos = [];
  bool pomodoroOngoingActive = false;
  DateTime? pomodoroTargetEnd;
  bool? pomodoroChimeEnabled;
  String? pomodoroChimeUri;
  bool? pomodoroRestoreDnd;
  int pomodoroCancelCount = 0;
  int cancelAllCount = 0;
  String? initialDestination;

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<bool> requestPermission() async {
    requestPermissionCalls += 1;
    permissionGranted = true;
    return true;
  }

  @override
  Future<bool> canScheduleExactAlarms() async => exactAlarmsAllowed;

  @override
  Future<void> openExactAlarmSettings() async {
    openExactAlarmSettingsCalls += 1;
  }

  @override
  Future<bool> isIgnoringBatteryOptimizations() async =>
      ignoringBatteryOptimizations;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {
    requestIgnoreBatteryCalls += 1;
  }

  @override
  Future<void> scheduleTodoReminder({
    required String id,
    required String title,
    required DateTime triggerAt,
  }) async {
    scheduledTodos[id] = (title: title, triggerAt: triggerAt);
  }

  @override
  Future<void> cancelTodoReminder(String id) async {
    scheduledTodos.remove(id);
    cancelledTodos.add(id);
  }

  @override
  Future<void> startPomodoroNotifications({
    required String ongoingTitle,
    required String ongoingSubtitle,
    required String completeTitle,
    required String completeBody,
    required DateTime targetEndTime,
    required bool chimeEnabled,
    String? chimeSoundUri,
    required bool restoreDnd,
  }) async {
    pomodoroOngoingActive = true;
    pomodoroTargetEnd = targetEndTime;
    pomodoroChimeEnabled = chimeEnabled;
    pomodoroChimeUri = chimeSoundUri;
    pomodoroRestoreDnd = restoreDnd;
  }

  @override
  Future<void> cancelPomodoroNotifications() async {
    pomodoroOngoingActive = false;
    pomodoroTargetEnd = null;
    pomodoroCancelCount += 1;
  }

  @override
  Future<void> cancelAll() async {
    scheduledTodos.clear();
    pomodoroOngoingActive = false;
    cancelAllCount += 1;
  }

  @override
  Future<String?> getInitialDestination() async => initialDestination;

  @override
  void setOnNotificationTap(void Function(String destination)? handler) {}
}

class _FakeDndService implements DndService {
  bool policyGranted = true;
  bool focusDndActive = false;
  int enableCalls = 0;
  int restoreCalls = 0;

  @override
  bool get isSupported => true;

  @override
  Future<bool> hasPolicyAccess() async => policyGranted;

  @override
  Future<void> openPolicyAccessSettings() async {}

  @override
  Future<bool> enableFocusDnd() async {
    enableCalls += 1;
    if (!policyGranted) return false;
    focusDndActive = true;
    return true;
  }

  @override
  Future<void> restorePreviousDnd() async {
    restoreCalls += 1;
    focusDndActive = false;
  }
}

class _FakeChimeService implements ChimeService {
  int playCount = 0;
  String? lastSoundUri;

  @override
  bool get supportsPicker => true;

  @override
  Future<void> playChime({String? soundUri}) async {
    playCount += 1;
    lastSoundUri = soundUri;
  }

  @override
  Future<({String? uri, String title})?> pickChimeSound({
    String? currentUri,
  }) async => (uri: 'content://media/internal/audio/media/42', title: 'Argon');
}

class _FakeCalendarService implements CalendarService {
  bool permissionGranted = true;
  List<String>? lastRequestedCalendarIds;
  bool lastUse24Hour = false;

  final List<DeviceCalendar> calendars = const [
    DeviceCalendar(
      id: 'cal-work',
      name: 'Work',
      accountName: 'alex@company.com',
      colorValue: 0xFF1E88E5,
      isPrimary: true,
    ),
    DeviceCalendar(
      id: 'cal-personal',
      name: 'Personal',
      accountName: 'alex@gmail.com',
      colorValue: 0xFF43A047,
    ),
  ];

  final Map<String, List<CalendarEvent>> eventsByCalendar = const {
    'cal-work': [
      CalendarEvent(
        id: 'evt-1',
        title: 'Standup',
        subtitle: '15m · Work',
        time: '10:00 AM',
        isVideoCall: true,
      ),
    ],
    'cal-personal': [
      CalendarEvent(
        id: 'evt-2',
        title: 'Dentist',
        subtitle: '45m · Personal',
        time: '04:00 PM',
      ),
    ],
  };

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<List<DeviceCalendar>> listCalendars() async => calendars;

  @override
  Future<List<CalendarEvent>> fetchTodayEvents({
    List<String>? calendarIds,
    bool use24HourClock = false,
  }) async {
    lastRequestedCalendarIds = calendarIds;
    lastUse24Hour = use24HourClock;
    if (!permissionGranted) return const [];
    final ids = calendarIds ?? calendars.map((c) => c.id).toList();
    return [
      for (final id in ids) ...?eventsByCalendar[id],
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('MyDay To-Do reminders schedule, reschedule, cancel, undo, and wipe on resetAll', () async {
    final notifications = _FakeNotificationService()..permissionGranted = false;
    final deps = await HomeBaseDependencies.inMemory(
      notificationService: notifications,
    );
    addTearDown(deps.dispose);

    final now = DateTime(2026, 12, 26, 10, 0);
    final vm = MyDayViewModel(
      repository: deps.myDayRepository,
      notificationService: notifications,
      nowProvider: () => now,
    );
    await vm.init();

    final reminder1 = DateTime(2026, 12, 26, 14, 0);
    vm.addTodo('Submit report', reminder: reminder1);
    await vm.flush();

    expect(notifications.requestPermissionCalls, 1);
    expect(await notifications.canScheduleExactAlarms(), isTrue);
    expect(await notifications.isIgnoringBatteryOptimizations(), isTrue);
    final todo = vm.todos.first;
    expect(notifications.scheduledTodos[todo.id]?.title, 'Submit report');
    expect(notifications.scheduledTodos[todo.id]?.triggerAt, reminder1);

    // Edit title -> reschedules with updated title.
    vm.updateTodo(id: todo.id, title: 'Submit final report');
    await vm.flush();
    expect(notifications.scheduledTodos[todo.id]?.title, 'Submit final report');

    // Mark completed -> cancels notification.
    vm.setTodoCompleted(todo.id, true);
    await vm.flush();
    expect(notifications.scheduledTodos.containsKey(todo.id), isFalse);

    // Uncomplete -> re-schedules future reminder.
    vm.setTodoCompleted(todo.id, false);
    await vm.flush();
    expect(notifications.scheduledTodos.containsKey(todo.id), isTrue);

    // Delete & undo -> cancels then re-schedules.
    vm.deleteTodo(todo.id);
    await vm.flush();
    expect(notifications.scheduledTodos.containsKey(todo.id), isFalse);

    vm.insertTodoAt(0, todo);
    await vm.flush();
    expect(notifications.scheduledTodos.containsKey(todo.id), isTrue);

    // Clear reminder -> cancels.
    vm.setTodoReminder(todo.id, null);
    await vm.flush();
    expect(notifications.scheduledTodos.containsKey(todo.id), isFalse);

    // Add another reminder, then resetAll -> cancels all notifications.
    vm.addTodo('Evening call', reminder: DateTime(2026, 12, 26, 19, 0));
    await vm.flush();
    expect(notifications.scheduledTodos.length, 1);

    await deps.resetAll();
    expect(notifications.cancelAllCount, 1);
    expect(notifications.scheduledTodos, isEmpty);
    vm.dispose();
  });

  test('Calendar Sync reads device events, filters by selectedCalendarIds, and persists selection', () async {
    final calendar = _FakeCalendarService();
    final deps = await HomeBaseDependencies.inMemory(calendarService: calendar);
    addTearDown(deps.dispose);

    final vms = await deps.createHydratedViewModels();

    // Initially disconnected -> 0 events.
    await vms.myDay.syncCalendarEvents(
      connected: vms.settings.settings.calendarSyncConnected,
      selectedCalendarIds: vms.settings.settings.selectedCalendarIds,
      use24HourClock: vms.settings.settings.use24HourClock,
    );
    expect(vms.myDay.events, isEmpty);

    // Connect with all calendars.
    vms.settings.toggleCalendarSync(true);
    await vms.myDay.syncCalendarEvents(
      connected: vms.settings.settings.calendarSyncConnected,
      selectedCalendarIds: vms.settings.settings.selectedCalendarIds,
      use24HourClock: vms.settings.settings.use24HourClock,
    );
    expect(vms.myDay.events.length, 2);

    // Filter to Work calendar only and verify persistence across restart + backup.
    vms.settings.setSelectedCalendarIds(['cal-work']);
    vms.settings.toggle24HourClock(true);
    await vms.flushAll();
    await vms.myDay.syncCalendarEvents(
      connected: vms.settings.settings.calendarSyncConnected,
      selectedCalendarIds: vms.settings.settings.selectedCalendarIds,
      use24HourClock: vms.settings.settings.use24HourClock,
    );
    expect(vms.myDay.events.map((e) => e.title), ['Standup']);
    expect(calendar.lastRequestedCalendarIds, ['cal-work']);
    expect(calendar.lastUse24Hour, isTrue);

    final exported = await deps.backupService.exportBackupJson();
    await deps.resetAll();
    await deps.backupService.importBackupJson(exported);
    await vms.reloadAll();
    expect(vms.settings.settings.calendarSyncConnected, isTrue);
    expect(vms.settings.settings.selectedCalendarIds, ['cal-work']);

    // Disconnect -> clears events.
    vms.settings.toggleCalendarSync(false);
    await vms.myDay.syncCalendarEvents(
      connected: vms.settings.settings.calendarSyncConnected,
      selectedCalendarIds: vms.settings.settings.selectedCalendarIds,
      use24HourClock: vms.settings.settings.use24HourClock,
    );
    expect(vms.myDay.events, isEmpty);
    vms.dispose();
  });

  test('Pomodoro manages ongoing notifications, Priority DND, and completion chime', () async {
    final notifications = _FakeNotificationService();
    final dnd = _FakeDndService();
    final chime = _FakeChimeService();
    final deps = await HomeBaseDependencies.inMemory(
      notificationService: notifications,
      dndService: dnd,
      chimeService: chime,
    );
    addTearDown(deps.dispose);

    String? selectedSoundUri = 'content://settings/system/notification_sound';
    var now = DateTime(2026, 12, 26, 12, 0, 0);
    final vm = PomodoroViewModel(
      repository: deps.pomodoroRepository,
      notificationService: notifications,
      dndService: dnd,
      chimeService: chime,
      chimeSoundUriProvider: () => selectedSoundUri,
      nowProvider: () => now,
    );
    await vm.init();

    // DND is off by default; enable it explicitly to test DND control.
    expect(vm.state.dndEnabled, isFalse);
    vm.setDnd(true);

    vm.updateTimerDurations(
      focusMinutes: 5,
      shortBreakMinutes: 2,
      longBreakMinutes: 10,
    );
    vm.startTimer();
    await vm.flush();

    expect(notifications.pomodoroOngoingActive, isTrue);
    expect(notifications.pomodoroChimeEnabled, isTrue);
    expect(notifications.pomodoroChimeUri, selectedSoundUri);
    expect(notifications.pomodoroRestoreDnd, isTrue);
    expect(dnd.focusDndActive, isTrue);
    expect(dnd.enableCalls, 1);

    // Pause -> cancels notifications and restores DND.
    vm.pauseTimer();
    await vm.flush();
    expect(notifications.pomodoroOngoingActive, isFalse);
    expect(dnd.focusDndActive, isFalse);
    expect(dnd.restoreCalls, greaterThanOrEqualTo(1));

    // Resume and let focus finish in foreground -> plays chime & restores DND.
    vm.startTimer();
    await vm.flush();
    expect(dnd.focusDndActive, isTrue);
    now = now.add(const Duration(minutes: 6));
    vm.syncFromClock();
    await vm.flush();

    expect(vm.state.hasCompletedSession, isTrue);
    expect(notifications.pomodoroOngoingActive, isFalse);
    expect(dnd.focusDndActive, isFalse);
    expect(chime.playCount, 1);
    expect(chime.lastSoundUri, selectedSoundUri);

    // Short Break should NOT enable Focus DND, and chime off suppresses chime.
    vm.selectMode(PomodoroMode.shortBreak);
    vm.setChime(false);
    final enableCallsBeforeBreak = dnd.enableCalls;
    vm.startTimer();
    await vm.flush();
    expect(dnd.enableCalls, enableCallsBeforeBreak);
    expect(dnd.focusDndActive, isFalse);
    expect(notifications.pomodoroRestoreDnd, isFalse);

    now = now.add(const Duration(minutes: 3));
    vm.syncFromClock();
    await vm.flush();
    expect(chime.playCount, 1); // unchanged because chime is disabled
    vm.dispose();
  });

  test('Workout duration timer plays selected device chime on completion unless muted', () async {
    final chime = _FakeChimeService();
    var now = DateTime(2026, 12, 26, 15, 0, 0);
    final vm = WorkoutViewModel(
      chimeService: chime,
      chimeSoundUriProvider: () => 'content://media/internal/audio/media/99',
      nowProvider: () => now,
    );

    vm.addExerciseToSplit(
      splitId: null,
      newSplitName: 'Core',
      scheduledWeekdays: [DateTime.saturday],
      exerciseName: 'Plank Hold',
      targetType: WorkoutTargetType.duration,
      targetLabel: '45s holds',
    );
    vm.startExercise(
      split: vm.workouts.first,
      exercise: vm.workouts.first.exercises.first,
    );

    // Pausing early does not chime.
    now = now.add(const Duration(seconds: 20));
    vm.togglePauseOrRestart();
    expect(chime.playCount, 0);

    // Resume and let countdown reach 0 -> plays selected device chime.
    vm.togglePauseOrRestart();
    now = now.add(const Duration(seconds: 30));
    vm.syncFromClock();
    expect(vm.isCountdownFinished, isTrue);
    expect(chime.playCount, 1);
    expect(chime.lastSoundUri, 'content://media/internal/audio/media/99');

    // Muting chime prevents chime on completion.
    vm.setChimeEnabled(false);
    vm.togglePauseOrRestart();
    now = now.add(const Duration(seconds: 50));
    vm.syncFromClock();
    expect(chime.playCount, 1);
    vm.dispose();
  });

  test('Settings persists selected chimeSoundUri and chimeSoundTitle across backup/reset', () async {
    final deps = await HomeBaseDependencies.inMemory();
    addTearDown(deps.dispose);

    final vms = await deps.createHydratedViewModels();
    vms.settings.setChimeSound(
      uri: 'content://media/internal/audio/media/77',
      title: 'Beryllium',
    );
    await vms.flushAll();

    final exported = await deps.backupService.exportBackupJson();
    await deps.resetAll();
    await vms.reloadAll();
    expect(vms.settings.settings.chimeSoundUri, isNull);
    expect(vms.settings.settings.chimeSoundTitle, 'Default device chime');

    await deps.backupService.importBackupJson(exported);
    await vms.reloadAll();
    expect(
      vms.settings.settings.chimeSoundUri,
      'content://media/internal/audio/media/77',
    );
    expect(vms.settings.settings.chimeSoundTitle, 'Beryllium');
    vms.dispose();
  });
}
