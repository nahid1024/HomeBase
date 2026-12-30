import 'package:drift/drift.dart' hide Column, isNotNull, isNull;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:homebase/app.dart';
import 'package:homebase/data/homebase_dependencies.dart';
import 'package:homebase/data/services/google_drive_auth_service.dart';
import 'package:homebase/data/services/google_drive_remote_store.dart';
import 'package:homebase/data/services/platform_services.dart';
import 'package:homebase/domain/models/app_settings.dart';
import 'package:homebase/domain/models/pomodoro_models.dart';
import 'package:homebase/domain/models/workout_models.dart';
import 'package:homebase/main.dart' show HomeBaseMultiViewRoot;
import 'package:homebase/ui/core/motion/app_motion.dart';
import 'package:homebase/ui/core/platform/macos_menu_bar_bridge.dart';
import 'package:homebase/ui/core/theme/app_themes.dart';
import 'package:homebase/ui/core/theme/app_typography.dart';
import 'package:homebase/ui/core/widgets/homebase_card.dart';
import 'package:homebase/ui/core/widgets/homebase_switch.dart';
import 'package:homebase/ui/features/homepage/views/homepage_view.dart';
import 'package:homebase/ui/features/pomodoro/view_models/pomodoro_view_model.dart';
import 'package:homebase/ui/features/settings/views/settings_view.dart';
import 'package:homebase/ui/features/workouts/view_models/workout_view_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestDriveAuthService implements GoogleDriveAuthService {
  _TestDriveAuthService();

  bool signedIn = false;

  @override
  bool get isSupported => true;

  @override
  Future<GoogleDriveAccount?> attemptLightweightRestore() async =>
      signedIn ? const GoogleDriveAccount(email: 'mac@example.com') : null;

  @override
  Future<GoogleDriveAccount?> signIn() async {
    signedIn = true;
    return const GoogleDriveAccount(email: 'mac@example.com');
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
  }

  @override
  Future<String?> getAccessToken({bool interactive = false}) async =>
      signedIn ? 'test-token' : null;

  @override
  Future<void> clearAccessToken(String accessToken) async {}
}

class _CountingRemoteStore extends InMemoryGoogleDriveRemoteStore {
  int fetchCount = 0;
  int uploadCount = 0;

  @override
  Future<RemoteSyncFile?> fetchSyncFile(String accessToken) {
    fetchCount += 1;
    return super.fetchSyncFile(accessToken);
  }

  @override
  Future<RemoteSyncFile> uploadSyncFile(
    String accessToken,
    String content, {
    String? existingFileId,
  }) {
    uploadCount += 1;
    return super.uploadSyncFile(
      accessToken,
      content,
      existingFileId: existingFileId,
    );
  }
}

class _SpyNotificationService extends NoopNotificationService {
  int getInitialDestinationCalls = 0;
  final List<void Function(String destination)?> registeredTapHandlers = [];
  String? stubbedInitialDestination;

  @override
  Future<String?> getInitialDestination() async {
    getInitialDestinationCalls += 1;
    return stubbedInitialDestination;
  }

