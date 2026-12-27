import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data/homebase_dependencies.dart';
import 'domain/models/app_destination.dart';
import 'ui/core/motion/app_motion.dart';
import 'ui/features/expenses/view_models/expense_view_model.dart';
import 'ui/features/myday/view_models/myday_view_model.dart';
import 'ui/features/pomodoro/view_models/pomodoro_view_model.dart';
import 'ui/features/settings/view_models/settings_view_model.dart';
import 'ui/features/shell/views/homebase_shell.dart';
import 'ui/features/workouts/view_models/workout_view_model.dart';

class HomeBaseApp extends StatefulWidget {
  const HomeBaseApp({super.key, this.dependencies, this.viewModels});

  final HomeBaseDependencies? dependencies;
  final HomeBaseViewModels? viewModels;

  @override
  State<HomeBaseApp> createState() => _HomeBaseAppState();
}

class _HomeBaseAppState extends State<HomeBaseApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final SettingsViewModel _settingsViewModel;
  late final MyDayViewModel _myDayViewModel;
  late final PomodoroViewModel _pomodoroViewModel;
  late final ExpenseViewModel _expenseViewModel;
  late final WorkoutViewModel _workoutViewModel;
  late final bool _ownsViewModels;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final prehydrated = widget.viewModels;
    final deps = widget.dependencies;
    if (prehydrated != null) {
      _ownsViewModels = false;
      _settingsViewModel = prehydrated.settings;
      _myDayViewModel = prehydrated.myDay;
      _pomodoroViewModel = prehydrated.pomodoro;
      _expenseViewModel = prehydrated.expense;
      _workoutViewModel = prehydrated.workout;
    } else {
      _ownsViewModels = true;
      _settingsViewModel = SettingsViewModel(
        repository: deps?.settingsRepository,
      );
      _myDayViewModel = MyDayViewModel(
        repository: deps?.myDayRepository,
        notificationService: deps?.notificationService,
        calendarService: deps?.calendarService,
      );
      _pomodoroViewModel = PomodoroViewModel(
        repository: deps?.pomodoroRepository,
        notificationService: deps?.notificationService,
        dndService: deps?.dndService,
        chimeService: deps?.chimeService,
        chimeSoundUriProvider: () => _settingsViewModel.settings.chimeSoundUri,
      );
      _expenseViewModel = ExpenseViewModel(repository: deps?.expenseRepository);
      _workoutViewModel = WorkoutViewModel(
        repository: deps?.workoutRepository,
        chimeService: deps?.chimeService,
        chimeSoundUriProvider: () => _settingsViewModel.settings.chimeSoundUri,
      );
      if (deps != null) {
        unawaited(_hydrateFromDependencies());
      }
    }

    deps?.notificationService.setOnNotificationTap(
      _handleNotificationDestination,
    );
    if (deps != null) {
      unawaited(_initPlatformIntegrations());
    }
  }

  Future<void> _hydrateFromDependencies() async {
    await _settingsViewModel.init();
    await Future.wait([
      _myDayViewModel.init(
        defaultProfileName: _settingsViewModel.settings.defaultRoutineProfile,
      ),
      _pomodoroViewModel.init(
        initialAutoDnd: _settingsViewModel.settings.autoDnd,
      ),
      _expenseViewModel.init(),
      _workoutViewModel.init(),
    ]);
    await _syncCalendarEvents();
  }

  Future<void> _initPlatformIntegrations() async {
    await _syncCalendarEvents();
    final initialDest =
        await widget.dependencies?.notificationService.getInitialDestination();
    if (initialDest != null && mounted) {
      _handleNotificationDestination(initialDest);
    }
  }

  Future<void> _syncCalendarEvents() async {
    final settings = _settingsViewModel.settings;
    await _myDayViewModel.syncCalendarEvents(
      connected: settings.calendarSyncConnected,
      selectedCalendarIds: settings.selectedCalendarIds,
      use24HourClock: settings.use24HourClock,
    );
  }

  void _handleNotificationDestination(String rawDestination) {
    final target = switch (rawDestination) {
      'myDay' => AppDestination.myDay,
      'pomodoro' => AppDestination.pomodoro,
      _ => null,
    };
    if (target == null) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    navigator.popUntil((route) => route.isFirst);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => _buildDestinationRoute(target),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_myDayViewModel.checkDayRollover());
      unawaited(_expenseViewModel.checkMonthRollover());
      unawaited(_workoutViewModel.checkDayRollover());
      unawaited(_syncCalendarEvents());
      _pomodoroViewModel.syncFromClock();
      _workoutViewModel.syncFromClock();
    }
  }

  @override
  void dispose() {
    widget.dependencies?.notificationService.setOnNotificationTap(null);
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsViewModels) {
      _settingsViewModel.dispose();
      _myDayViewModel.dispose();
      _pomodoroViewModel.dispose();
      _expenseViewModel.dispose();
      _workoutViewModel.dispose();
    }
    super.dispose();
  }

  Widget _buildDestinationRoute(AppDestination destination) {
    return HomeBasePageScaffold(
      destination: destination,
      settingsViewModel: _settingsViewModel,
      myDayViewModel: _myDayViewModel,
      pomodoroViewModel: _pomodoroViewModel,
      expenseViewModel: _expenseViewModel,
      workoutViewModel: _workoutViewModel,
      dependencies: widget.dependencies,
      onNavigate: _navigateTo,
    );
  }

  void _navigateTo(AppDestination target, {required AppDestination from}) {
    if (target == from) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;

    if (target == AppDestination.homepage) {
      navigator.popUntil((route) => route.isFirst);
      return;
    }

    final route = MaterialPageRoute<void>(
      builder: (_) => _buildDestinationRoute(target),
    );
    if (from == AppDestination.homepage) {
      navigator.push(route);
    } else {
      navigator.pushReplacement(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settingsViewModel,
      builder: (context, _) {
        final preset = _settingsViewModel.activeThemePreset;
        return MaterialApp(
          title: 'HomeBase',
          navigatorKey: _navigatorKey,
          debugShowCheckedModeBanner: false,
          theme: preset.buildTheme(brightness: Brightness.light),
          darkTheme: preset.buildTheme(brightness: Brightness.dark),
          themeMode: _settingsViewModel.settings.themeMode,
          themeAnimationDuration: AppMotion.themeChange,
          themeAnimationCurve: AppMotion.emphasizedDecelerate,
          home: _buildDestinationRoute(AppDestination.homepage),
        );
      },
    );
  }
}
