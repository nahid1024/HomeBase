import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data/homebase_dependencies.dart';
import 'domain/models/app_destination.dart';
import 'ui/core/motion/app_motion.dart';
import 'ui/core/theme/app_themes.dart';
import 'ui/core/widgets/homebase_logo.dart';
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

  Widget _buildDestinationRoute(
    AppDestination destination, {
    int entranceEpoch = 0,
  }) {
    return HomeBasePageScaffold(
      destination: destination,
      settingsViewModel: _settingsViewModel,
      myDayViewModel: _myDayViewModel,
      pomodoroViewModel: _pomodoroViewModel,
      expenseViewModel: _expenseViewModel,
      workoutViewModel: _workoutViewModel,
      dependencies: widget.dependencies,
      entranceEpoch: entranceEpoch,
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
          home: _AppLaunchReveal(
            child: _buildDestinationRoute(
              AppDestination.homepage,
              entranceEpoch: 1,
            ),
          ),
        );
      },
    );
  }
}

class _AppLaunchReveal extends StatefulWidget {
  const _AppLaunchReveal({required this.child});

  final Widget child;

  @override
  State<_AppLaunchReveal> createState() => _AppLaunchRevealState();
}

class _AppLaunchRevealState extends State<_AppLaunchReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _contentCurve;
  late final CurvedAnimation _veilCurve;
  bool _didStart = false;
  bool _didPrecache = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
    _contentCurve = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.12, 0.72, curve: AppMotion.emphasizedDecelerate),
    );
    _veilCurve = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didPrecache) {
      _didPrecache = true;
      unawaited(
        precacheImage(
          const AssetImage('assets/images/homebase_logo.png'),
          context,
        ).catchError((_) {}),
      );
    }
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion) {
      _controller.value = 1.0;
      _didStart = true;
    } else if (!_didStart) {
      _didStart = true;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _veilCurve.dispose();
    _contentCurve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    final surfaceColor = context.colors.surface;

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final contentT = _contentCurve.value.clamp(0.0, 1.0);
        final veilT = _veilCurve.value.clamp(0.0, 1.0);
        final showVeil = _controller.value < 0.45 && !_controller.isCompleted;

        return Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: contentT,
              child: Transform.scale(
                scale: 0.985 + 0.015 * contentT,
                child: child,
              ),
            ),
            if (showVeil)
              IgnorePointer(
                ignoring: true,
                child: Opacity(
                  opacity: (1.0 - veilT).clamp(0.0, 1.0),
                  child: ColoredBox(
                    color: surfaceColor,
                    child: Center(
                      child: Transform.scale(
                        scale: 1.0 + 0.05 * veilT,
                        child: const HomeBaseLogo(size: 72),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