  @override
  void setOnNotificationTap(void Function(String destination)? handler) {
    registeredTapHandlers.add(handler);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const shellChannel = MethodChannel(MacOsShellBridge.channelName);
  const codec = StandardMethodCodec();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  List<MethodCall> installMockShellChannel({
    Map<String, Object?> shellInfo = const <String, Object?>{
      'mainViewId': 0,
      'popoverViewId': 1,
    },
  }) {
    final recordedCalls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(shellChannel, (call) async {
      recordedCalls.add(call);
      if (call.method == 'getShellInfo') {
        return shellInfo;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(shellChannel, null);
    });
    return recordedCalls;
  }

  Future<void> dispatchNativeShellCall(String method, [Object? arguments]) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final ByteData encoded = codec.encodeMethodCall(
      MethodCall(method, arguments),
    );
    await messenger.handlePlatformMessage(
      MacOsShellBridge.channelName,
      encoded,
      (_) {},
    );
  }

  List<String?> timerUpdatesFrom(List<MethodCall> calls) {
    return [
      for (final call in calls)
        if (call.method == 'updateMenuBarTimer')
          (call.arguments as Map?)?['text'] as String?,
    ];
  }

  group('MacOsShellBridge & MenuBarTimerCoordinator', () {
    test('MacOsShellBridge invokes expected MethodChannel methods and parses shell info', () async {
      final calls = installMockShellChannel(
        shellInfo: const {'mainViewId': 0, 'popoverViewId': 42},
      );

      final info = await MacOsShellBridge.getShellInfo();
      expect(info, const MacOsShellInfo(mainViewId: 0, popoverViewId: 42));

      await MacOsShellBridge.openFullApp();
      await MacOsShellBridge.closePopover();
      await MacOsShellBridge.updateMenuBarTimer('12:34');
      await MacOsShellBridge.updateMenuBarTimer(null);

      expect(calls.map((c) => c.method).toList(), [
        'getShellInfo',
        'openFullApp',
        'closePopover',
        'updateMenuBarTimer',
        'updateMenuBarTimer',
      ]);
      expect(calls[3].arguments, {'text': '12:34'});
      expect(calls[4].arguments, {'text': null});
    });

    test('pauses persisted running Pomodoro on cold hydration and syncs immediately when running via reload', () async {
      final calls = installMockShellChannel();
      final now = DateTime(2026, 12, 29, 10, 0, 0);

      final deps = await HomeBaseDependencies.inMemory();
      addTearDown(deps.dispose);

      // Persist an active running Pomodoro prior to cold hydration (simulating app quit while running).
      await deps.pomodoroRepository.saveState(
        PomodoroState(
          mode: PomodoroMode.focus,
          remainingSeconds: 600,
          isRunning: true,
          targetEndTime: now.add(const Duration(minutes: 10, seconds: 5)),
        ),
      );

      final vms = await deps.createHydratedViewModels(nowProvider: () => now);
      addTearDown(vms.dispose);
      // Cold launch pauses any previously-running timer instead of continuing to run.
      expect(vms.pomodoro.state.isRunning, isFalse);
      expect(vms.pomodoro.state.targetEndTime, isNull);
      expect(vms.pomodoro.state.remainingSeconds, 605);

      // When a Pomodoro is already running (e.g., adopted via live sync reload),
      // MenuBarTimerCoordinator immediately pushes the active countdown text.
      await deps.pomodoroRepository.saveState(
        PomodoroState(
          mode: PomodoroMode.focus,
          remainingSeconds: 600,
          isRunning: true,
          targetEndTime: now.add(const Duration(minutes: 10, seconds: 5)),
        ),
      );
      await vms.pomodoro.reload();
      expect(vms.pomodoro.state.isRunning, isTrue);

      final coordinator = MenuBarTimerCoordinator(
        pomodoroViewModel: vms.pomodoro,
        workoutViewModel: vms.workout,
      );
      addTearDown(coordinator.dispose);

      expect(timerUpdatesFrom(calls), ['10:05']);
      expect(coordinator.lastSentTimerText, '10:05');
    });

    test('re-pushes active timer text when Swift sends onShellConfigured', () async {
      final calls = installMockShellChannel();
      final now = DateTime(2026, 12, 29, 10, 0, 0);

      final pomodoroVm = PomodoroViewModel(nowProvider: () => now);
      final workoutVm = WorkoutViewModel(nowProvider: () => now);
      addTearDown(pomodoroVm.dispose);
      addTearDown(workoutVm.dispose);

      final coordinator = MenuBarTimerCoordinator(
        pomodoroViewModel: pomodoroVm,
        workoutViewModel: workoutVm,
      );
      addTearDown(coordinator.dispose);

      expect(timerUpdatesFrom(calls), [null]);

      pomodoroVm.startTimer();
      expect(timerUpdatesFrom(calls), [null, '25:00']);

      // Normal non-forced sync with unchanged text is deduplicated.
      coordinator.syncNow();
      expect(timerUpdatesFrom(calls), [null, '25:00']);

      MacOsShellInfo? receivedInfo;
      void onConfigured(MacOsShellInfo info) {
        receivedInfo = info;
      }

      MacOsShellBridge.addShellConfiguredListener(onConfigured);
      addTearDown(
        () => MacOsShellBridge.removeShellConfiguredListener(onConfigured),
      );

      await dispatchNativeShellCall('onShellConfigured', {
        'mainViewId': 0,
        'popoverViewId': 7,
      });

      expect(receivedInfo, const MacOsShellInfo(mainViewId: 0, popoverViewId: 7));
      // Forced re-push sent the active timer text again.
      expect(timerUpdatesFrom(calls), [null, '25:00', '25:00']);
    });

    testWidgets('Pomodoro start -> 1s ticks -> pause/reset/skip/finish updates and clears menu bar timer', (
      tester,
    ) async {
      final calls = installMockShellChannel();
      final pomodoroVm = PomodoroViewModel();
      final workoutVm = WorkoutViewModel();
      addTearDown(pomodoroVm.dispose);
      addTearDown(workoutVm.dispose);

      final coordinator = MenuBarTimerCoordinator(
        pomodoroViewModel: pomodoroVm,
        workoutViewModel: workoutVm,
        listenToShellConfigured: false,
      );
      addTearDown(coordinator.dispose);

      expect(timerUpdatesFrom(calls), [null]);

      // Start -> 25:00, then tick 1s -> 24:59, 1s -> 24:58.
      pomodoroVm.startTimer();
      expect(timerUpdatesFrom(calls).last, '25:00');
      await tester.pump(const Duration(seconds: 1));
      expect(timerUpdatesFrom(calls).last, '24:59');
      await tester.pump(const Duration(seconds: 1));
      expect(timerUpdatesFrom(calls).last, '24:58');

      // Pause clears to null.
      pomodoroVm.pauseTimer();
      expect(timerUpdatesFrom(calls).last, isNull);

      // Resume -> Reset clears to null.
      pomodoroVm.startTimer();
      expect(timerUpdatesFrom(calls).last, '24:58');
      pomodoroVm.resetTimer();
      expect(timerUpdatesFrom(calls).last, isNull);

      // Start -> Skip clears to null.
      pomodoroVm.startTimer();
      expect(timerUpdatesFrom(calls).last, '25:00');
      pomodoroVm.skipSession();
      expect(timerUpdatesFrom(calls).last, isNull);

      // Start a 1m session and let it finish -> clears to null.
      pomodoroVm.updateTimerDurations(
        focusMinutes: 1,
        shortBreakMinutes: 1,
        longBreakMinutes: 1,
      );
      pomodoroVm.startTimer();
      expect(timerUpdatesFrom(calls).last, '01:00');
      await tester.pump(const Duration(seconds: 60));
      expect(pomodoroVm.state.hasCompletedSession, isTrue);
      expect(pomodoroVm.state.isRunning, isFalse);
      expect(timerUpdatesFrom(calls).last, isNull);
    });

    testWidgets('Workout duration timer emits MM:SS and clears on pause/finish/dismiss; sets/reps emits null', (
      tester,
    ) async {
      final calls = installMockShellChannel();
      final pomodoroVm = PomodoroViewModel();
      final workoutVm = WorkoutViewModel();
      addTearDown(pomodoroVm.dispose);
      addTearDown(workoutVm.dispose);

      workoutVm.addExerciseToSplit(
        splitId: null,
        newSplitName: 'Core & Upper',
        exerciseName: 'Bench Press',
        targetType: WorkoutTargetType.reps,
        targetLabel: '3 × 10 reps',
      );
      workoutVm.addExerciseToSplit(
        splitId: workoutVm.workouts.first.id,
        exerciseName: 'Plank Hold',
        targetType: WorkoutTargetType.duration,
        targetLabel: '45s holds',
      );

      final split = workoutVm.workouts.first;
      final setsExercise = split.exercises[0];
      final durationExercise = split.exercises[1];

      final coordinator = MenuBarTimerCoordinator(
        pomodoroViewModel: pomodoroVm,
        workoutViewModel: workoutVm,
        listenToShellConfigured: false,
      );
      addTearDown(coordinator.dispose);

      final baselineCount = calls.length;

      // Sets/reps workout -> isCountdown == false -> does not emit timer text.
      workoutVm.startExercise(split: split, exercise: setsExercise);
      expect(workoutVm.isCountdown, isFalse);
      expect(coordinator.currentTimerText, isNull);
      expect(calls.length, baselineCount); // deduplicated null
      workoutVm.dismissWorkout();

      // Duration workout -> emits 00:45 and counts down every second.
      workoutVm.startExercise(split: split, exercise: durationExercise);
      expect(workoutVm.isCountdown, isTrue);
      expect(workoutVm.isTimerRunning, isTrue);
      expect(timerUpdatesFrom(calls).last, '00:45');

      await tester.pump(const Duration(seconds: 1));
      expect(timerUpdatesFrom(calls).last, '00:44');
      await tester.pump(const Duration(seconds: 1));
      expect(timerUpdatesFrom(calls).last, '00:43');

      // Pause clears to null; resume restores 00:43.
      workoutVm.togglePauseOrRestart();
      expect(timerUpdatesFrom(calls).last, isNull);
      workoutVm.togglePauseOrRestart();
      expect(timerUpdatesFrom(calls).last, '00:43');

      // Finish clears to null.
      workoutVm.finishWorkout();
      expect(timerUpdatesFrom(calls).last, isNull);

      // Dismiss clears to null.
      workoutVm.startExercise(split: split, exercise: durationExercise);
      expect(timerUpdatesFrom(calls).last, '00:45');
      workoutVm.dismissWorkout();
      expect(timerUpdatesFrom(calls).last, isNull);

      // Reaching 0 clears to null.
      workoutVm.startExercise(split: split, exercise: durationExercise);
      await tester.pump(const Duration(seconds: 45));
      expect(workoutVm.isCountdownFinished, isTrue);
      expect(workoutVm.isTimerRunning, isFalse);
      expect(timerUpdatesFrom(calls).last, isNull);
    });

    testWidgets('Pomodoro takes priority over Workout timer and deduplicates consecutive identical values', (
      tester,
    ) async {
      final calls = installMockShellChannel();
      final pomodoroVm = PomodoroViewModel();
      final workoutVm = WorkoutViewModel();
      addTearDown(pomodoroVm.dispose);
      addTearDown(workoutVm.dispose);

      workoutVm.addExerciseToSplit(
        splitId: null,
        newSplitName: 'Core',
        exerciseName: 'Plank',
        targetType: WorkoutTargetType.duration,
        targetLabel: '45s',
      );

      final coordinator = MenuBarTimerCoordinator(
        pomodoroViewModel: pomodoroVm,
        workoutViewModel: workoutVm,
        listenToShellConfigured: false,
      );
      addTearDown(coordinator.dispose);

      // Start workout first -> 00:45.
      workoutVm.startExercise(
        split: workoutVm.workouts.first,
        exercise: workoutVm.workouts.first.exercises.first,
      );
      expect(timerUpdatesFrom(calls), [null, '00:45']);

      // Start Pomodoro while workout is running -> Pomodoro wins (25:00).
      pomodoroVm.startTimer();
      expect(timerUpdatesFrom(calls), [null, '00:45', '25:00']);

      // Triggering an unrelated workout notification (while Pomodoro stays at 25:00)
      // must be deduplicated without sending a duplicate '25:00' or '00:45'.
      final countBeforeExtraWorkoutNotify = calls.length;
      workoutVm.setChimeEnabled(false);
      expect(calls.length, countBeforeExtraWorkoutNotify);

      // Advance 1s: Pomodoro ticks to 24:59, workout ticks to 00:44; only 24:59 is sent.
      await tester.pump(const Duration(seconds: 1));
      expect(timerUpdatesFrom(calls).last, '24:59');
      expect(timerUpdatesFrom(calls).where((t) => t == '00:44'), isEmpty);

      // Pausing Pomodoro falls back to the still-running Workout countdown (00:44).
      pomodoroVm.pauseTimer();
      expect(timerUpdatesFrom(calls).last, '00:44');

      // Stopping Workout clears menu bar timer to null.
      workoutVm.dismissWorkout();
      expect(timerUpdatesFrom(calls).last, isNull);
    });

    testWidgets('MacOsShellBridge.quitApp invokes quitApp on native channel', (
      tester,
    ) async {
      final calls = installMockShellChannel();
      await MacOsShellBridge.quitApp();
      expect(calls.where((c) => c.method == 'quitApp').length, 1);
    });
  });

  group('Compact Menu Bar View (390 x 680)', () {
    Future<({HomeBaseDependencies deps, HomeBaseViewModels vms})>
    createTestAppModels({_SpyNotificationService? notificationService}) async {
      final deps = await HomeBaseDependencies.inMemory(
        notificationService: notificationService,
      );
      addTearDown(deps.dispose);
      final vms = await deps.createHydratedViewModels();
      addTearDown(vms.dispose);
      return (deps: deps, vms: vms);
    }

    void configureCompactSurface(WidgetTester tester) {
      tester.view.physicalSize = const Size(390, 680);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    List<FlutterErrorDetails> captureFlutterErrors() {
      final captured = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        captured.add(details);
      };
      addTearDown(() {
        FlutterError.onError = previousOnError;
      });
      return captured;
    }

    Future<void> openDrawer(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.menu).first);
      await tester.pumpAndSettle();
    }

    testWidgets('traverses all 6 screens at 390x680 with zero overflows and working Open Full App and Quit buttons', (
      tester,
    ) async {
      configureCompactSurface(tester);
      final flutterErrors = captureFlutterErrors();
      final models = await createTestAppModels();
      var openFullAppCount = 0;
      var quitAppCount = 0;

      await tester.pumpWidget(
        HomeBaseApp(
          dependencies: models.deps,
          viewModels: models.vms,
          isCompactMenuBarView: true,
          onOpenFullApp: () => openFullAppCount += 1,
          onQuitApp: () => quitAppCount += 1,
        ),
      );
      await tester.pumpAndSettle();

      // Homepage renders compact Open Full App & Quit buttons in AppBar.
      expect(find.text('HomeBase'), findsOneWidget);
      final appBarOpenBtn = find.byKey(const Key('open-full-app-button'));
      final appBarQuitBtn = find.byKey(const Key('quit-app-button'));
      expect(appBarOpenBtn, findsOneWidget);
      expect(appBarQuitBtn, findsOneWidget);
      await tester.tap(appBarOpenBtn);
      await tester.pumpAndSettle();
      expect(openFullAppCount, 1);
      await tester.tap(appBarQuitBtn);
      await tester.pumpAndSettle();
      expect(quitAppCount, 1);

      // Drawer shows Open Full App & Quit HomeBase tiles and invokes callbacks when tapped.
      await openDrawer(tester);
      final drawerOpenBtn = find.byKey(const Key('drawer-open-full-app-button'));
      final drawerQuitBtn = find.byKey(const Key('drawer-quit-app-button'));
      expect(drawerOpenBtn, findsOneWidget);
      expect(drawerQuitBtn, findsOneWidget);
      await tester.tap(drawerOpenBtn);
      await tester.pumpAndSettle();
      expect(openFullAppCount, 2);
      expect(find.byType(Drawer), findsNothing);

      await openDrawer(tester);
      await tester.tap(find.byKey(const Key('drawer-quit-app-button')));
      await tester.pumpAndSettle();
      expect(quitAppCount, 2);
      expect(find.byType(Drawer), findsNothing);

      // Traverse all remaining destinations via the drawer.
      const destinations = <(String drawerLabel, String expectedTitle)>[
        ('MyDay', 'MyDay'),
        ('Pomodoro Timer', 'Pomodoro Timer'),
        ('Expense Tracker', 'Expense Tracker'),
        ('Workout Tracker', 'Workout Tracker'),
        ('Settings', 'Settings'),
        ('Homepage', 'HomeBase'),
      ];

      for (final (drawerLabel, expectedTitle) in destinations) {
        await openDrawer(tester);
        await tester.tap(
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text(drawerLabel),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(expectedTitle), findsWidgets);
        expect(find.byKey(const Key('open-full-app-button')), findsOneWidget);
        expect(find.byKey(const Key('quit-app-button')), findsOneWidget);
      }

      expect(
        flutterErrors,
        isEmpty,
        reason: flutterErrors.map((e) => e.exceptionAsString()).join('\n'),
      );
    });

    testWidgets('compact view does not overwrite or clear NotificationService tap handler on init/dispose', (
      tester,
    ) async {
      configureCompactSurface(tester);
      final spyNotifications = _SpyNotificationService()
        ..stubbedInitialDestination = 'pomodoro';
      final models = await createTestAppModels(
        notificationService: spyNotifications,
      );

      // Primary app registers tap handler and checks initial destination once.
      await tester.pumpWidget(
        HomeBaseApp(
          dependencies: models.deps,
          viewModels: models.vms,
          isCompactMenuBarView: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(spyNotifications.getInitialDestinationCalls, 1);
      expect(spyNotifications.registeredTapHandlers.length, 1);
      expect(spyNotifications.registeredTapHandlers.single, isNotNull);

      // Unmount primary -> primary dispose clears tap handler to null.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(spyNotifications.registeredTapHandlers.length, 2);
      expect(spyNotifications.registeredTapHandlers.last, isNull);

      // Mount compact view and then unmount it -> never calls getInitialDestination
      // and never overwrites or clears setOnNotificationTap.
      await tester.pumpWidget(
        HomeBaseApp(
          key: const ValueKey<String>('compact-only'),
          dependencies: models.deps,
          viewModels: models.vms,
          isCompactMenuBarView: true,
          onOpenFullApp: () {},
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      expect(spyNotifications.getInitialDestinationCalls, 1);
      expect(spyNotifications.registeredTapHandlers.length, 2);
    });

    testWidgets('Escape closes popover only at compact root and preserves HomeBaseApp default constructor', (
      tester,
    ) async {
      configureCompactSurface(tester);
      final calls = installMockShellChannel();
      final models = await createTestAppModels();

      await tester.pumpWidget(
        HomeBaseApp(
          dependencies: models.deps,
          viewModels: models.vms,
          isCompactMenuBarView: true,
          onOpenFullApp: () {},
        ),
      );
      await tester.pumpAndSettle();

      // Navigate to a pushed destination route -> Escape should NOT invoke closePopover.
      await tester.tap(find.text('MyDay'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        calls.where((c) => c.method == 'closePopover'),
        isEmpty,
      );

      // Return to root Homepage -> Escape invokes MacOsShellBridge.closePopover.
      await openDrawer(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Homepage'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        calls.where((c) => c.method == 'closePopover').length,
        1,
      );

      // Verify default constructor compatibility and non-compact omission.
      await tester.pumpWidget(const HomeBaseApp());
      await tester.pumpAndSettle();
      expect(find.text('HomeBase'), findsOneWidget);
      expect(find.byKey(const Key('open-full-app-button')), findsNothing);
      expect(find.byKey(const Key('quit-app-button')), findsNothing);
      expect(find.byKey(const Key('drawer-quit-app-button')), findsNothing);
    });

    testWidgets('HomeBaseMultiViewRoot skips zero-sized views and mounts non-empty views', (
      tester,
    ) async {
      installMockShellChannel();
      final models = await createTestAppModels();

      // Zero-size view -> skipped cleanly without mounting HomeBaseApp.
      tester.view.physicalSize = Size.zero;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        HomeBaseMultiViewRoot(
          dependencies: models.deps,
          viewModels: models.vms,
        ),
        wrapWithView: false,
      );
      await tester.pump();
      expect(find.byType(HomeBaseApp), findsNothing);

      // Non-empty size -> mounts HomeBaseApp inside View keyed by viewId.
      tester.view.physicalSize = const Size(980, 740);
      await tester.pumpAndSettle();
      expect(find.byType(HomeBaseApp), findsOneWidget);
      expect(find.byKey(const Key('desktop-sidebar')), findsOneWidget);
    });
  });

  group('Desktop Docked Sidebar', () {
    Future<({HomeBaseDependencies deps, HomeBaseViewModels vms})>
    createDesktopModels() async {
      final deps = await HomeBaseDependencies.inMemory();
      addTearDown(deps.dispose);
      final vms = await deps.createHydratedViewModels();
      addTearDown(vms.dispose);
      return (deps: deps, vms: vms);
    }

    testWidgets(
      'keeps sidebar open by default at 980x740 across navigation, supports collapse/expand, and adapts to narrow width',
      (tester) async {
        tester.view.physicalSize = const Size(980, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final models = await createDesktopModels();
        await tester.pumpWidget(
          HomeBaseApp(
            dependencies: models.deps,
            viewModels: models.vms,
            isCompactMenuBarView: false,
          ),
        );
        await tester.pumpAndSettle();

        // Sidebar is open by default on wide desktop; redundant menu button is hidden.
        final sidebarFinder = find.byKey(const Key('desktop-sidebar'));
        expect(sidebarFinder, findsOneWidget);
        expect(find.byKey(const Key('sidebar-expand-button')), findsNothing);

        // Navigate via docked sidebar across screens -> sidebar stays open.
        await tester.tap(
          find.descendant(of: sidebarFinder, matching: find.text('MyDay')),
        );
        await tester.pumpAndSettle();
        expect(sidebarFinder, findsOneWidget);
        expect(find.text('My Routine'), findsWidgets);

        await tester.tap(
          find.descendant(of: sidebarFinder, matching: find.text('Settings')),
        );
        await tester.pumpAndSettle();
        expect(sidebarFinder, findsOneWidget);
        expect(find.text('Forest Sage'), findsOneWidget);

        // Collapse sidebar -> hides sidebar and shows expand button in app bar.
        await tester.tap(find.byKey(const Key('sidebar-collapse-button')));
        await tester.pumpAndSettle();
        expect(sidebarFinder, findsNothing);
        expect(find.byKey(const Key('sidebar-expand-button')), findsOneWidget);

        // Reopen sidebar -> restores docked sidebar.
        await tester.tap(find.byKey(const Key('sidebar-expand-button')));
        await tester.pumpAndSettle();
        expect(sidebarFinder, findsOneWidget);
        expect(find.byKey(const Key('sidebar-expand-button')), findsNothing);

        // Narrow below breakpoint -> falls back to closed-by-default modal Drawer.
        tester.view.physicalSize = const Size(520, 680);
        await tester.pumpAndSettle();
        expect(sidebarFinder, findsNothing);
        expect(find.byIcon(Icons.menu), findsOneWidget);
      },
    );
  });

  group('macOS Menu Bar & Launch Behavior Settings + Cloud Sync UI', () {
    testWidgets(
      'turning Menu Bar Icon OFF disables Launch in Menu Bar with helper hint and resets to Open Full App',
      (tester) async {
        tester.view.physicalSize = const Size(820, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final deps = await HomeBaseDependencies.inMemory(
          googleDriveAuthService: _TestDriveAuthService(),
          googleDriveRemoteStore: InMemoryGoogleDriveRemoteStore(),
        );
        addTearDown(deps.dispose);
        final vms = await deps.createHydratedViewModels();
        addTearDown(vms.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SettingsView(
                viewModel: vms.settings,
                myDayViewModel: vms.myDay,
                pomodoroViewModel: vms.pomodoro,
                syncController: vms.syncController,
                onExportBackup: () async => '{}',
                onImportBackup: (_) async {},
                onResetAll: () async {},
                showDesktopSettingsOverride: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final launchMenuBarTile = find.byKey(
          const Key('launch-behavior-menu-bar'),
        );
        await tester.ensureVisible(launchMenuBarTile);
        await tester.pumpAndSettle();

        // Initially Menu Bar Icon is ON -> can select Launch in Menu Bar.
        expect(
          find.byKey(const Key('launch-behavior-menubar-disabled-hint')),
          findsNothing,
        );
        await tester.tap(launchMenuBarTile);
        await tester.pumpAndSettle();
        expect(
          vms.settings.settings.launchBehavior,
          MacOsLaunchBehavior.menuBarOnly,
        );

        // Turn Menu Bar Icon OFF.
        final toggleFinder = find.descendant(
          of: find.byKey(const Key('macos-menubar-toggle')),
          matching: find.byType(HomeBaseSwitch),
        );
        await tester.ensureVisible(toggleFinder);
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();

        expect(vms.settings.settings.menuBarIconEnabled, isFalse);
        expect(
          vms.settings.settings.effectiveLaunchBehavior,
          MacOsLaunchBehavior.fullApp,
        );
        expect(
          find.byKey(const Key('launch-behavior-menubar-disabled-hint')),
          findsOneWidget,
        );
        expect(
          find.text('Turn on Menu Bar Icon to use this option'),
          findsOneWidget,
        );

        // Tapping disabled Launch in Menu Bar is a no-op.
        await tester.ensureVisible(launchMenuBarTile);
        await tester.tap(launchMenuBarTile);
        await tester.pumpAndSettle();
        expect(
          vms.settings.settings.launchBehavior,
          MacOsLaunchBehavior.fullApp,
        );

        // Turn Menu Bar Icon back ON -> hint disappears and Launch in Menu Bar works again.
        await tester.ensureVisible(toggleFinder);
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('launch-behavior-menubar-disabled-hint')),
          findsNothing,
        );
        await tester.ensureVisible(launchMenuBarTile);
        await tester.tap(launchMenuBarTile);
        await tester.pumpAndSettle();
        expect(
          vms.settings.settings.launchBehavior,
          MacOsLaunchBehavior.menuBarOnly,
        );
      },
    );

    testWidgets(
      'HomeBaseMultiViewRoot propagates menu bar & launch behavior changes over MethodChannel',
      (tester) async {
        final calls = installMockShellChannel();
        final deps = await HomeBaseDependencies.inMemory();
        addTearDown(deps.dispose);
        final vms = await deps.createHydratedViewModels();
        addTearDown(vms.dispose);

        tester.view.physicalSize = const Size(980, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          HomeBaseMultiViewRoot(dependencies: deps, viewModels: vms),
          wrapWithView: false,
        );
        await tester.pumpAndSettle();

        vms.settings.setLaunchBehavior(MacOsLaunchBehavior.menuBarOnly);
        await tester.pump();
        vms.settings.setMenuBarIconEnabled(false);
        await tester.pump();

        final menuBarCalls = [
          for (final c in calls)
            if (c.method == 'setMenuBarEnabled') c.arguments,
        ];
        final launchCalls = [
          for (final c in calls)
            if (c.method == 'setLaunchBehavior') c.arguments,
        ];
        expect(menuBarCalls, contains(equals({'enabled': false})));
        expect(launchCalls, contains(equals({'mode': 'menuBarOnly'})));
        expect(launchCalls.last, equals({'mode': 'fullApp'}));
      },
    );

    testWidgets(
      'SettingsView Cloud Sync card connects, syncs now, and disconnects cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(480, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final authService = _TestDriveAuthService();
        final remoteStore = InMemoryGoogleDriveRemoteStore();
        final deps = await HomeBaseDependencies.inMemory(
          googleDriveAuthService: authService,
          googleDriveRemoteStore: remoteStore,
        );
        addTearDown(deps.dispose);
        final vms = await deps.createHydratedViewModels();
        addTearDown(vms.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SettingsView(
                viewModel: vms.settings,
                myDayViewModel: vms.myDay,
                pomodoroViewModel: vms.pomodoro,
                syncController: vms.syncController,
                onExportBackup: () async => '{}',
                onImportBackup: (_) async {},
                onResetAll: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final connectBtn = find.byKey(const Key('google-drive-connect-button'));
        await tester.ensureVisible(connectBtn);
        await tester.tap(connectBtn);
        await tester.pumpAndSettle();

        expect(vms.syncController!.isConnected, isTrue);
        expect(find.textContaining('mac@example.com'), findsOneWidget);
        expect(
          find.byKey(const Key('google-drive-sync-now-button')),
          findsOneWidget,
        );

        final disconnectBtn = find.byKey(
          const Key('google-drive-disconnect-button'),
        );
        await tester.ensureVisible(disconnectBtn);
        await tester.tap(disconnectBtn);
        await tester.pumpAndSettle();

        expect(vms.syncController!.isConnected, isFalse);
        expect(
          find.byKey(const Key('google-drive-connect-button')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SettingsView Auto-Sync Interval picker updates local cadence at 390x680 without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 680);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final flutterErrors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) => flutterErrors.add(details);
        addTearDown(() => FlutterError.onError = prevOnError);

        final deps = await HomeBaseDependencies.inMemory(
          googleDriveAuthService: _TestDriveAuthService(),
          googleDriveRemoteStore: InMemoryGoogleDriveRemoteStore(),
        );
        addTearDown(deps.dispose);
        final vms = await deps.createHydratedViewModels();
        addTearDown(vms.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SettingsView(
                viewModel: vms.settings,
                myDayViewModel: vms.myDay,
                pomodoroViewModel: vms.pomodoro,
                syncController: vms.syncController,
                onExportBackup: () async => '{}',
                onImportBackup: (_) async {},
                onResetAll: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final intervalRow = find.byKey(const Key('sync-interval-row'));
        await tester.ensureVisible(intervalRow);
        await tester.pumpAndSettle();
        expect(intervalRow, findsOneWidget);
        expect(find.text('Every 15 min'), findsOneWidget);

        await tester.tap(intervalRow);
        await tester.pumpAndSettle();

        final oneMinOption = find.byKey(const Key('sync-interval-option-1'));
        expect(oneMinOption, findsOneWidget);
        await tester.tap(oneMinOption);
        await tester.pumpAndSettle();

        expect(vms.settings.settings.syncIntervalMinutes, 1);
        expect(
          vms.syncController!.periodicInterval,
          const Duration(minutes: 1),
        );
        expect(find.text('Every 1 min'), findsOneWidget);
        expect(
          flutterErrors,
          isEmpty,
          reason: flutterErrors.map((e) => e.exceptionAsString()).join('\n'),
        );
      },
    );

    testWidgets(
      'HomepageView pull-to-refresh triggers Google Drive sync',
      (tester) async {
        tester.view.physicalSize = const Size(420, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final authService = _TestDriveAuthService();
        final remoteStore = InMemoryGoogleDriveRemoteStore();
        final deps = await HomeBaseDependencies.inMemory(
          googleDriveAuthService: authService,
          googleDriveRemoteStore: remoteStore,
        );
        addTearDown(deps.dispose);
        final vms = await deps.createHydratedViewModels();
        addTearDown(vms.dispose);

        await vms.syncController!.connect();
        remoteStore.clear();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HomepageView(
                myDayViewModel: vms.myDay,
                pomodoroViewModel: vms.pomodoro,
                expenseViewModel: vms.expense,
                workoutViewModel: vms.workout,
                settingsViewModel: vms.settings,
                syncController: vms.syncController,
                onNavigate: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.fling(
          find.byType(SingleChildScrollView),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();

        expect(remoteStore.currentFile, isNotNull);
      },
    );

    testWidgets(
      'HomeBaseApp syncs on launch but does not re-sync on window focus resume',
      (tester) async {
        tester.view.physicalSize = const Size(980, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({
          'hb.sync.enabled': true,
          'hb.sync.accountEmail': 'mac@example.com',
        });

        final authService = _TestDriveAuthService()..signedIn = true;
        final remoteStore = _CountingRemoteStore();
        final deps = await HomeBaseDependencies.inMemory(
          googleDriveAuthService: authService,
          googleDriveRemoteStore: remoteStore,
        );
        addTearDown(deps.dispose);
        final vms = await deps.createHydratedViewModels();
        addTearDown(vms.dispose);

        await tester.pumpWidget(
          HomeBaseApp(dependencies: deps, viewModels: vms),
        );
        await tester.pumpAndSettle();

        // Launch initialization performed the initial Drive sync.
        expect(remoteStore.fetchCount, 1);
        expect(remoteStore.uploadCount, 1);

        // Defocusing and re-focusing the already-launched window must not
        // trigger additional Google Drive requests.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(remoteStore.fetchCount, 1);
        expect(remoteStore.uploadCount, 1);
      },
    );

    testWidgets(
      'PlatformDndService is supported on macOS and forwards DND channel methods',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        final dndCalls = <String>[];
        const dndChannel = MethodChannel('com.homebase.homebase/dnd');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          dndChannel,
          (call) async {
            dndCalls.add(call.method);
            return switch (call.method) {
              'hasPolicyAccess' => true,
              'enableFocusDnd' => true,
              _ => null,
            };
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            dndChannel,
            null,
          );
        });

        const service = PlatformDndService();
        expect(service.isSupported, isTrue);
        expect(await service.hasPolicyAccess(), isTrue);
        await service.openPolicyAccessSettings();
        expect(await service.enableFocusDnd(), isTrue);
        await service.restorePreviousDnd();

        expect(dndCalls, [
          'hasPolicyAccess',
          'openPolicyAccessSettings',
          'enableFocusDnd',
          'restorePreviousDnd',
        ]);
      },
    );

    testWidgets(
      'macOS Pomodoro hides Keep Screen On option while keeping DND toggle and prompting when DND shortcut is missing',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        final dndCalls = <String>[];
        const dndChannel = MethodChannel('com.homebase.homebase/dnd');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          dndChannel,
          (call) async {
            dndCalls.add(call.method);
            return switch (call.method) {
              'hasPolicyAccess' => false,
              'enableFocusDnd' => false,
              _ => null,
            };
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            dndChannel,
            null,
          );
        });

        final deps = await HomeBaseDependencies.inMemory(
          dndService: const PlatformDndService(),
        );
        addTearDown(deps.dispose);
        final vms = await deps.createHydratedViewModels();
        addTearDown(vms.dispose);

        await tester.binding.setSurfaceSize(const Size(1100, 820));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          HomeBaseApp(dependencies: deps, viewModels: vms),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Pomodoro Timer').first);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Start Focus'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start Focus'));
        await tester.pumpAndSettle();

        // Keep Screen On must not appear on macOS, while DND pill remains visible.
        expect(find.byKey(const Key('pomodoro-wakelock-button')), findsNothing);
        expect(find.text('Keep Screen On'), findsNothing);
        expect(find.byKey(const Key('pomodoro-dnd-button')), findsOneWidget);

        // Tapping DND Off on macOS without shortcut prompts to install shortcut.
        await tester.tap(find.byKey(const Key('pomodoro-dnd-button')));
        await tester.pumpAndSettle();
        expect(find.text('Set Up macOS Do Not Disturb?'), findsOneWidget);
        await tester.tap(find.text('Install Shortcut'));
        await tester.pumpAndSettle();
        expect(dndCalls, contains('openPolicyAccessSettings'));

        // Pause and close active overlay cleanly.
        await tester.tap(find.byTooltip('Minimize focus timer'));
        await tester.pumpAndSettle();
      },
    );

    test(
      'Pomodoro retries Focus DND on syncFromClock after shortcut setup succeeds, without re-triggering once applied',
      () async {
        var now = DateTime(2026, 12, 29, 12, 0, 0);
        var shortcutInstalled = false;
        var enableAttempts = 0;
        var restoreCalls = 0;

        final dnd = _CallbackDndService(
          onEnable: () async {
            enableAttempts += 1;
            return shortcutInstalled;
          },
          onRestore: () async {
            restoreCalls += 1;
          },
        );

        final deps = await HomeBaseDependencies.inMemory(
          dndService: dnd,
          nowProvider: () => now,
        );
        addTearDown(deps.dispose);

        final vm = PomodoroViewModel(
          repository: deps.pomodoroRepository,
          dndService: dnd,
          nowProvider: () => now,
        );
        addTearDown(vm.dispose);
        await vm.init();

        vm.setDnd(true);
        vm.startTimer();
        await vm.flush();
        expect(enableAttempts, 1);

        // User installs shortcut and switches back to HomeBase -> syncFromClock retries DND.
        shortcutInstalled = true;
        now = now.add(const Duration(seconds: 10));
        vm.syncFromClock();
        await vm.flush();
        expect(enableAttempts, 2);

        // Subsequent resumes must not spam enableFocusDnd once already applied.
        now = now.add(const Duration(seconds: 10));
        vm.syncFromClock();
        await vm.flush();
        expect(enableAttempts, 2);

        // Pausing restores DND.
        vm.pauseTimer();
        await vm.flush();
        expect(restoreCalls, greaterThanOrEqualTo(1));
      },
    );

    test(
      'Cold launch with persisted running state and 0 remaining past targetEndTime resets paused remaining to totalSeconds',
      () async {
        var now = DateTime(2026, 12, 29, 12, 0, 0);
        final deps = await HomeBaseDependencies.inMemory(
          nowProvider: () => now,
        );
        addTearDown(deps.dispose);

        await deps.pomodoroRepository.saveState(
          PomodoroState(
            focusMinutes: 25,
            remainingSeconds: 0,
            isRunning: true,
            targetEndTime: now.subtract(const Duration(minutes: 5)),
          ),
        );

        final vm = PomodoroViewModel(
          repository: deps.pomodoroRepository,
          nowProvider: () => now,
        );
        addTearDown(vm.dispose);
        await vm.init();

        expect(vm.state.isRunning, isFalse);
        expect(vm.state.targetEndTime, isNull);
        expect(vm.state.remainingSeconds, 25 * 60);
      },
    );

    testWidgets(
      'Dual-view macOS app (main + compact popover) handles AppLifecycleState.resumed only once without duplicate DND calls',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        var enableCalls = 0;
        final dnd = _CallbackDndService(
          onEnable: () async {
            enableCalls += 1;
            return false;
          },
          onRestore: () async {},
        );

        final deps = await HomeBaseDependencies.inMemory(dndService: dnd);
        addTearDown(deps.dispose);
        final vms = await deps.createHydratedViewModels();
        addTearDown(vms.dispose);

        vms.pomodoro.setDnd(true);
        vms.pomodoro.startTimer();
        await vms.pomodoro.flush();
        expect(enableCalls, 1);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(
              children: [
                HomeBaseApp(
                  dependencies: deps,
                  viewModels: vms,
                  isCompactMenuBarView: false,
                ),
                HomeBaseApp(
                  dependencies: deps,
                  viewModels: vms,
                  isCompactMenuBarView: true,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Simulate macOS app becoming active again.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        await vms.pomodoro.flush();

        // Only the main HomeBaseApp should retry enableFocusDnd (once, not twice).
        expect(enableCalls, 2);
      },
    );

    testWidgets(
      'macOS Workout active overlay hides Keep Display On while keeping Chime toggle',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        final deps = await HomeBaseDependencies.inMemory();
        addTearDown(deps.dispose);
        final vms = await deps.createHydratedViewModels();
        addTearDown(vms.dispose);

        vms.workout.addExerciseToSplit(
          splitId: null,
          newSplitName: 'Core',
          exerciseName: 'Plank',
          targetType: WorkoutTargetType.duration,
          targetLabel: '45s',
        );

        await tester.binding.setSurfaceSize(const Size(1100, 820));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          HomeBaseApp(dependencies: deps, viewModels: vms),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Workout Tracker').first);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Core'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Plank').last);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('workout-radial-timer')), findsOneWidget);
        expect(find.byKey(const Key('keep-display-on-button')), findsNothing);
        expect(find.text('Keep Display On'), findsNothing);
        expect(find.byKey(const Key('workout-chime-toggle-button')), findsOneWidget);

        await tester.tap(find.byTooltip('Minimize workout'));
        await tester.pumpAndSettle();
      },
    );

    test(
      'macOS enables DND in shortBreak and longBreak while Android keeps DND focus-only',
      () async {
        final now = DateTime(2026, 12, 30, 12, 0, 0);

        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        var macEnableCalls = 0;
        var macRestoreCalls = 0;
        final macDnd = _CallbackDndService(
          onEnable: () async {
            macEnableCalls += 1;
            return true;
          },
          onRestore: () async {
            macRestoreCalls += 1;
          },
        );
        final macVm = PomodoroViewModel(
          dndService: macDnd,
          nowProvider: () => now,
        );
        addTearDown(macVm.dispose);

        // Start shortBreak with DND off, then toggle DND On -> should enable DND.
        macVm.selectMode(PomodoroMode.shortBreak);
        macVm.setDnd(false);
        macVm.startTimer();
        await macVm.flush();
        expect(macEnableCalls, 0);

        macVm.setDnd(true);
        await macVm.flush();
        expect(macEnableCalls, 1);

        // Toggling DND Off or pausing during shortBreak restores previous DND.
        final restoresBeforeDisable = macRestoreCalls;
        macVm.setDnd(false);
        await macVm.flush();
        expect(macRestoreCalls, restoresBeforeDisable + 1);

        macVm.setDnd(true);
        await macVm.flush();
        expect(macEnableCalls, 2);

        macVm.pauseTimer();
        await macVm.flush();
        expect(macRestoreCalls, restoresBeforeDisable + 2);

        // Long break also enables DND when running on macOS.
        macVm.selectMode(PomodoroMode.longBreak);
        macVm.setDnd(true);
        macVm.startTimer();
        await macVm.flush();
        expect(macEnableCalls, 3);
        macVm.pauseTimer();
        await macVm.flush();

        // Android keeps DND restricted to focus mode only.
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        var androidEnableCalls = 0;
        var androidRestoreCalls = 0;
        final androidDnd = _CallbackDndService(
          onEnable: () async {
            androidEnableCalls += 1;
            return true;
          },
          onRestore: () async {
            androidRestoreCalls += 1;
          },
        );
        final androidVm = PomodoroViewModel(
          dndService: androidDnd,
          nowProvider: () => now,
        );
        addTearDown(androidVm.dispose);

        androidVm.selectMode(PomodoroMode.shortBreak);
        androidVm.setDnd(true);
        androidVm.startTimer();
        await androidVm.flush();
        expect(androidEnableCalls, 0);
        expect(androidRestoreCalls, greaterThanOrEqualTo(1));

        androidVm.selectMode(PomodoroMode.focus);
        androidVm.startTimer();
        await androidVm.flush();
        expect(androidEnableCalls, 1);
        androidVm.pauseTimer();
        await androidVm.flush();
      },
    );

    testWidgets(
      'macOS dialogs and bottom sheets constrain width on wide desktop windows',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        late BuildContext rootContext;
        await tester.pumpWidget(
          MaterialApp(
            theme: HomeBaseThemes.presets.first.buildTheme(),
            home: Builder(
              builder: (context) {
                rootContext = context;
                return const Scaffold(body: SizedBox.expand());
              },
            ),
          ),
        );

        showHomeBaseDialog<void>(
          context: rootContext,
          builder: (_) => const AlertDialog(
            key: Key('mac-test-dialog'),
            title: Text('Confirm Action'),
            content: Text(
              'A long explanation that should wrap neatly instead of stretching across the entire desktop window.',
            ),
          ),
        );
        await tester.pumpAndSettle();

        final dialogSize = tester.getSize(find.byKey(const Key('mac-test-dialog')));
        expect(dialogSize.width, lessThanOrEqualTo(480));

        Navigator.of(rootContext, rootNavigator: true).pop();
        await tester.pumpAndSettle();

        showHomeBaseBottomSheet<void>(
          context: rootContext,
          builder: (_) => const SizedBox(
            key: Key('mac-test-sheet-body'),
            width: double.infinity,
            height: 120,
          ),
        );
        await tester.pumpAndSettle();

        final sheetSize = tester.getSize(find.byKey(const Key('mac-test-sheet-body')));
        expect(sheetSize.width, lessThanOrEqualTo(460));
      },
    );

    test(
      'HomeBaseTypography resolves lighter font weights on macOS while keeping Android weights unchanged',
      () {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        expect(HomeBaseTypography.headlineLg().fontWeight, FontWeight.w500);
        expect(HomeBaseTypography.titleMd().fontWeight, FontWeight.w500);
        expect(HomeBaseTypography.labelMd().fontWeight, FontWeight.w400);
        expect(HomeBaseTypography.monoLg().fontWeight, FontWeight.w400);

        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        expect(HomeBaseTypography.headlineLg().fontWeight, FontWeight.w700);
        expect(HomeBaseTypography.titleMd().fontWeight, FontWeight.w600);
        expect(HomeBaseTypography.labelMd().fontWeight, FontWeight.w600);
        expect(HomeBaseTypography.monoLg().fontWeight, FontWeight.w600);
      },
    );

    testWidgets(
      'macOS theme buttons, HomeBaseCard, and HomeBaseSwitch use pointer mouse cursor on hover',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        final theme = HomeBaseThemes.presets.first.buildTheme();
        const enabledStates = <WidgetState>{};
        const disabledStates = <WidgetState>{WidgetState.disabled};

        expect(
          theme.textButtonTheme.style?.mouseCursor?.resolve(enabledStates),
          SystemMouseCursors.click,
        );
        expect(
          theme.textButtonTheme.style?.mouseCursor?.resolve(disabledStates),
          SystemMouseCursors.basic,
        );
        expect(
          theme.filledButtonTheme.style?.mouseCursor?.resolve(enabledStates),
          SystemMouseCursors.click,
        );
        expect(
          theme.outlinedButtonTheme.style?.mouseCursor?.resolve(enabledStates),
          SystemMouseCursors.click,
        );
        expect(
          theme.iconButtonTheme.style?.mouseCursor?.resolve(enabledStates),
          SystemMouseCursors.click,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Column(
                children: [
                  HomeBaseCard(
                    onTap: () {},
                    child: const Text('Card Action'),
                  ),
                  HomeBaseSwitch(
                    value: false,
                    onChanged: (_) {},
                  ),
                ],
              ),
            ),
          ),
        );

        final inkWell = tester.widget<InkWell>(find.byType(InkWell));
        expect(
          (inkWell.mouseCursor as WidgetStateMouseCursor).resolve(enabledStates),
          SystemMouseCursors.click,
        );

        final switchRegion = tester.widget<MouseRegion>(
          find.descendant(
            of: find.byType(HomeBaseSwitch),
            matching: find.byType(MouseRegion),
          ),
        );
        expect(switchRegion.cursor, SystemMouseCursors.click);
      },
    );
  });
}

class _CallbackDndService implements DndService {
  const _CallbackDndService({
    required this.onEnable,
    required this.onRestore,
  });

  final Future<bool> Function() onEnable;
  final Future<void> Function() onRestore;

  @override
  bool get isSupported => true;

  @override
  Future<bool> hasPolicyAccess() async => true;

  @override
  Future<void> openPolicyAccessSettings() async {}

  @override
  Future<bool> enableFocusDnd() => onEnable();

  @override
  Future<void> restorePreviousDnd() => onRestore();
}
