import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/homebase_dependencies.dart';
import '../../../../domain/models/app_destination.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/widgets/compact_view_scope.dart';
import '../../../core/widgets/desktop_sidebar_scope.dart';
import '../../../core/widgets/homebase_drawer.dart';
import '../../expenses/view_models/expense_view_model.dart';
import '../../expenses/views/expense_tracker_view.dart';
import '../../homepage/views/homepage_view.dart';
import '../../myday/view_models/myday_view_model.dart';
import '../../myday/views/myday_view.dart';
import '../../pomodoro/view_models/pomodoro_view_model.dart';
import '../../pomodoro/views/pomodoro_view.dart';
import '../../settings/view_models/settings_view_model.dart';
import '../../settings/views/settings_view.dart';
import '../../sync/google_drive_sync_controller.dart';
import '../../workouts/view_models/workout_view_model.dart';
import '../../workouts/views/workout_tracker_view.dart';

/// Shared page shell for each destination route using native MaterialPageRoute transitions.
class HomeBasePageScaffold extends StatelessWidget {
  const HomeBasePageScaffold({
    super.key,
    required this.destination,
    required this.settingsViewModel,
    required this.myDayViewModel,
    required this.pomodoroViewModel,
    required this.expenseViewModel,
    required this.workoutViewModel,
    required this.onNavigate,
    this.syncController,
    this.dependencies,
    this.entranceEpoch = 0,
    this.sidebarOpenListenable,
    this.onToggleSidebar,
  });

  static const double desktopSidebarBreakpoint = 720.0;

  final AppDestination destination;
  final SettingsViewModel settingsViewModel;
  final MyDayViewModel myDayViewModel;
  final PomodoroViewModel pomodoroViewModel;
  final ExpenseViewModel expenseViewModel;
  final WorkoutViewModel workoutViewModel;
  final GoogleDriveSyncController? syncController;
  final HomeBaseDependencies? dependencies;
  final int entranceEpoch;
  final void Function(AppDestination target, {required AppDestination from})
  onNavigate;
  final ValueListenable<bool>? sidebarOpenListenable;
  final VoidCallback? onToggleSidebar;

  Future<void> _resetAll() async {
    await Future.wait([
      settingsViewModel.flush(),
      myDayViewModel.flush(),
      pomodoroViewModel.flush(),
      expenseViewModel.flush(),
      workoutViewModel.flush(),
    ]);
    await syncController?.disconnect();
    await dependencies?.resetAll();
    await settingsViewModel.resetSettings();
    await Future.wait([
      myDayViewModel.reset(),
      pomodoroViewModel.reset(),
      expenseViewModel.reset(),
      workoutViewModel.reset(),
    ]);
  }

  Future<String> _exportBackup() async {
    final backupService = dependencies?.backupService;
    if (backupService != null) {
      await Future.wait([
        settingsViewModel.flush(),
        myDayViewModel.flush(),
        pomodoroViewModel.flush(),
        expenseViewModel.flush(),
        workoutViewModel.flush(),
      ]);
      return backupService.exportBackupJson();
    }
    return settingsViewModel.exportBackupJson(
      routineCount: myDayViewModel.profiles.length,
      todoCount: myDayViewModel.todos.length,
      txCount: expenseViewModel.totalTransactionsCount,
      workoutCount: workoutViewModel.workouts.length,
    );
  }

  Future<void> _importBackup(String rawJson) async {
    final backupService = dependencies?.backupService;
    if (backupService == null) {
      throw const FormatException('Persistent backup storage is unavailable.');
    }
    await Future.wait([
      settingsViewModel.flush(),
      myDayViewModel.flush(),
      pomodoroViewModel.flush(),
      expenseViewModel.flush(),
      workoutViewModel.flush(),
    ]);
    await backupService.importBackupJson(rawJson);
    await settingsViewModel.reload();
    await Future.wait([
      myDayViewModel.reload(
        defaultProfileName: settingsViewModel.settings.defaultRoutineProfile,
      ),
      pomodoroViewModel.reload(
        initialAutoDnd: settingsViewModel.settings.autoDnd,
      ),
      expenseViewModel.reload(),
      workoutViewModel.reload(),
    ]);
  }

