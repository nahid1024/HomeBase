import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/homebase_dependencies.dart';
import 'domain/models/app_destination.dart';
import 'ui/core/motion/app_motion.dart';
import 'ui/core/platform/macos_menu_bar_bridge.dart';
import 'ui/core/theme/app_themes.dart';
import 'ui/core/widgets/compact_view_scope.dart';
import 'ui/core/widgets/homebase_logo.dart';
import 'ui/features/expenses/view_models/expense_view_model.dart';
import 'ui/features/myday/view_models/myday_view_model.dart';
import 'ui/features/pomodoro/view_models/pomodoro_view_model.dart';
import 'ui/features/settings/view_models/settings_view_model.dart';
import 'ui/features/shell/views/homebase_shell.dart';
import 'ui/features/sync/google_drive_sync_controller.dart';
import 'ui/features/workouts/view_models/workout_view_model.dart';

class HomeBaseApp extends StatefulWidget {
  const HomeBaseApp({
    super.key,
    this.dependencies,
    this.viewModels,
    this.isCompactMenuBarView = false,
    this.onOpenFullApp,
    this.onQuitApp,
  });

  final HomeBaseDependencies? dependencies;
  final HomeBaseViewModels? viewModels;
  final bool isCompactMenuBarView;
  final VoidCallback? onOpenFullApp;
  final VoidCallback? onQuitApp;

  @override
  State<HomeBaseApp> createState() => _HomeBaseAppState();
}

