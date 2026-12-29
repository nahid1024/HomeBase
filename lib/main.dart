import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/homebase_dependencies.dart';
import 'ui/core/platform/macos_menu_bar_bridge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await HomeBaseDependencies.initialize();
  final viewModels = await dependencies.createHydratedViewModels();

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
    runWidget(
      HomeBaseMultiViewRoot(dependencies: dependencies, viewModels: viewModels),
    );
    return;
  }

  runApp(HomeBaseApp(dependencies: dependencies, viewModels: viewModels));
}

class HomeBaseMultiViewRoot extends StatefulWidget {
  const HomeBaseMultiViewRoot({
    super.key,
    required this.dependencies,
    required this.viewModels,
  });

  final HomeBaseDependencies dependencies;
  final HomeBaseViewModels viewModels;

  @override
  State<HomeBaseMultiViewRoot> createState() => _HomeBaseMultiViewRootState();
}

class _HomeBaseMultiViewRootState extends State<HomeBaseMultiViewRoot>
    with WidgetsBindingObserver {
  late final MenuBarTimerCoordinator _timerCoordinator;
  bool _shellInfoLoaded = false;
  int _mainViewId = 0;
  int? _popoverViewId;
  bool? _lastSentMenuBarEnabled;
  String? _lastSentLaunchBehavior;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MacOsShellBridge.ensureInitialized();
    MacOsShellBridge.addShellConfiguredListener(_handleShellConfigured);
    widget.viewModels.settings.addListener(_syncNativeShellSettings);
    _timerCoordinator = MenuBarTimerCoordinator(
      pomodoroViewModel: widget.viewModels.pomodoro,
      workoutViewModel: widget.viewModels.workout,
    );
    unawaited(_loadShellInfo());
  }

  Future<void> _loadShellInfo() async {
    final info = await MacOsShellBridge.getShellInfo();
    if (!mounted) return;
    if (info != null) {
      _applyShellInfo(info);
      return;
    }
    if (!_shellInfoLoaded) {
      setState(() {
        _shellInfoLoaded = true;
      });
      _syncNativeShellSettings();
    }
  }

  void _handleShellConfigured(MacOsShellInfo info) {
    if (!mounted) return;
    _applyShellInfo(info);
  }

  void _applyShellInfo(MacOsShellInfo info) {
    if (_shellInfoLoaded &&
        _mainViewId == info.mainViewId &&
        _popoverViewId == info.popoverViewId) {
      return;
    }
    setState(() {
      _shellInfoLoaded = true;
      _mainViewId = info.mainViewId;
      _popoverViewId = info.popoverViewId;
    });
    _syncNativeShellSettings();
  }

  void _syncNativeShellSettings() {
    final settings = widget.viewModels.settings.settings;
    final menuBarEnabled = settings.menuBarIconEnabled;
    final launchMode = settings.effectiveLaunchBehavior.name;

    if (_lastSentMenuBarEnabled != menuBarEnabled) {
      _lastSentMenuBarEnabled = menuBarEnabled;
      unawaited(MacOsShellBridge.setMenuBarEnabled(menuBarEnabled));
    }
    if (_lastSentLaunchBehavior != launchMode) {
      _lastSentLaunchBehavior = launchMode;
      unawaited(MacOsShellBridge.setLaunchBehavior(launchMode));
    }
  }

  void _handleQuitApp() {
    unawaited(_pausePomodoroAndQuit());
  }

  Future<void> _pausePomodoroAndQuit() async {
    if (widget.viewModels.pomodoro.state.isRunning) {
      widget.viewModels.pomodoro.pauseTimer();
      await widget.viewModels.pomodoro.flush();
    }
    await MacOsShellBridge.quitApp();
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    widget.viewModels.settings.removeListener(_syncNativeShellSettings);
    MacOsShellBridge.removeShellConfiguredListener(_handleShellConfigured);
    WidgetsBinding.instance.removeObserver(this);
    _timerCoordinator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shellInfoLoaded) {
      return const ViewCollection(views: <Widget>[]);
    }

    final platformViews = WidgetsBinding.instance.platformDispatcher.views;
    final mountedViews = <Widget>[];

    for (final view in platformViews) {
      final size = view.physicalSize;
      if (size.isEmpty || size.width <= 0 || size.height <= 0) {
        continue;
      }

      final isCompact = _popoverViewId != null
          ? view.viewId == _popoverViewId
          : view.viewId != _mainViewId;

      mountedViews.add(
        View(
          key: ValueKey<int>(view.viewId),
          view: view,
          child: HomeBaseApp(
            key: ValueKey<String>('${view.viewId}-$isCompact'),
            dependencies: widget.dependencies,
            viewModels: widget.viewModels,
            isCompactMenuBarView: isCompact,
            onOpenFullApp: isCompact ? MacOsShellBridge.openFullApp : null,
            onQuitApp: isCompact ? _handleQuitApp : null,
          ),
        ),
      );
    }

    return ViewCollection(views: mountedViews);
  }
}