  Widget _buildBody() {
    return switch (destination) {
      AppDestination.homepage => HomepageView(
        myDayViewModel: myDayViewModel,
        pomodoroViewModel: pomodoroViewModel,
        expenseViewModel: expenseViewModel,
        workoutViewModel: workoutViewModel,
        settingsViewModel: settingsViewModel,
        syncController: syncController,
        onNavigate: (target) => onNavigate(target, from: destination),
        entranceEpoch: entranceEpoch,
      ),
      AppDestination.myDay => MyDayView(
        viewModel: myDayViewModel,
        settingsViewModel: settingsViewModel,
        syncController: syncController,
        notificationService: dependencies?.notificationService,
      ),
      AppDestination.pomodoro => PomodoroView(
        viewModel: pomodoroViewModel,
        myDayViewModel: myDayViewModel,
        settingsViewModel: settingsViewModel,
        dndService: dependencies?.dndService,
      ),
      AppDestination.expenses => ExpenseTrackerView(
        viewModel: expenseViewModel,
        settingsViewModel: settingsViewModel,
        syncController: syncController,
      ),
      AppDestination.workouts => WorkoutTrackerView(
        viewModel: workoutViewModel,
        syncController: syncController,
      ),
      AppDestination.settings => SettingsView(
        viewModel: settingsViewModel,
        myDayViewModel: myDayViewModel,
        pomodoroViewModel: pomodoroViewModel,
        syncController: syncController,
        notificationService: dependencies?.notificationService,
        dndService: dependencies?.dndService,
        calendarService: dependencies?.calendarService,
        chimeService: dependencies?.chimeService,
        onExportBackup: _exportBackup,
        onImportBackup: _importBackup,
        onResetAll: _resetAll,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;
    final isCompact = CompactViewScope.maybeOf(context)?.isCompact ?? false;
    final isWideDesktop =
        !isCompact && MediaQuery.sizeOf(context).width >= desktopSidebarBreakpoint;

    Widget buildShell(bool isSidebarOpen) {
      final showDockedSidebar = isWideDesktop && isSidebarOpen;
      final scaffold = Scaffold(
        backgroundColor: context.colors.surface,
        drawerScrimColor: Colors.black.withValues(alpha: isDark ? 0.56 : 0.28),
        drawer: isWideDesktop
            ? null
            : HomeBaseDrawer(
                currentDestination: destination,
                syncController: syncController,
                onSelectDestination: (target) =>
                    onNavigate(target, from: destination),
              ),
        body: SafeArea(
          top: false,
          child: KeyedSubtree(
            key: const Key('shell-content-host'),
            child: _buildBody(),
          ),
        ),
      );

      return DesktopSidebarScope(
        isWideDesktop: isWideDesktop,
        isDockedOpen: showDockedSidebar,
        onToggleSidebar: onToggleSidebar,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: iconBrightness,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: iconBrightness,
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
          ),
          child: isWideDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showDockedSidebar)
                      HomeBaseSidebar(
                        currentDestination: destination,
                        syncController: syncController,
                        onSelectDestination: (target) =>
                            onNavigate(target, from: destination),
                        onCollapse: onToggleSidebar,
                      ),
                    Expanded(child: scaffold),
                  ],
                )
              : scaffold,
        ),
      );
    }

    final listenable = sidebarOpenListenable;
    if (listenable == null) {
      return buildShell(true);
    }
    return ValueListenableBuilder<bool>(
      valueListenable: listenable,
      builder: (_, isSidebarOpen, _) => buildShell(isSidebarOpen),
    );
  }
}