class _HomeBaseAppState extends State<HomeBaseApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final ValueNotifier<bool> _isDesktopSidebarOpen = ValueNotifier<bool>(true);
  late final SettingsViewModel _settingsViewModel;
  late final MyDayViewModel _myDayViewModel;
  late final PomodoroViewModel _pomodoroViewModel;
  late final ExpenseViewModel _expenseViewModel;
  late final WorkoutViewModel _workoutViewModel;
  GoogleDriveSyncController? _syncController;
  VoidCallback? _syncIntervalListener;
  late final bool _ownsViewModels;
  late final bool _ownsSyncController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final prehydrated = widget.viewModels;
    final deps = widget.dependencies;
    if (prehydrated != null) {
      _ownsViewModels = false;
      _ownsSyncController = false;
      _settingsViewModel = prehydrated.settings;
      _myDayViewModel = prehydrated.myDay;
      _pomodoroViewModel = prehydrated.pomodoro;
      _expenseViewModel = prehydrated.expense;
      _workoutViewModel = prehydrated.workout;
      _syncController = prehydrated.syncController;
    } else {
      _ownsViewModels = true;
      _settingsViewModel = SettingsViewModel(
        repository: deps?.settingsRepository,
        changeTracker: deps?.changeTracker,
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
        _ownsSyncController = true;
        _syncController = GoogleDriveSyncController(
          authService: deps.googleDriveAuthService,
          remoteStore: deps.googleDriveRemoteStore,
          backupService: deps.backupService,
          changeTracker: deps.changeTracker,
          prefs: deps.prefs,
          periodicInterval: _settingsViewModel.settings.syncIntervalDuration,
          onBeforeSync: () => Future.wait([
            _settingsViewModel.flush(),
            _myDayViewModel.flush(),
            _pomodoroViewModel.flush(),
            _expenseViewModel.flush(),
            _workoutViewModel.flush(),
          ]),
          onRemoteApplied: () async {
            await _settingsViewModel.reload();
            await Future.wait([
              _myDayViewModel.reload(
                defaultProfileName:
                    _settingsViewModel.settings.defaultRoutineProfile,
              ),
              _pomodoroViewModel.reload(
                initialAutoDnd: _settingsViewModel.settings.autoDnd,
              ),
              _expenseViewModel.reload(),
              _workoutViewModel.reload(),
            ]);
          },
        );
        _syncIntervalListener = () {
          _syncController?.setPeriodicInterval(
            _settingsViewModel.settings.syncIntervalDuration,
          );
        };
        _settingsViewModel.addListener(_syncIntervalListener!);
        unawaited(_hydrateFromDependencies());
      } else {
        _ownsSyncController = false;
      }
    }

    if (!widget.isCompactMenuBarView) {
      deps?.notificationService.setOnNotificationTap(
        _handleNotificationDestination,
      );
      if (deps != null) {
        unawaited(_initPlatformIntegrations());
      }
      if (prehydrated != null) {
        unawaited(_syncController?.init());
      }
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
    await _syncController?.init();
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
    navigator.push(_buildDestinationPageRoute(target));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.isCompactMenuBarView) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(_myDayViewModel.checkDayRollover());
      unawaited(_expenseViewModel.checkMonthRollover());
      unawaited(_workoutViewModel.checkDayRollover());
      unawaited(_syncCalendarEvents());
      _pomodoroViewModel.syncFromClock();
      _workoutViewModel.syncFromClock();
    } else if (state == AppLifecycleState.detached) {
      if (_pomodoroViewModel.state.isRunning) {
        _pomodoroViewModel.pauseTimer();
      }
    }
  }

  @override
  void dispose() {
    if (!widget.isCompactMenuBarView) {
      widget.dependencies?.notificationService.setOnNotificationTap(null);
    }
    WidgetsBinding.instance.removeObserver(this);
    _isDesktopSidebarOpen.dispose();
    if (_syncIntervalListener != null) {
      _settingsViewModel.removeListener(_syncIntervalListener!);
    }
    if (_ownsSyncController) {
      _syncController?.dispose();
    }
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
      syncController: _syncController,
      dependencies: widget.dependencies,
      entranceEpoch: entranceEpoch,
      sidebarOpenListenable: _isDesktopSidebarOpen,
      onToggleSidebar: () {
        _isDesktopSidebarOpen.value = !_isDesktopSidebarOpen.value;
      },
      onNavigate: _navigateTo,
    );
  }

  PageRoute<void> _buildDestinationPageRoute(AppDestination target) {
    final width =
        MediaQuery.maybeSizeOf(_navigatorKey.currentContext ?? context)?.width ??
        0;
    final isWideDesktop =
        !widget.isCompactMenuBarView &&
        width >= HomeBasePageScaffold.desktopSidebarBreakpoint;
    if (isWideDesktop) {
      return PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => _buildDestinationRoute(target),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      );
    }
    return MaterialPageRoute<void>(
      builder: (_) => _buildDestinationRoute(target),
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

    final route = _buildDestinationPageRoute(target);
    if (from == AppDestination.homepage) {
      navigator.push(route);
    } else {
      navigator.pushReplacement(route);
    }
  }

  void _handleCompactEscape() {
    if (!widget.isCompactMenuBarView) return;
    if (_navigatorKey.currentState?.canPop() ?? false) return;
    unawaited(MacOsShellBridge.closePopover());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settingsViewModel,
      builder: (context, _) {
        final preset = _settingsViewModel.activeThemePreset;
        final rootHome = _buildDestinationRoute(
          AppDestination.homepage,
          entranceEpoch: 1,
        );
        Widget app = MaterialApp(
          title: 'HomeBase',
          navigatorKey: _navigatorKey,
          debugShowCheckedModeBanner: false,
          theme: preset.buildTheme(brightness: Brightness.light),
          darkTheme: preset.buildTheme(brightness: Brightness.dark),
          themeMode: _settingsViewModel.settings.themeMode,
          themeAnimationDuration: AppMotion.themeChange,
          themeAnimationCurve: AppMotion.emphasizedDecelerate,
          home: widget.isCompactMenuBarView
              ? rootHome
              : _AppLaunchReveal(child: rootHome),
        );
        app = CompactViewScope(
          isCompact: widget.isCompactMenuBarView,
          onOpenFullApp: widget.onOpenFullApp,
          onQuitApp: widget.onQuitApp,
          child: app,
        );
        if (widget.isCompactMenuBarView) {
          app = CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.escape):
                  _handleCompactEscape,
              if (widget.onQuitApp != null)
                const SingleActivator(LogicalKeyboardKey.keyQ, meta: true):
                    widget.onQuitApp!,
            },
            child: app,
          );
        }
        return app;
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
