import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/platform_services.dart';
import '../../../../domain/models/pomodoro_models.dart';
import '../../../core/motion/app_motion.dart';
import '../../../core/platform/display_wake_lock.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/homebase_app_bar.dart';
import '../../../core/widgets/homebase_card.dart';
import '../../../core/widgets/homebase_switch.dart';
import '../../../core/widgets/status_badge.dart';
import '../../myday/view_models/myday_view_model.dart';
import '../../settings/view_models/settings_view_model.dart';
import '../view_models/pomodoro_view_model.dart';

class PomodoroView extends StatelessWidget {
  const PomodoroView({
    super.key,
    required this.viewModel,
    required this.myDayViewModel,
    this.settingsViewModel,
    this.dndService,
    this.entranceEpoch = 0,
  });

  final PomodoroViewModel viewModel;
  final MyDayViewModel myDayViewModel;
  final SettingsViewModel? settingsViewModel;
  final DndService? dndService;
  final int entranceEpoch;

  IconData _focusTargetIcon(PomodoroFocusTargetType type) => switch (type) {
    PomodoroFocusTargetType.routine => Icons.schedule_outlined,
    PomodoroFocusTargetType.workout => Icons.fitness_center_outlined,
    PomodoroFocusTargetType.todo => Icons.task_alt,
  };

