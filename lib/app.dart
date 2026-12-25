import 'package:material_ui/material_ui.dart';

import 'domain/models/app_destination.dart';
import 'ui/core/motion/app_motion.dart';
import 'ui/features/expenses/view_models/expense_view_model.dart';
import 'ui/features/myday/view_models/myday_view_model.dart';
import 'ui/features/pomodoro/view_models/pomodoro_view_model.dart';
import 'ui/features/settings/view_models/settings_view_model.dart';
import 'ui/features/shell/views/homebase_shell.dart';
import 'ui/features/workouts/view_models/workout_view_model.dart';

class HomeBaseApp extends StatefulWidget {
  const HomeBaseApp({super.key});

  @override
  State<HomeBaseApp> createState() => _HomeBaseAppState();
}

class _HomeBaseAppState extends State<HomeBaseApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final SettingsViewModel _settingsViewModel = SettingsViewModel();
  late final MyDayViewModel _myDayViewModel = MyDayViewModel();
  late final PomodoroViewModel _pomodoroViewModel = PomodoroViewModel();
  late final ExpenseViewModel _expenseViewModel = ExpenseViewModel();
  late final WorkoutViewModel _workoutViewModel = WorkoutViewModel();

  @override
  void dispose() {
    _settingsViewModel.dispose();
    _myDayViewModel.dispose();
    _pomodoroViewModel.dispose();
    _expenseViewModel.dispose();
    _workoutViewModel.dispose();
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