  Future<void> _openFocusPicker(BuildContext context) async {
    final activeBlocks = myDayViewModel.activeProfile.blocks
        .where((b) => !b.isCompleted)
        .toList();
    final activeTodos = myDayViewModel.todos
        .where((t) => !t.isCompleted)
        .toList();

    final use24Hour = settingsViewModel?.settings.use24HourClock ?? false;
    final currentTitle = viewModel.state.linkedTaskTitle;

    await showHomeBaseBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        final hb = sheetContext.hbColors;
        final screenHeight = MediaQuery.sizeOf(sheetContext).height;
        final maxSheetHeight = screenHeight > 0 ? screenHeight * 0.7 : 480.0;

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.gutterMd,
              8,
              AppTokens.gutterMd,
              AppTokens.gutterMd,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Focusing On',
                            style: HomeBaseTypography.titleMd(
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Pick from your routine or to-do list',
                            style: HomeBaseTypography.bodyMd(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.close,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      tooltip: 'Close focus target drawer',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(
                            bottom:
                                (activeBlocks.isNotEmpty ||
                                    activeTodos.isNotEmpty)
                                ? 14
                                : 0,
                          ),
                          child: _FocusOptionTile(
                            icon: Icons.timer_outlined,
                            title: 'Free Focus',
                            subtitle:
                                (activeBlocks.isEmpty && activeTodos.isEmpty)
                                ? 'Add blocks or to-dos in MyDay to link tasks'
                                : 'Focus without linking a specific task',
                            badge: currentTitle == 'Free Focus' ? 'Active' : '',
                            selected: currentTitle == 'Free Focus',
                            activeBg: hb.surfaceVariantTint.withValues(
                              alpha: 0.45,
                            ),
                            onTap: () {
                              viewModel.setFocusTarget(
                                title: 'Free Focus',
                                subtitle: 'Tap to pick a routine or to-do',
                                badge: '0/4',
                                type: PomodoroFocusTargetType.todo,
                              );
                              Navigator.of(sheetContext).pop();
                            },
                          ),
                        ),
                        if (activeBlocks.isNotEmpty) ...[
                          Text(
                            'DAILY ROUTINE',
                            style: HomeBaseTypography.labelSm(
                              color: colors.onSurfaceVariant,
                            ).copyWith(letterSpacing: 0.7),
                          ),
                          const SizedBox(height: 8),
                          for (final block in activeBlocks) ...[
                            Builder(
                              builder: (context) {
                                final formattedTime =
                                    HomeBaseFormatters.formatTimeOfDay(
                                      block.time,
                                      use24Hour: use24Hour,
                                    );
                                final isWorkout =
                                    block.title.toLowerCase().contains(
                                      'workout',
                                    ) ||
                                    block.subtitle.toLowerCase().contains(
                                      'workout',
                                    );
                                final targetType = isWorkout
                                    ? PomodoroFocusTargetType.workout
                                    : PomodoroFocusTargetType.routine;
                                final isSelected = currentTitle == block.title;

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _FocusOptionTile(
                                    icon: _focusTargetIcon(targetType),
                                    title: block.title,
                                    subtitle:
                                        '$formattedTime · ${block.subtitle}',
                                    badge: '${block.durationMinutes}m',
                                    selected: isSelected,
                                    activeBg: hb.surfaceVariantTint.withValues(
                                      alpha: 0.45,
                                    ),
                                    onTap: () {
                                      viewModel.setFocusTarget(
                                        title: block.title,
                                        subtitle:
                                            'Daily Routine · $formattedTime',
                                        badge: '${block.durationMinutes}m',
                                        type: targetType,
                                      );
                                      Navigator.of(sheetContext).pop();
                                    },
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                        if (activeTodos.isNotEmpty) ...[
                          if (activeBlocks.isNotEmpty)
                            const SizedBox(height: 6),
                          Text(
                            'TO-DO LIST',
                            style: HomeBaseTypography.labelSm(
                              color: colors.onSurfaceVariant,
                            ).copyWith(letterSpacing: 0.7),
                          ),
                          const SizedBox(height: 8),
                          for (final todo in activeTodos) ...[
                            Builder(
                              builder: (context) {
                                final isSelected = currentTitle == todo.title;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _FocusOptionTile(
                                    icon: Icons.task_alt,
                                    title: todo.title,
                                    subtitle: 'MyDay To-Do',
                                    badge: isSelected ? 'Active' : '',
                                    selected: isSelected,
                                    activeBg: hb.surfaceVariantTint.withValues(
                                      alpha: 0.45,
                                    ),
                                    onTap: () {
                                      viewModel.setFocusTarget(
                                        title: todo.title,
                                        subtitle: 'MyDay To-Do',
                                        badge: 'Task',
                                        type: PomodoroFocusTargetType.todo,
                                      );
                                      Navigator.of(sheetContext).pop();
                                    },
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openEditTimersDialog(BuildContext context) async {
    final state = viewModel.state;
    final updated =
        await showHomeBaseDialog<({int focus, int shortBreak, int longBreak})>(
          context: context,
          builder: (_) => _EditTimersDialog(
            initialFocus: state.focusMinutes,
            initialShortBreak: state.shortBreakMinutes,
            initialLongBreak: state.longBreakMinutes,
          ),
        );
    if (updated != null) {
      viewModel.updateTimerDurations(
        focusMinutes: updated.focus,
        shortBreakMinutes: updated.shortBreak,
        longBreakMinutes: updated.longBreak,
      );
    }
  }

  Future<void> _openActiveFocusOverlay(BuildContext context) async {
    viewModel.startTimer();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _ActivePomodoroScreen(
          viewModel: viewModel,
          dndService: dndService,
        ),
      ),
    );
    if (viewModel.state.isRunning) {
      viewModel.pauseTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;

    return Column(
      children: [
        const HomeBaseAppBar(title: 'Pomodoro Timer'),
        Expanded(
          child: ListenableBuilder(
            listenable: viewModel,
            builder: (context, _) {
              final state = viewModel.state;
              final ringDuration = AppMotion.resolveDuration(
                context,
                state.isRunning
                    ? const Duration(milliseconds: 950)
                    : AppMotion.progressFill,
              );
              final ringCurve = state.isRunning
                  ? Curves.linear
                  : AppMotion.emphasizedDecelerate;

              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.pageMargin,
                  vertical: 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 3-Mode Segmented Pill Switcher
                    HomeBaseStaggeredEntrance(
                      index: 0,
                      epoch: entranceEpoch,
                      child: _SlidingModeSwitcher(
                        state: state,
                        onSelect: viewModel.selectMode,
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Timer Hero Card
                    HomeBaseStaggeredEntrance(
                      index: 1,
                      epoch: entranceEpoch,
                      child: HomeBaseCard(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Session ${state.sessionIndex} of ${state.totalSessions}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: HomeBaseTypography.labelMd(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _RestartCycleButton(
                                  key: const Key(
                                    'pomodoro-restart-cycle-button',
                                  ),
                                  onTap: viewModel.restartCycle,
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            // Smooth Circular Progress Dial
                            SizedBox(
                              width: 208,
                              height: 208,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  TweenAnimationBuilder<double>(
                                    tween: Tween<double>(end: state.progress),
                                    duration: ringDuration,
                                    curve: ringCurve,
                                    builder: (context, animatedProgress, _) {
                                      return CustomPaint(
                                        size: const Size(208, 208),
                                        painter: _TimerRingPainter(
                                          progress: animatedProgress,
                                          trackColor: colors.surfaceContainer,
                                          progressColor: colors.secondary,
                                        ),
                                      );
                                    },
                                  ),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        HomeBaseFormatters.formatMmSs(
                                          state.remainingSeconds,
                                        ),
                                        style: HomeBaseTypography.monoLg(
                                          color: colors.onSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      HomeBaseAnimatedText(
                                        state.stateText,
                                        style: HomeBaseTypography.labelMd(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),

                            // Controls: Reset, Start Focus/Break, Skip
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _CircleActionButton(
                                  icon: Icons.replay,
                                  tooltip: 'Reset timer',
                                  onTap: viewModel.resetTimer,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 200,
                                    ),
                                    child: FilledButton(
                                      onPressed: () =>
                                          _openActiveFocusOverlay(context),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: colors.primary,
                                        foregroundColor: colors.onPrimary,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 14,
                                        ),
                                        shape: const StadiumBorder(),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.play_arrow,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              state.startButtonLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: HomeBaseTypography.labelLg(
                                                color: colors.onPrimary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                _CircleActionButton(
                                  icon: Icons.skip_next,
                                  tooltip: 'Skip to next session',
                                  onTap: viewModel.skipSession,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Focusing On Card
                    HomeBaseStaggeredEntrance(
                      index: 2,
                      epoch: entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'FOCUSING ON',
                                style: HomeBaseTypography.labelMd(
                                  color: colors.onSurfaceVariant,
                                ).copyWith(letterSpacing: 0.8),
                              ),
                              Text(
                                'Tap to switch',
                                style: HomeBaseTypography.labelSm(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          HomeBaseCard(
                            onTap: () => _openFocusPicker(context),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: hb.surfaceVariantTint,
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.radiusMd,
                                    ),
                                  ),
                                  child: Icon(
                                    _focusTargetIcon(state.linkedTaskType),
                                    size: 20,
                                    color: colors.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      HomeBaseAnimatedText(
                                        state.linkedTaskTitle,
                                        style: HomeBaseTypography.titleMd(
                                          color: colors.onSurface,
                                        ),
                                      ),
                                      Text(
                                        state.linkedTaskSubtitle,
                                        style: HomeBaseTypography.labelSm(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (state.linkedTaskBadge.isNotEmpty) ...[
                                  Text(
                                    state.linkedTaskBadge,
                                    style: HomeBaseTypography.monoSm(
                                      color: colors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Icon(
                                  Icons.expand_more,
                                  size: 20,
                                  color: colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Focus Mode Preferences (Edit Timers + Completion Chime)
                    HomeBaseStaggeredEntrance(
                      index: 3,
                      epoch: entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'FOCUS MODE',
                            style: HomeBaseTypography.labelMd(
                              color: colors.onSurfaceVariant,
                            ).copyWith(letterSpacing: 0.8),
                          ),
                          const SizedBox(height: 10),
                          HomeBaseCard(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: [
                                InkWell(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  key: const Key('edit-timers-button'),
                                  onTap: () => _openEditTimersDialog(context),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(AppTokens.radiusLg),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Edit Timers',
                                                style:
                                                    HomeBaseTypography.titleMd(
                                                      color: colors.onSurface,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                state.timersSummary,
                                                style:
                                                    HomeBaseTypography.bodyMd(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.surfaceContainerLow,
                                            borderRadius: BorderRadius.circular(
                                              AppTokens.radiusFull,
                                            ),
                                            border: Border.all(
                                              color: colors.outlineVariant,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.tune,
                                                size: 16,
                                                color: colors.onSurface,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                'Edit',
                                                style:
                                                    HomeBaseTypography.labelMd(
                                                      color: colors.onSurface,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Divider(
                                  color: colors.outlineVariant,
                                  height: 1,
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Completion Chime',
                                              style: HomeBaseTypography.titleMd(
                                                color: colors.onSurface,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Soft bell when timer ends',
                                              style: HomeBaseTypography.bodyMd(
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      HomeBaseSwitch(
                                        value: state.chimeEnabled,
                                        onChanged: viewModel.setChime,
                                        semanticsLabel:
                                            'Toggle completion chime',
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ActivePomodoroScreen extends StatefulWidget {
  const _ActivePomodoroScreen({
    required this.viewModel,
    this.dndService,
  });

  final PomodoroViewModel viewModel;
  final DndService? dndService;

  @override
  State<_ActivePomodoroScreen> createState() => _ActivePomodoroScreenState();
}

class _ActivePomodoroScreenState extends State<_ActivePomodoroScreen> {
  bool _keepScreenOn = false;
  bool _isResettingRing = false;

  @override
  void initState() {
    super.initState();
    final state = widget.viewModel.state;
    final isMacOs = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    if (state.dndEnabled && (state.mode == PomodoroMode.focus || isMacOs)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_promptDndAccessIfNeeded());
      });
    }
  }

  @override
  void dispose() {
    DisplayWakeLock.setEnabled(false);
    super.dispose();
  }

  void _toggleKeepScreenOn() {
    if (!DisplayWakeLock.isSupported) return;
    final next = !_keepScreenOn;
    setState(() => _keepScreenOn = next);
    DisplayWakeLock.setEnabled(next);
  }

  void _restartSession() {
    setState(() => _isResettingRing = true);
    widget.viewModel.restartCurrentSession();
  }

  Future<void> _toggleDnd(bool nextValue) async {
    widget.viewModel.setDnd(nextValue);
    if (!nextValue) return;
    await _promptDndAccessIfNeeded();
  }

  Future<void> _promptDndAccessIfNeeded() async {
    final service = widget.dndService;
    if (service == null || !service.isSupported) return;
    final hasAccess = await service.hasPolicyAccess();
    if (hasAccess || !mounted) return;
    final open = await showHomeBaseDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        final isMacOs =
            !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
        return AlertDialog(
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            side: BorderSide(color: colors.outlineVariant),
          ),
          title: Text(
            isMacOs
                ? 'Set Up macOS Do Not Disturb?'
                : 'Allow Do Not Disturb Access?',
            style: HomeBaseTypography.titleLg(color: colors.onSurface),
          ),
          content: Text(
            isMacOs
                ? 'macOS requires a one-time Apple Shortcut ("HomeBase DND") so HomeBase can toggle Do Not Disturb silently in the background during focus sessions. Tap Install Shortcut and click Add Shortcut (or Replace if updating).'
                : 'Grant Do Not Disturb access so HomeBase can apply Priority Only mode during focus sessions and restore your previous settings automatically.',
            style: HomeBaseTypography.bodyMd(color: colors.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Not Now'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(isMacOs ? 'Install Shortcut' : 'Open Settings'),
            ),
          ],
        );
      },
    );
    if (open == true) {
      await service.openPolicyAccessSettings();
    }
  }

  Future<void> _handleFinish(BuildContext context) async {
    final vm = widget.viewModel;
    vm.pauseTimer();
    final suggestion = vm.buildFinishSuggestion();

    final action = await showHomeBaseDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        final hb = dialogContext.hbColors;
        final suggestionIcon = switch (suggestion.iconKey) {
          'celebration' => Icons.celebration_outlined,
          'coffee' => Icons.coffee_outlined,
          _ => Icons.timer_outlined,
        };

        return Dialog(
          insetPadding: AppTokens.dialogInsetPaddingMedium,
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusXl),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.dialogMaxWidthMedium,
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: hb.surfaceVariantTint,
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      ),
                      child: Icon(
                        suggestionIcon,
                        size: 20,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            suggestion.title,
                            style: HomeBaseTypography.titleMd(
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            suggestion.body,
                            style: HomeBaseTypography.bodyMd(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () =>
                            Navigator.of(dialogContext).pop('exit'),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: colors.surfaceContainerLow,
                          side: BorderSide(color: colors.outlineVariant),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          'Exit',
                          style: HomeBaseTypography.labelMd(
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () =>
                            Navigator.of(dialogContext).pop('next'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          suggestion.nextButtonLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: HomeBaseTypography.labelMd(
                            color: colors.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (suggestion.isCycleComplete) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const Key('pomodoro-finish-restart-cycle-button'),
                    onPressed: () =>
                        Navigator.of(dialogContext).pop('restart_cycle'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: colors.surfaceContainerLow,
                      side: BorderSide(color: colors.outlineVariant),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: const StadiumBorder(),
                    ),
                    icon: Icon(
                      Icons.restart_alt,
                      size: 18,
                      color: colors.primary,
                    ),
                    label: Text(
                      'Restart Cycle',
                      style: HomeBaseTypography.labelMd(color: colors.primary),
                    ),
                  ),
                ],
              ],
            ),
            ),
          ),
        );
      },
    );

    if (!mounted) return;
    if (action == 'next') {
      vm.applySessionTransition(
        mode: suggestion.nextMode,
        sessionIndex: suggestion.nextSessionIndex,
        autoStart: true,
      );
      final isMacOs = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
      if (vm.state.dndEnabled &&
          (suggestion.nextMode == PomodoroMode.focus || isMacOs)) {
        unawaited(_promptDndAccessIfNeeded());
      }
    } else if (action == 'restart_cycle') {
      DisplayWakeLock.setEnabled(false);
      vm.restartCycle(autoStart: false);
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    } else if (action == 'exit') {
      DisplayWakeLock.setEnabled(false);
      vm.applySessionTransition(
        mode: suggestion.nextMode,
        sessionIndex: suggestion.nextSessionIndex,
        autoStart: false,
      );
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          DisplayWakeLock.setEnabled(false);
          if (widget.viewModel.state.isRunning) {
            widget.viewModel.pauseTimer();
          }
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: iconBrightness,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: iconBrightness,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
        ),
        child: Scaffold(
          backgroundColor: colors.surface,
          body: SafeArea(
            child: ListenableBuilder(
              listenable: widget.viewModel,
              builder: (context, _) {
                final state = widget.viewModel.state;
                final pauseLabel = state.remainingSeconds == 0
                    ? 'Restart'
                    : (state.isRunning
                          ? 'Pause'
                          : (state.remainingSeconds == state.totalSeconds
                                ? 'Start'
                                : 'Resume'));
                final dialCaption = state.hasCompletedSession
                    ? 'Session complete'
                    : (state.isRunning
                          ? 'Remaining'
                          : (state.remainingSeconds == state.totalSeconds
                                ? 'Ready'
                                : 'Paused'));
                final ringDuration = _isResettingRing || !state.isRunning
                    ? AppMotion.resolveDuration(
                        context,
                        AppMotion.progressFill,
                      )
                    : Duration.zero;
                final ringCurve = AppMotion.emphasizedDecelerate;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 10,
                              runSpacing: 4,
                              children: [
                                StatusBadge(
                                  label: state.labelForMode(state.mode),
                                ),
                                Text(
                                  'Session ${state.sessionIndex} of ${state.totalSessions}',
                                  style: HomeBaseTypography.bodyMd(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Material(
                            color: colors.surfaceContainerLowest,
                            shape: CircleBorder(
                              side: BorderSide(color: colors.outlineVariant),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              mouseCursor: WidgetStateMouseCursor.clickable,
                              customBorder: const CircleBorder(),
                              onTap: () {
                                DisplayWakeLock.setEnabled(false);
                                widget.viewModel.pauseTimer();
                                Navigator.of(context).pop();
                              },
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: Tooltip(
                                  message: 'Minimize focus timer',
                                  child: Center(
                                    child: Icon(
                                      Icons.close,
                                      size: 20,
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 16,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                state.linkedTaskTitle,
                                style: HomeBaseTypography.headlineLg(
                                  color: colors.onSurface,
                                ).copyWith(
                                  fontSize: 28,
                                  fontWeight: HomeBaseTypography.resolveWeight(
                                    regular: FontWeight.w700,
                                    macOs: FontWeight.w500,
                                  ),
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                state.linkedTaskSubtitle,
                                style: HomeBaseTypography.bodyMd(
                                  color: colors.onSurfaceVariant,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 36),
                              SizedBox(
                                width: 240,
                                height: 240,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    TweenAnimationBuilder<double>(
                                      tween: Tween<double>(end: state.progress),
                                      duration: ringDuration,
                                      curve: ringCurve,
                                      onEnd: () {
                                        if (_isResettingRing && mounted) {
                                          setState(
                                            () => _isResettingRing = false,
                                          );
                                        }
                                      },
                                      builder: (context, animatedProgress, _) {
                                        return CustomPaint(
                                          size: const Size(240, 240),
                                          painter: _TimerRingPainter(
                                            progress: animatedProgress,
                                            trackColor: colors.outlineVariant
                                                .withValues(alpha: 0.45),
                                            progressColor: colors.primary,
                                            strokeWidth: 12,
                                          ),
                                        );
                                      },
                                    ),
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          HomeBaseFormatters.formatMmSs(
                                            state.remainingSeconds,
                                          ),
                                          style: HomeBaseTypography.monoLg(
                                            color: colors.onSurface,
                                          ).copyWith(
                                            fontSize: 40,
                                            fontWeight:
                                                HomeBaseTypography.resolveWeight(
                                                  regular: FontWeight.w700,
                                                  macOs: FontWeight.w400,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          dialCaption,
                                          style: HomeBaseTypography.bodyMd(
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 28),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  if (DisplayWakeLock.isSupported)
                                    _OverlayTogglePill(
                                      key: const Key('pomodoro-wakelock-button'),
                                      active: _keepScreenOn,
                                      icon: _keepScreenOn
                                          ? Icons.light_mode
                                          : Icons.screen_lock_portrait,
                                      label: _keepScreenOn
                                          ? 'Screen Kept On'
                                          : 'Keep Screen On',
                                      activeBg: hb.surfaceVariantTint,
                                      onTap: _toggleKeepScreenOn,
                                    ),
                                  _OverlayTogglePill(
                                    key: const Key('pomodoro-dnd-button'),
                                    active: state.dndEnabled,
                                    icon: state.dndEnabled
                                        ? Icons.do_not_disturb_on
                                        : Icons.do_not_disturb_off,
                                    label: state.dndEnabled
                                        ? 'DND On'
                                        : 'DND Off',
                                    activeBg: hb.surfaceVariantTint,
                                    onTap: () => unawaited(
                                      _toggleDnd(!state.dndEnabled),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                      child: Row(
                        children: [
                          Material(
                            color: colors.surfaceContainerLowest,
                            shape: CircleBorder(
                              side: BorderSide(color: colors.outlineVariant),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              mouseCursor: WidgetStateMouseCursor.clickable,
                              key: const Key('pomodoro-overlay-restart-button'),
                              customBorder: const CircleBorder(),
                              onTap: _restartSession,
                              child: SizedBox(
                                width: 52,
                                height: 52,
                                child: Tooltip(
                                  message: 'Restart session',
                                  child: Center(
                                    child: Icon(
                                      Icons.replay,
                                      size: 22,
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: widget.viewModel.toggleStartPause,
                              style: OutlinedButton.styleFrom(
                                backgroundColor: colors.surfaceContainerLowest,
                                side: BorderSide(color: colors.outlineVariant),
                                minimumSize: const Size(0, 52),
                                shape: const StadiumBorder(),
                              ),
                              child: AnimatedSwitcher(
                                duration: AppMotion.resolveDuration(
                                  context,
                                  AppMotion.micro,
                                ),
                                child: Text(
                                  pauseLabel,
                                  key: ValueKey<String>(pauseLabel),
                                  style: HomeBaseTypography.labelLg(
                                    color: colors.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: () => _handleFinish(context),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 52),
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                'Finish',
                                style: HomeBaseTypography.labelLg(
                                  color: colors.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _OverlayTogglePill extends StatelessWidget {
  const _OverlayTogglePill({
    super.key,
    required this.active,
    required this.icon,
    required this.label,
    required this.activeBg,
    required this.onTap,
  });

  final bool active;
  final IconData icon;
  final String label;
  final Color activeBg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      toggled: active,
      label: label,
      child: Material(
        color: active ? activeBg : colors.surfaceContainerLowest,
        shape: StadiumBorder(
          side: BorderSide(
            color: active ? colors.primary : colors.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: active ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: HomeBaseTypography.labelMd(
                    color: active ? colors.primary : colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FocusOptionTile extends StatelessWidget {
  const _FocusOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.selected,
    required this.activeBg,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String badge;
  final bool selected;
  final Color activeBg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: selected ? activeBg : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(
          color: selected ? colors.primary : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(icon, size: 18, color: colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: HomeBaseTypography.titleMd(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: HomeBaseTypography.labelSm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  badge,
                  style: HomeBaseTypography.monoSm(
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EditTimersDialog extends StatefulWidget {
  const _EditTimersDialog({
    required this.initialFocus,
    required this.initialShortBreak,
    required this.initialLongBreak,
  });

  final int initialFocus;
  final int initialShortBreak;
  final int initialLongBreak;

  @override
  State<_EditTimersDialog> createState() => _EditTimersDialogState();
}

class _EditTimersDialogState extends State<_EditTimersDialog> {
  late final TextEditingController _focusCtrl;
  late final TextEditingController _shortCtrl;
  late final TextEditingController _longCtrl;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _focusCtrl = TextEditingController(text: widget.initialFocus.toString());
    _shortCtrl = TextEditingController(
      text: widget.initialShortBreak.toString(),
    );
    _longCtrl = TextEditingController(text: widget.initialLongBreak.toString());
  }

  @override
  void dispose() {
    _focusCtrl.dispose();
    _shortCtrl.dispose();
    _longCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final focus = int.tryParse(_focusCtrl.text.trim());
    final shortB = int.tryParse(_shortCtrl.text.trim());
    final longB = int.tryParse(_longCtrl.text.trim());
    if (focus == null || focus < 1 || focus > 120) {
      setState(() => _errorText = 'Focus must be between 1 and 120 minutes');
      return;
    }
    if (shortB == null || shortB < 1 || shortB > 60) {
      setState(
        () => _errorText = 'Short Break must be between 1 and 60 minutes',
      );
      return;
    }
    if (longB == null || longB < 1 || longB > 90) {
      setState(
        () => _errorText = 'Long Break must be between 1 and 90 minutes',
      );
      return;
    }
    Navigator.of(context).pop((
      focus: focus,
      shortBreak: shortB,
      longBreak: longB,
    ));
  }

  Widget _minuteFieldRow(
    String label,
    TextEditingController controller,
    Key fieldKey,
  ) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: HomeBaseTypography.titleMd(color: colors.onSurface),
            ),
          ),
          SizedBox(
            width: 72,
            child: TextField(
              key: fieldKey,
              controller: controller,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              style: HomeBaseTypography.monoSm(color: colors.onSurface),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: colors.surfaceContainerLowest,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  borderSide: BorderSide(color: colors.outlineVariant),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'min',
            style: HomeBaseTypography.labelSm(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Dialog(
      insetPadding: AppTokens.dialogInsetPaddingMedium,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppTokens.dialogMaxWidthMedium,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Edit Timers',
                        style: HomeBaseTypography.titleMd(
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Set durations in minutes',
                        style: HomeBaseTypography.bodyMd(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                  tooltip: 'Close edit timers',
                ),
              ],
            ),
            const SizedBox(height: 16),
            _minuteFieldRow(
              'Focus',
              _focusCtrl,
              const Key('edit-focus-minutes-input'),
            ),
            const SizedBox(height: 10),
            _minuteFieldRow(
              'Short Break',
              _shortCtrl,
              const Key('edit-short-minutes-input'),
            ),
            const SizedBox(height: 10),
            _minuteFieldRow(
              'Long Break',
              _longCtrl,
              const Key('edit-long-minutes-input'),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: HomeBaseTypography.labelSm(color: colors.error),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: colors.surfaceContainerLow,
                      side: BorderSide(color: colors.outlineVariant),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      'Cancel',
                      style: HomeBaseTypography.labelMd(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      'Save',
                      style: HomeBaseTypography.labelMd(
                        color: colors.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
      ),
    );
  }
}

class _SlidingModeSwitcher extends StatelessWidget {
  const _SlidingModeSwitcher({
    required this.state,
    required this.onSelect,
  });

  final PomodoroState state;
  final ValueChanged<PomodoroMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const modes = PomodoroMode.values;
    final selectedIndex = modes.indexOf(state.mode);
    final duration = AppMotion.resolveDuration(context, AppMotion.modeSlide);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / modes.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: duration,
                curve: AppMotion.emphasizedDecelerate,
                left: selectedIndex * segmentWidth,
                top: 0,
                bottom: 0,
                width: segmentWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final mode in modes)
                    Expanded(
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          mouseCursor: WidgetStateMouseCursor.clickable,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusFull,
                          ),
                          onTap: () => onSelect(mode),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 9,
                              horizontal: 8,
                            ),
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: AppMotion.resolveDuration(
                                  context,
                                  AppMotion.micro,
                                ),
                                style: HomeBaseTypography.labelMd(
                                  color: mode == state.mode
                                      ? colors.onSurface
                                      : colors.onSurfaceVariant,
                                ),
                                child: Text(
                                  state.labelForMode(mode),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RestartCycleButton extends StatelessWidget {
  const _RestartCycleButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: 'Restart 4-session cycle',
      child: Material(
        color: colors.surfaceContainerLow,
        shape: StadiumBorder(side: BorderSide(color: colors.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.restart_alt,
                  size: 14,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  'Restart Cycle',
                  style: HomeBaseTypography.labelSm(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CircleActionButton extends StatelessWidget {
  const _CircleActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surfaceContainerLow,
      shape: CircleBorder(side: BorderSide(color: colors.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Tooltip(
            message: tooltip,
            child: Icon(icon, size: 20, color: colors.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  _TimerRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    this.strokeWidth = 10,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    final remainingFraction = (1.0 - progress).clamp(0.0, 1.0);
    if (remainingFraction <= 0) return;

    final arcPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * remainingFraction;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
