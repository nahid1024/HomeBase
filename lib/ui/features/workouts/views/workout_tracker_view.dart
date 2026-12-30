import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/workout_models.dart';
import '../../../core/motion/app_motion.dart';
import '../../../core/platform/display_wake_lock.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/homebase_app_bar.dart';
import '../../../core/widgets/homebase_card.dart';
import '../../../core/widgets/homebase_refreshable.dart';
import '../../../core/widgets/status_badge.dart';
import '../../sync/google_drive_sync_controller.dart';
import '../view_models/workout_view_model.dart';

const String _createSplitOption = '__create__';

class WorkoutTrackerView extends StatefulWidget {
  const WorkoutTrackerView({
    super.key,
    required this.viewModel,
    this.syncController,
    this.entranceEpoch = 0,
  });

  final WorkoutViewModel viewModel;
  final GoogleDriveSyncController? syncController;
  final int entranceEpoch;

  @override
  State<WorkoutTrackerView> createState() => _WorkoutTrackerViewState();
}

class _WorkoutTrackerViewState extends State<WorkoutTrackerView> {
  bool _showCreateForm = false;
  String? _selectedSplitId;
  String? _newSplitError;
  String? _exerciseNameError;
  WorkoutTargetType _targetType = WorkoutTargetType.reps;
  Duration _targetDuration = const Duration(seconds: 45);
  final Set<int> _newSplitWeekdays = <int>{DateTime.now().weekday};
  final TextEditingController _newSplitCtrl = TextEditingController();
  final TextEditingController _exerciseNameCtrl = TextEditingController();
  final TextEditingController _setsCtrl = TextEditingController(text: '3');
  final TextEditingController _repsCtrl = TextEditingController(text: '12');

  @override
  void dispose() {
    _newSplitCtrl.dispose();
    _exerciseNameCtrl.dispose();
    _setsCtrl.dispose();
    _repsCtrl.dispose();
    super.dispose();
  }

  String _resolveActiveSplitSelection(List<WorkoutRoutine> splits) {
    if (_selectedSplitId == _createSplitOption) return _createSplitOption;
    if (_selectedSplitId != null &&
        splits.any((s) => s.id == _selectedSplitId)) {
      return _selectedSplitId!;
    }
    return splits.isNotEmpty ? splits.first.id : _createSplitOption;
  }

  Future<void> _openDurationPicker() async {
    final picked = await showHomeBaseDialog<Duration>(
      context: context,
      barrierDismissible: true,
      builder: (_) =>
          _GoogleClockDurationDialog(initialDuration: _targetDuration),
    );
    if (picked != null && picked.inSeconds > 0 && mounted) {
      setState(() => _targetDuration = picked);
    }
  }

  void _submitExercise(List<WorkoutRoutine> splits) {
    final exerciseName = _exerciseNameCtrl.text.trim();
    final selection = _resolveActiveSplitSelection(splits);
    final isCreatingSplit = selection == _createSplitOption;
    final splitName = _newSplitCtrl.text.trim();

    String? splitErr;
    String? exErr;
    if (isCreatingSplit && splitName.isEmpty) {
      splitErr = 'Enter a split name';
    }
    if (exerciseName.isEmpty) {
      exErr = 'Enter an exercise name';
    }
    if (splitErr != null || exErr != null) {
      setState(() {
        _newSplitError = splitErr;
        _exerciseNameError = exErr;
      });
      return;
    }

    final String resolvedTargetLabel;
    if (_targetType == WorkoutTargetType.duration) {
      resolvedTargetLabel = HomeBaseFormatters.formatDurationCompact(
        _targetDuration,
      );
    } else {
      final sets = (int.tryParse(_setsCtrl.text.trim()) ?? 3).clamp(1, 99);
      final reps = (int.tryParse(_repsCtrl.text.trim()) ?? 12).clamp(1, 999);
      resolvedTargetLabel = '$sets × $reps reps';
    }

    final scheduledWeekdays = isCreatingSplit
        ? (_newSplitWeekdays.toList()..sort())
        : const <int>[];

    widget.viewModel.addExerciseToSplit(
      splitId: isCreatingSplit ? null : selection,
      newSplitName: isCreatingSplit ? _newSplitCtrl.text : null,
      scheduledWeekdays: scheduledWeekdays,
      exerciseName: exerciseName,
      targetType: _targetType,
      targetLabel: resolvedTargetLabel,
    );

    _newSplitCtrl.clear();
    _exerciseNameCtrl.clear();
    _setsCtrl.text = '3';
    _repsCtrl.text = '12';
    setState(() {
      _newSplitError = null;
      _exerciseNameError = null;
      _targetDuration = const Duration(seconds: 45);
      _newSplitWeekdays
        ..clear()
        ..add(DateTime.now().weekday);
      _selectedSplitId = widget.viewModel.workouts.isNotEmpty
          ? widget.viewModel.workouts.first.id
          : null;
      _showCreateForm = false;
    });
  }

  WorkoutRoutine? _findSplitById(String splitId) {
    for (final split in widget.viewModel.workouts) {
      if (split.id == splitId) return split;
    }
    return null;
  }

  Future<void> _openExercisePickerDialog(String splitId) async {
    final picked = await showHomeBaseDialog<WorkoutExercise>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        final screenHeight = MediaQuery.sizeOf(dialogContext).height;
        final maxListHeight = screenHeight > 0 ? screenHeight * 0.55 : 420.0;
        return ListenableBuilder(
          listenable: widget.viewModel,
          builder: (context, _) {
            final split = _findSplitById(splitId);
            if (split == null) {
              return const SizedBox.shrink();
            }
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
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'SELECT EXERCISE',
                                style: HomeBaseTypography.labelSm(
                                  color: colors.primary,
                                ).copyWith(letterSpacing: 0.7),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                split.name,
                                style: HomeBaseTypography.headlineMd(
                                  color: colors.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.close,
                            size: 20,
                            color: colors.onSurfaceVariant,
                          ),
                          tooltip: 'Close exercise list',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (split.exercises.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'No exercises in this split yet.',
                          style: HomeBaseTypography.bodyMd(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: maxListHeight),
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (int i = 0; i < split.exercises.length; i++) ...[
                                if (i > 0) const SizedBox(height: 8),
                                _ExercisePickerTile(
                                  exercise: split.exercises[i],
                                  onTap: () => Navigator.of(
                                    dialogContext,
                                  ).pop(split.exercises[i]),
                                  onLongPress: () =>
                                      _openWorkoutActionsDialog(split.id, i),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ),
              ),
            );
          },
        );
      },
    );

    if (picked != null && mounted) {
      final latestSplit = _findSplitById(splitId);
      if (latestSplit != null) {
        await _openWorkoutModal(latestSplit, picked);
      }
    }
  }

  Future<void> _openSplitActionsDialog(WorkoutRoutine split) async {
    final count = split.exerciseCount;
    final countLabel = '$count ${count == 1 ? 'exercise' : 'exercises'}';
    final scheduleLabel = HomeBaseFormatters.formatWeekdays(
      split.scheduledWeekdays,
    );
    final subtitle = scheduleLabel.isNotEmpty
        ? '$countLabel · $scheduleLabel'
        : countLabel;

    final action = await showHomeBaseDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return Dialog(
          insetPadding: AppTokens.dialogInsetPaddingCompact,
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusXl),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.dialogMaxWidthCompact,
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SPLIT OPTIONS',
                              style: HomeBaseTypography.labelSm(
                                color: colors.primary,
                              ).copyWith(letterSpacing: 0.7),
                            ),
                          const SizedBox(height: 2),
                          Text(
                            split.name,
                            style: HomeBaseTypography.titleLg(
                              color: colors.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: HomeBaseTypography.labelSm(
                              color: colors.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.close,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      tooltip: 'Close options',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _DialogActionButton(
                  icon: Icons.edit_outlined,
                  label: 'Edit Split',
                  backgroundColor: colors.surfaceContainerLow,
                  borderColor: colors.outlineVariant,
                  iconColor: colors.primary,
                  textColor: colors.onSurface,
                  onTap: () => Navigator.of(dialogContext).pop('edit'),
                ),
                const SizedBox(height: 8),
                _DialogActionButton(
                  icon: Icons.delete_outline,
                  label: 'Delete Split',
                  backgroundColor: colors.errorContainer,
                  borderColor: colors.errorContainer,
                  iconColor: colors.onErrorContainer,
                  textColor: colors.onErrorContainer,
                  onTap: () => Navigator.of(dialogContext).pop('delete'),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
              ],
            ),
          ),
        ),
        );
      },
    );

    if (!mounted) return;
    if (action == 'edit') {
      await _openEditSplitDialog(split);
    } else if (action == 'delete') {
      widget.viewModel.deleteSplit(split.id);
    }
  }

  Future<void> _openEditSplitDialog(WorkoutRoutine split) async {
    final result =
        await showHomeBaseDialog<
          ({
            String name,
            List<int> scheduledWeekdays,
            List<WorkoutExercise> exercises,
          })
        >(
          context: context,
          barrierDismissible: true,
          builder: (_) => _EditSplitDialog(split: split),
        );
    if (result != null && mounted) {
      widget.viewModel.updateSplit(
        splitId: split.id,
        name: result.name,
        scheduledWeekdays: result.scheduledWeekdays,
        exercises: result.exercises,
      );
    }
  }

  Future<void> _openWorkoutActionsDialog(
    String splitId,
    int exerciseIndex,
  ) async {
    final split = _findSplitById(splitId);
    if (split == null ||
        exerciseIndex < 0 ||
        exerciseIndex >= split.exercises.length) {
      return;
    }
    final exercise = split.exercises[exerciseIndex];

    final action = await showHomeBaseDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return Dialog(
          insetPadding: AppTokens.dialogInsetPaddingCompact,
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusXl),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.dialogMaxWidthCompact,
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'WORKOUT OPTIONS',
                            style: HomeBaseTypography.labelSm(
                              color: colors.primary,
                            ).copyWith(letterSpacing: 0.7),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            exercise.name,
                            style: HomeBaseTypography.titleLg(
                              color: colors.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            exercise.target,
                            style: HomeBaseTypography.labelSm(
                              color: colors.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.close,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      tooltip: 'Close workout options',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _DialogActionButton(
                  icon: Icons.edit_outlined,
                  label: 'Edit Workout',
                  backgroundColor: colors.surfaceContainerLow,
                  borderColor: colors.outlineVariant,
                  iconColor: colors.primary,
                  textColor: colors.onSurface,
                  onTap: () => Navigator.of(dialogContext).pop('edit'),
                ),
                const SizedBox(height: 8),
                _DialogActionButton(
                  icon: Icons.delete_outline,
                  label: 'Delete Workout',
                  backgroundColor: colors.errorContainer,
                  borderColor: colors.errorContainer,
                  iconColor: colors.onErrorContainer,
                  textColor: colors.onErrorContainer,
                  onTap: () => Navigator.of(dialogContext).pop('delete'),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
              ],
            ),
          ),
        ),
        );
      },
    );

    if (!mounted) return;
    if (action == 'edit') {
      final updated = await showHomeBaseDialog<WorkoutExercise>(
        context: context,
        barrierDismissible: true,
        builder: (_) => _EditWorkoutDialog(initialExercise: exercise),
      );
      if (updated != null && mounted) {
        widget.viewModel.updateExercise(
          splitId: splitId,
          exerciseIndex: exerciseIndex,
          updated: updated,
        );
      }
    } else if (action == 'delete') {
      widget.viewModel.deleteExercise(
        splitId: splitId,
        exerciseIndex: exerciseIndex,
      );
    }
  }

  Future<void> _openCompletedWorkoutActionsDialog(
    CompletedWorkoutLog entry,
  ) async {
    final summaryText = entry.totalSets != null
        ? '${entry.completedSets ?? 0}/${entry.totalSets} sets · ${entry.totalReps ?? 0} reps'
        : HomeBaseFormatters.formatMmSs(entry.elapsedSeconds);

    final action = await showHomeBaseDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return Dialog(
          insetPadding: AppTokens.dialogInsetPaddingCompact,
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusXl),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.dialogMaxWidthCompact,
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TRACKED WORKOUT',
                            style: HomeBaseTypography.labelSm(
                              color: colors.primary,
                            ).copyWith(letterSpacing: 0.7),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            entry.exerciseName,
                            style: HomeBaseTypography.titleLg(
                              color: colors.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${entry.splitName} · $summaryText',
                            style: HomeBaseTypography.labelSm(
                              color: colors.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.close,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      tooltip: 'Close tracked workout options',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _DialogActionButton(
                  icon: Icons.edit_outlined,
                  label: 'Edit Tracked Workout',
                  backgroundColor: colors.surfaceContainerLow,
                  borderColor: colors.outlineVariant,
                  iconColor: colors.primary,
                  textColor: colors.onSurface,
                  onTap: () => Navigator.of(dialogContext).pop('edit'),
                ),
                const SizedBox(height: 8),
                _DialogActionButton(
                  icon: Icons.delete_outline,
                  label: 'Delete Tracked Workout',
                  backgroundColor: colors.errorContainer,
                  borderColor: colors.errorContainer,
                  iconColor: colors.onErrorContainer,
                  textColor: colors.onErrorContainer,
                  onTap: () => Navigator.of(dialogContext).pop('delete'),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
              ],
            ),
          ),
        ),
        );
      },
    );

    if (!mounted) return;
    if (action == 'edit') {
      final result =
          await showHomeBaseDialog<
            ({
              int? elapsedSeconds,
              int? completedSets,
              int? totalSets,
              int? totalReps,
              List<({int reps, bool done})>? setLogs,
            })
          >(
            context: context,
            barrierDismissible: true,
            builder: (_) => _EditTrackedWorkoutDialog(entry: entry),
          );
      if (result != null && mounted) {
        widget.viewModel.updateCompletedWorkout(
          logId: entry.id,
          elapsedSeconds: result.elapsedSeconds,
          completedSets: result.completedSets,
          totalSets: result.totalSets,
          totalReps: result.totalReps,
          setLogs: result.setLogs,
        );
      }
    } else if (action == 'delete') {
      widget.viewModel.deleteCompletedWorkout(entry.id);
    }
  }

  Future<void> _openWorkoutModal(
    WorkoutRoutine split,
    WorkoutExercise exercise,
  ) async {
    widget.viewModel.startExercise(split: split, exercise: exercise);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _ActiveWorkoutScreen(viewModel: widget.viewModel),
      ),
    );
    if (widget.viewModel.activeExercise != null) {
      widget.viewModel.dismissWorkout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      children: [
        const HomeBaseAppBar(title: 'Workout Tracker'),
        Expanded(
          child: ListenableBuilder(
            listenable: widget.viewModel,
            builder: (context, _) {
              final vm = widget.viewModel;
              final activeSplitSelection = _resolveActiveSplitSelection(
                vm.workouts,
              );
              final isCreatingSplit =
                  activeSplitSelection == _createSplitOption;

              return HomeBaseRefreshable(
                syncController: widget.syncController,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.pageMargin,
                    vertical: 20,
                  ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Weekly Summary Strip
                    HomeBaseStaggeredEntrance(
                      index: 0,
                      epoch: widget.entranceEpoch,
                      child: HomeBaseCard(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'THIS WEEK',
                                    style: HomeBaseTypography.labelSm(
                                      color: colors.onSurfaceVariant,
                                    ).copyWith(letterSpacing: 0.7),
                                  ),
                                  const SizedBox(height: 2),
                                  HomeBaseAnimatedText(
                                    '${vm.completedThisWeek} out of ${vm.weeklyTotalWorkouts} ${vm.weeklyTotalWorkouts == 1 ? 'Workout' : 'Workouts'}',
                                    style: HomeBaseTypography.headlineMd(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusBadge(
                              label: '${vm.streakDays}-day streak',
                              icon: Icons.local_fire_department_outlined,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Workout Splits Header & New Workout Button
                    HomeBaseStaggeredEntrance(
                      index: 1,
                      epoch: widget.entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'WORKOUT SPLITS',
                                      style: HomeBaseTypography.labelMd(
                                        color: colors.onSurfaceVariant,
                                      ).copyWith(letterSpacing: 0.8),
                                    ),
                                    Text(
                                      'Tap a split to pick an exercise',
                                      style: HomeBaseTypography.labelSm(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: () => setState(
                                  () => _showCreateForm = !_showCreateForm,
                                ),
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(Icons.add, size: 16),
                                label: Text(
                                  'New Workout',
                                  style: HomeBaseTypography.labelMd(
                                    color: colors.onPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          HomeBaseExpandable(
                            expanded: _showCreateForm,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: HomeBaseCard(
                                borderColor: colors.primary,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Choose Split',
                                      style: HomeBaseTypography.labelMd(
                                        color: colors.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    DropdownButtonFormField<String>(
                                      key: ValueKey<String>(
                                        activeSplitSelection,
                                      ),
                                      mouseCursor:
                                          WidgetStateMouseCursor.clickable,
                                      dropdownMenuItemMouseCursor:
                                          WidgetStateMouseCursor.clickable,
                                      initialValue: activeSplitSelection,
                                      dropdownColor:
                                          colors.surfaceContainerLowest,
                                      isExpanded: true,
                                      isDense: true,
                                      decoration: const InputDecoration(
                                        border: OutlineInputBorder(),
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 10,
                                        ),
                                      ),
                                      items: [
                                        for (final split in vm.workouts)
                                          DropdownMenuItem<String>(
                                            value: split.id,
                                            child: Text(split.name),
                                          ),
                                        const DropdownMenuItem<String>(
                                          value: _createSplitOption,
                                          child: Text('+ Create Split'),
                                        ),
                                      ],
                                      onChanged: (value) {
                                        if (value != null) {
                                          setState(
                                            () => _selectedSplitId = value,
                                          );
                                        }
                                      },
                                    ),
                                    HomeBaseExpandable(
                                      expanded: isCreatingSplit,
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Text(
                                              'New Split Name',
                                              style: HomeBaseTypography.labelSm(
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            TextField(
                                              controller: _newSplitCtrl,
                                              onChanged: (_) {
                                                if (_newSplitError != null) {
                                                  setState(
                                                    () => _newSplitError = null,
                                                  );
                                                }
                                              },
                                              decoration: InputDecoration(
                                                hintText: 'e.g., Leg Day',
                                                errorText: _newSplitError,
                                                isDense: true,
                                                border:
                                                    const OutlineInputBorder(),
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              'Repeat Days',
                                              style: HomeBaseTypography.labelSm(
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            _WeekdayPickerRow(
                                              selectedWeekdays:
                                                  _newSplitWeekdays,
                                              onToggle: (day) {
                                                setState(() {
                                                  if (_newSplitWeekdays
                                                      .contains(day)) {
                                                    _newSplitWeekdays.remove(
                                                      day,
                                                    );
                                                  } else {
                                                    _newSplitWeekdays.add(day);
                                                  }
                                                });
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Exercise Name',
                                      style: HomeBaseTypography.labelMd(
                                        color: colors.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    TextField(
                                      controller: _exerciseNameCtrl,
                                      onChanged: (_) {
                                        if (_exerciseNameError != null) {
                                          setState(
                                            () => _exerciseNameError = null,
                                          );
                                        }
                                      },
                                      decoration: InputDecoration(
                                        hintText:
                                            'e.g., Incline Dumbbell Press',
                                        errorText: _exerciseNameError,
                                        isDense: true,
                                        border: const OutlineInputBorder(),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Target Type',
                                      style: HomeBaseTypography.labelMd(
                                        color: colors.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _TargetTypeToggle(
                                            label: 'Target Reps',
                                            selected:
                                                _targetType ==
                                                WorkoutTargetType.reps,
                                            onTap: () => setState(
                                              () => _targetType =
                                                  WorkoutTargetType.reps,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: _TargetTypeToggle(
                                            label: 'Target Duration',
                                            selected:
                                                _targetType ==
                                                WorkoutTargetType.duration,
                                            onTap: () => setState(
                                              () => _targetType =
                                                  WorkoutTargetType.duration,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    if (_targetType == WorkoutTargetType.duration) ...[
                                      Text(
                                        'Target Duration',
                                        style: HomeBaseTypography.labelSm(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      _DurationPickerButton(
                                        key: const Key(
                                          'workout-duration-picker-button',
                                        ),
                                        duration: _targetDuration,
                                        onTap: _openDurationPicker,
                                      ),
                                    ] else ...[
                                      Text(
                                        'Target Sets & Reps',
                                        style: HomeBaseTypography.labelSm(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: _NumericStepperField(
                                              label: 'Sets',
                                              fieldKey: const Key(
                                                'workout-sets-input',
                                              ),
                                              controller: _setsCtrl,
                                              min: 1,
                                              max: 99,
                                              fallbackValue: 3,
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              left: 8,
                                              right: 8,
                                              top: 16,
                                            ),
                                            child: Text(
                                              '×',
                                              style:
                                                  HomeBaseTypography.titleLg(
                                                    color: colors
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                          ),
                                          Expanded(
                                            child: _NumericStepperField(
                                              label: 'Reps',
                                              fieldKey: const Key(
                                                'workout-reps-input',
                                              ),
                                              controller: _repsCtrl,
                                              min: 1,
                                              max: 999,
                                              fallbackValue: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                    const SizedBox(height: 12),
                                    Wrap(
                                      alignment: WrapAlignment.end,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        TextButton(
                                          onPressed: () => setState(
                                            () => _showCreateForm = false,
                                          ),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              _submitExercise(vm.workouts),
                                          style: FilledButton.styleFrom(
                                            shape: const StadiumBorder(),
                                          ),
                                          child: const Text('Add to Split'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Workout Split Cards
                          if (vm.workouts.isEmpty)
                            HomeBaseCard(
                              child: Text(
                                'No workout splits yet · Tap New Workout to create your first split',
                                style: HomeBaseTypography.bodyMd(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            )
                          else
                            for (int i = 0; i < vm.workouts.length; i++) ...[
                            if (i > 0)
                              const SizedBox(height: AppTokens.cardGap),
                            _WorkoutSplitCard(
                              routine: vm.workouts[i],
                              onTap: () =>
                                  _openExercisePickerDialog(vm.workouts[i].id),
                              onLongPress: () =>
                                  _openSplitActionsDialog(vm.workouts[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Today's Completed Workouts
                    HomeBaseStaggeredEntrance(
                      index: 2,
                      epoch: widget.entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  "TODAY'S COMPLETED WORKOUTS",
                                  style: HomeBaseTypography.labelMd(
                                    color: colors.onSurfaceVariant,
                                  ).copyWith(letterSpacing: 0.8),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (vm.completedToday.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                StatusBadge(
                                  label: '${vm.completedToday.length} done',
                                  tabular: true,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          HomeBaseCard(
                            key: const Key('completed-workouts-section'),
                            padding: EdgeInsets.zero,
                            child: vm.completedToday.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.check_circle_outline,
                                          size: 18,
                                          color: colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'No completed workouts yet today.',
                                            style: HomeBaseTypography.bodyMd(
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : Column(
                                    children: [
                                      for (
                                        int i = 0;
                                        i < vm.completedToday.length;
                                        i++
                                      ) ...[
                                        if (i > 0)
                                          Divider(
                                            color: colors.outlineVariant,
                                            height: 1,
                                          ),
                                        _CompletedWorkoutRow(
                                          entry: vm.completedToday[i],
                                          onLongPress: () =>
                                              _openCompletedWorkoutActionsDialog(
                                                vm.completedToday[i],
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _TargetTypeToggle extends StatelessWidget {
  const _TargetTypeToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    return AnimatedContainer(
      duration: AppMotion.resolveDuration(context, AppMotion.micro),
      curve: AppMotion.emphasizedDecelerate,
      decoration: BoxDecoration(
        color: selected ? hb.surfaceVariantTint : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(
          color: selected ? colors.primary : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
            child: Center(
              child: Text(
                label,
                style: HomeBaseTypography.labelMd(
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExercisePickerTile extends StatelessWidget {
  const _ExercisePickerTile({
    required this.exercise,
    required this.onTap,
    this.onLongPress,
  });

  final WorkoutExercise exercise;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        onLongPress: onLongPress,
        hoverColor: hb.surfaceVariantTint,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exercise.name,
                      style: HomeBaseTypography.titleMd(color: colors.onSurface),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      exercise.target,
                      style: HomeBaseTypography.labelSm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow,
                  size: 18,
                  color: colors.onPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkoutSplitCard extends StatelessWidget {
  const _WorkoutSplitCard({
    required this.routine,
    required this.onTap,
    this.onLongPress,
  });

  final WorkoutRoutine routine;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  String _metadataLine() {
    final count = routine.exerciseCount;
    return '$count ${count == 1 ? 'exercise' : 'exercises'}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final preview = routine.exercises.take(2).toList();
    final remaining = routine.exercises.length - preview.length;
    final scheduleLabel = HomeBaseFormatters.formatWeekdays(
      routine.scheduledWeekdays,
    );

    return HomeBaseCard(
      onTap: onTap,
      onLongPress: onLongPress,
      borderColor: routine.isToday ? colors.primary : colors.outlineVariant,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  routine.name,
                  style: HomeBaseTypography.titleLg(color: colors.onSurface),
                ),
              ),
              if (routine.isToday) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: hb.surfaceVariantTint,
                    borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  ),
                  child: Text(
                    'Today',
                    style: HomeBaseTypography.labelSm(color: colors.primary),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _metadataLine(),
            style: HomeBaseTypography.bodyMd(color: colors.onSurfaceVariant),
          ),
          if (scheduleLabel.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.repeat,
                  size: 13,
                  color: routine.isToday
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    scheduleLabel,
                    style: HomeBaseTypography.labelSm(
                      color: routine.isToday
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (routine.exercises.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(color: colors.outlineVariant, height: 1),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final ex in preview) _ExerciseChip(label: ex.name),
                if (remaining > 0) _ExerciseChip(label: '+$remaining more'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ExerciseChip extends StatelessWidget {
  const _ExerciseChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
      ),
      child: Text(
        label,
        style: HomeBaseTypography.labelSm(color: colors.onSurfaceVariant),
      ),
    );
  }
}

class _WeekdayPickerRow extends StatelessWidget {
  const _WeekdayPickerRow({
    required this.selectedWeekdays,
    required this.onToggle,
    this.keyPrefix = 'split-day',
  });

  final Set<int> selectedWeekdays;
  final ValueChanged<int> onToggle;
  final String keyPrefix;

  static const List<({int day, String shortLabel, String fullName})> _days = [
    (day: DateTime.monday, shortLabel: 'M', fullName: 'Monday'),
    (day: DateTime.tuesday, shortLabel: 'T', fullName: 'Tuesday'),
    (day: DateTime.wednesday, shortLabel: 'W', fullName: 'Wednesday'),
    (day: DateTime.thursday, shortLabel: 'T', fullName: 'Thursday'),
    (day: DateTime.friday, shortLabel: 'F', fullName: 'Friday'),
    (day: DateTime.saturday, shortLabel: 'S', fullName: 'Saturday'),
    (day: DateTime.sunday, shortLabel: 'S', fullName: 'Sunday'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duration = AppMotion.resolveDuration(context, AppMotion.micro);

    return Row(
      children: [
        for (int i = 0; i < _days.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Tooltip(
              message: _days[i].fullName,
              child: AnimatedContainer(
                duration: duration,
                curve: AppMotion.emphasizedDecelerate,
                height: 36,
                decoration: BoxDecoration(
                  color: selectedWeekdays.contains(_days[i].day)
                      ? colors.primary
                      : colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  border: Border.all(
                    color: selectedWeekdays.contains(_days[i].day)
                        ? colors.primary
                        : colors.outlineVariant,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    key: Key('$keyPrefix-${_days[i].day}'),
                    onTap: () => onToggle(_days[i].day),
                    child: Center(
                      child: Text(
                        _days[i].shortLabel,
                        style: HomeBaseTypography.labelMd(
                          color: selectedWeekdays.contains(_days[i].day)
                              ? colors.onPrimary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _NumericStepperField extends StatelessWidget {
  const _NumericStepperField({
    required this.label,
    required this.fieldKey,
    required this.controller,
    required this.min,
    required this.max,
    required this.fallbackValue,
    this.stepperKeyPrefix = 'stepper',
  });

  final String label;
  final Key fieldKey;
  final TextEditingController controller;
  final int min;
  final int max;
  final int fallbackValue;
  final String stepperKeyPrefix;

  void _step(int delta) {
    final current = int.tryParse(controller.text.trim()) ?? fallbackValue;
    final next = (current + delta).clamp(min, max);
    controller.value = TextEditingValue(
      text: next.toString(),
      selection: TextSelection.collapsed(offset: next.toString().length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: HomeBaseTypography.labelSm(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Container(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  key: Key('$stepperKeyPrefix-dec-$label'),
                  onTap: () => _step(-1),
                  child: SizedBox(
                    width: 28,
                    height: 38,
                    child: Icon(
                      Icons.remove,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  key: fieldKey,
                  controller: controller,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  style: HomeBaseTypography.monoSm(color: colors.onSurface),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  key: Key('$stepperKeyPrefix-inc-$label'),
                  onTap: () => _step(1),
                  child: SizedBox(
                    width: 28,
                    height: 38,
                    child: Icon(Icons.add, size: 16, color: colors.primary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DurationPickerButton extends StatelessWidget {
  const _DurationPickerButton({
    super.key,
    required this.duration,
    required this.onTap,
  });

  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.timer_outlined, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  HomeBaseFormatters.formatDurationCompact(duration),
                  style: HomeBaseTypography.monoSm(color: colors.onSurface),
                ),
              ),
              Text(
                'Change',
                style: HomeBaseTypography.labelSm(color: colors.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoogleClockDurationDialog extends StatefulWidget {
  const _GoogleClockDurationDialog({required this.initialDuration});

  final Duration initialDuration;

  @override
  State<_GoogleClockDurationDialog> createState() =>
      _GoogleClockDurationDialogState();
}

class _GoogleClockDurationDialogState
    extends State<_GoogleClockDurationDialog> {
  late String _digits;
  bool _pristine = true;

  @override
  void initState() {
    super.initState();
    final total = widget.initialDuration.inSeconds.clamp(0, 359999);
    final h = (total ~/ 3600).toString().padLeft(2, '0');
    final m = ((total % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    _digits = '$h$m$s'.replaceFirst(RegExp(r'^0+'), '');
  }

  String get _padded => _digits.padLeft(6, '0');
  int get _hours => int.parse(_padded.substring(0, 2));
  int get _minutes => int.parse(_padded.substring(2, 4));
  int get _seconds => int.parse(_padded.substring(4, 6));
  int get _totalSeconds => _hours * 3600 + _minutes * 60 + _seconds;

  void _appendDigits(String d) {
    setState(() {
      final base = _pristine ? '' : _digits;
      _pristine = false;
      final candidate = (base + d).replaceFirst(RegExp(r'^0+'), '');
      if (candidate.length <= 6) {
        _digits = candidate;
      }
    });
  }

  void _backspace() {
    setState(() {
      _pristine = false;
      if (_digits.isNotEmpty) {
        _digits = _digits.substring(0, _digits.length - 1);
      }
    });
  }

  void _clear() {
    setState(() {
      _pristine = false;
      _digits = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final padded = _padded;
    final hasAny = _digits.isNotEmpty;
    final firstNonZero = hasAny ? 6 - _digits.length : 6;

    Widget unitGroup(int startIdx, String unit) {
      final pair = padded.substring(startIdx, startIdx + 2);
      final active = startIdx + 1 >= firstNonZero;
      final digitColor = active
          ? colors.primary
          : colors.onSurfaceVariant.withValues(alpha: 0.4);
      final unitColor = active
          ? colors.onSurface
          : colors.onSurfaceVariant.withValues(alpha: 0.45);
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            pair,
            style: HomeBaseTypography.monoLg(
              color: digitColor,
            ).copyWith(
              fontSize: 28,
              fontWeight: HomeBaseTypography.resolveWeight(
                regular: FontWeight.w600,
                macOs: FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 2),
          Text(unit, style: HomeBaseTypography.labelMd(color: unitColor)),
        ],
      );
    }

    Widget numKey(String label) {
      return _ClockKeypadButton(
        label: label,
        onTap: () => _appendDigits(label),
      );
    }

    return Dialog(
      insetPadding: AppTokens.dialogInsetPaddingCompact,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppTokens.dialogMaxWidthCompact,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Target Duration',
                      style: HomeBaseTypography.titleLg(color: colors.onSurface),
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
                  tooltip: 'Close duration picker',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    unitGroup(0, 'h'),
                    const SizedBox(width: 10),
                    unitGroup(2, 'm'),
                    const SizedBox(width: 10),
                    unitGroup(4, 's'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [numKey('1'), numKey('2'), numKey('3')],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [numKey('4'), numKey('5'), numKey('6')],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [numKey('7'), numKey('8'), numKey('9')],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    numKey('00'),
                    numKey('0'),
                    _ClockKeypadButton(
                      icon: Icons.backspace_outlined,
                      tooltip: 'Backspace',
                      backgroundColor: hb.surfaceVariantTint,
                      foregroundColor: colors.primary,
                      onTap: _backspace,
                      onLongPress: _clear,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _totalSeconds > 0
                      ? () => Navigator.of(
                          context,
                        ).pop(Duration(seconds: _totalSeconds))
                      : null,
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  child: const Text('Set'),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _ClockKeypadButton extends StatelessWidget {
  const _ClockKeypadButton({
    this.label,
    this.icon,
    this.tooltip,
    this.backgroundColor,
    this.foregroundColor,
    required this.onTap,
    this.onLongPress,
  });

  final String? label;
  final IconData? icon;
  final String? tooltip;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = foregroundColor ?? colors.onSurface;
    final child = Material(
      color: backgroundColor ?? colors.surfaceContainerLow,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        customBorder: const CircleBorder(),
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: 54,
          height: 54,
          child: Center(
            child: icon != null
                ? Icon(icon, size: 20, color: fg)
                : Text(
                    label ?? '',
                    style: HomeBaseTypography.headlineMd(
                      color: fg,
                    ).copyWith(
                      fontSize: 20,
                      fontWeight: HomeBaseTypography.resolveWeight(
                        regular: FontWeight.w600,
                        macOs: FontWeight.w400,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: child);
    }
    return child;
  }
}

class _ActiveWorkoutScreen extends StatefulWidget {
  const _ActiveWorkoutScreen({required this.viewModel});

  final WorkoutViewModel viewModel;

  @override
  State<_ActiveWorkoutScreen> createState() => _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends State<_ActiveWorkoutScreen> {
  bool _keepDisplayOn = false;
  late List<({int reps, bool done})> _setLogs;
  late int _defaultRepsPerSet;
  late int _targetTotalReps;

  @override
  void initState() {
    super.initState();
    final target = widget.viewModel.activeExercise?.target ?? '';
    final parsed = WorkoutViewModel.parseSetsAndReps(target);
    _defaultRepsPerSet = parsed.reps ?? 10;
    _targetTotalReps = parsed.sets * _defaultRepsPerSet;
    _setLogs = List.generate(
      parsed.sets,
      (_) => (reps: _defaultRepsPerSet, done: false),
    );
  }

  @override
  void dispose() {
    DisplayWakeLock.setEnabled(false);
    super.dispose();
  }

  void _toggleKeepDisplayOn() {
    if (!DisplayWakeLock.isSupported) return;
    final next = !_keepDisplayOn;
    setState(() => _keepDisplayOn = next);
    DisplayWakeLock.setEnabled(next);
  }

  void _toggleSetDone(int index) {
    setState(() {
      final entry = _setLogs[index];
      _setLogs[index] = (reps: entry.reps, done: !entry.done);
    });
  }

  void _adjustSetReps(int index, int delta) {
    setState(() {
      final entry = _setLogs[index];
      final nextReps = (entry.reps + delta).clamp(1, 999);
      _setLogs[index] = (reps: nextReps, done: entry.done);
    });
  }

  void _removeSet(int index) {
    if (_setLogs.length <= 1) return;
    setState(() => _setLogs.removeAt(index));
  }

  void _addSet() {
    setState(() {
      _setLogs.add((reps: _defaultRepsPerSet, done: false));
    });
  }

  double _radialProgress(WorkoutViewModel vm) {
    if (vm.countdownStartSeconds <= 0) return 0.0;
    return (vm.timerSeconds / vm.countdownStartSeconds).clamp(0.0, 1.0);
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
          if (widget.viewModel.activeExercise != null) {
            widget.viewModel.dismissWorkout();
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
                final vm = widget.viewModel;
                final activeSplit = vm.activeSplit;
                final activeExercise = vm.activeExercise;
                if (activeSplit == null || activeExercise == null) {
                  return const SizedBox.shrink();
                }

                final pauseLabel = vm.isCountdownFinished
                    ? 'Restart'
                    : (vm.isTimerRunning ? 'Pause' : 'Resume');
                final modeCaption = vm.isCountdownFinished
                    ? 'Completed'
                    : 'Remaining';
                final progress = _radialProgress(vm);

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
                                const StatusBadge(label: 'Workout Started'),
                                Text(
                                  activeSplit.name,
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
                                vm.dismissWorkout();
                                Navigator.of(context).pop();
                              },
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: Tooltip(
                                  message: 'Minimize workout',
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
                                activeExercise.name,
                                style: HomeBaseTypography.headlineLg(
                                  color: colors.onSurface,
                                ).copyWith(
                                  fontSize: 30,
                                  fontWeight: HomeBaseTypography.resolveWeight(
                                    regular: FontWeight.w700,
                                    macOs: FontWeight.w500,
                                  ),
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Target: ${activeExercise.target}',
                                style: HomeBaseTypography.bodyMd(
                                  color: colors.onSurfaceVariant,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 36),
                              if (vm.isCountdown) ...[
                                _RadialWorkoutTimer(
                                  key: const Key('workout-radial-timer'),
                                  progress: progress,
                                  timeText: HomeBaseFormatters.formatMmSs(
                                    vm.timerSeconds,
                                  ),
                                  caption: modeCaption,
                                ),
                                const SizedBox(height: 28),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    if (DisplayWakeLock.isSupported)
                                      Semantics(
                                        button: true,
                                        toggled: _keepDisplayOn,
                                        label: 'Keep Display On',
                                        child: Material(
                                          color: _keepDisplayOn
                                              ? hb.surfaceVariantTint
                                              : colors.surfaceContainerLowest,
                                          shape: StadiumBorder(
                                            side: BorderSide(
                                              color: _keepDisplayOn
                                                  ? colors.primary
                                                  : colors.outlineVariant,
                                            ),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            mouseCursor:
                                                WidgetStateMouseCursor.clickable,
                                            key: const Key(
                                              'keep-display-on-button',
                                            ),
                                            onTap: _toggleKeepDisplayOn,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 16,
                                                    vertical: 10,
                                                  ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    _keepDisplayOn
                                                        ? Icons.light_mode
                                                        : Icons
                                                              .light_mode_outlined,
                                                    size: 18,
                                                    color: _keepDisplayOn
                                                        ? colors.primary
                                                        : colors
                                                              .onSurfaceVariant,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    'Keep Display On',
                                                    style:
                                                        HomeBaseTypography.labelMd(
                                                          color: _keepDisplayOn
                                                              ? colors.primary
                                                              : colors
                                                                    .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    Semantics(
                                      button: true,
                                      toggled: widget.viewModel.chimeEnabled,
                                      label: 'Chime on finish',
                                      child: Material(
                                        color: widget.viewModel.chimeEnabled
                                            ? hb.surfaceVariantTint
                                            : colors.surfaceContainerLowest,
                                        shape: StadiumBorder(
                                          side: BorderSide(
                                            color: widget.viewModel.chimeEnabled
                                                ? colors.primary
                                                : colors.outlineVariant,
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          mouseCursor:
                                              WidgetStateMouseCursor.clickable,
                                          key: const Key(
                                            'workout-chime-toggle-button',
                                          ),
                                          onTap: () =>
                                              widget.viewModel.setChimeEnabled(
                                                !widget.viewModel.chimeEnabled,
                                              ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 10,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  widget.viewModel.chimeEnabled
                                                      ? Icons
                                                            .notifications_active_outlined
                                                      : Icons
                                                            .notifications_off_outlined,
                                                  size: 18,
                                                  color:
                                                      widget
                                                          .viewModel
                                                          .chimeEnabled
                                                      ? colors.primary
                                                      : colors.onSurfaceVariant,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  widget.viewModel.chimeEnabled
                                                      ? 'Chime On'
                                                      : 'Chime Off',
                                                  style:
                                                      HomeBaseTypography.labelMd(
                                                        color:
                                                            widget
                                                                .viewModel
                                                                .chimeEnabled
                                                            ? colors.primary
                                                            : colors
                                                                  .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ] else
                                _SetsWorkoutPanel(
                                  key: const Key('workout-sets-panel'),
                                  setLogs: _setLogs,
                                  targetTotalReps: _targetTotalReps,
                                  onToggleDone: _toggleSetDone,
                                  onAdjustReps: _adjustSetReps,
                                  onRemoveSet: _removeSet,
                                  onAddSet: _addSet,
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
                          if (vm.isCountdown) ...[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: vm.togglePauseOrRestart,
                                style: OutlinedButton.styleFrom(
                                  backgroundColor:
                                      colors.surfaceContainerLowest,
                                  side: BorderSide(
                                    color: colors.outlineVariant,
                                  ),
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
                          ],
                          Expanded(
                            child: FilledButton(
                              onPressed: () {
                                DisplayWakeLock.setEnabled(false);
                                if (vm.isCountdown) {
                                  vm.finishWorkout();
                                } else {
                                  final doneSets = _setLogs
                                      .where((s) => s.done)
                                      .length;
                                  final totalReps = _setLogs
                                      .where((s) => s.done)
                                      .fold<int>(0, (sum, s) => sum + s.reps);
                                  vm.finishWorkout(
                                    completedSets: doneSets,
                                    totalSets: _setLogs.length,
                                    totalReps: totalReps,
                                    setLogs: List<({int reps, bool done})>.from(
                                      _setLogs,
                                    ),
                                  );
                                }
                                Navigator.of(context).pop();
                              },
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

class _CompletedWorkoutRow extends StatelessWidget {
  const _CompletedWorkoutRow({
    required this.entry,
    this.onLongPress,
  });

  final CompletedWorkoutLog entry;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final summaryText = entry.totalSets != null
        ? '${entry.completedSets ?? 0}/${entry.totalSets} sets · ${entry.totalReps ?? 0} reps'
        : HomeBaseFormatters.formatMmSs(entry.elapsedSeconds);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: hb.surfaceVariantTint,
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                ),
                child: Icon(Icons.check_circle, size: 18, color: hb.success),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.exerciseName,
                      style: HomeBaseTypography.titleMd(
                        color: colors.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${entry.splitName} · ${entry.target}',
                      style: HomeBaseTypography.labelSm(
                        color: colors.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                summaryText,
                style: HomeBaseTypography.monoSm(color: colors.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SetsWorkoutPanel extends StatelessWidget {
  const _SetsWorkoutPanel({
    super.key,
    required this.setLogs,
    required this.targetTotalReps,
    required this.onToggleDone,
    required this.onAdjustReps,
    required this.onRemoveSet,
    required this.onAddSet,
  });

  final List<({int reps, bool done})> setLogs;
  final int targetTotalReps;
  final ValueChanged<int> onToggleDone;
  final void Function(int index, int delta) onAdjustReps;
  final ValueChanged<int> onRemoveSet;
  final VoidCallback onAddSet;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final totalSets = setLogs.length;
    final doneCount = setLogs.where((s) => s.done).length;
    final doneReps = setLogs
        .where((s) => s.done)
        .fold<int>(0, (sum, s) => sum + s.reps);
    final progress = targetTotalReps > 0
        ? (doneReps / targetTotalReps).clamp(0.0, 1.0)
        : 0.0;

    return HomeBaseCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'LOG SETS & REPS',
                  style: HomeBaseTypography.labelSm(
                    color: colors.onSurfaceVariant,
                  ).copyWith(letterSpacing: 0.7),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$doneCount/$totalSets · $doneReps/$targetTotalReps reps',
                style: HomeBaseTypography.monoSm(color: colors.primary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          HomeBaseProgressBar(
            value: progress,
            color: colors.primary,
            backgroundColor: colors.surfaceContainerLow,
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < setLogs.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _SetLogRow(
              setNumber: i + 1,
              reps: setLogs[i].reps,
              done: setLogs[i].done,
              canRemove: totalSets > 1,
              onToggleDone: () => onToggleDone(i),
              onDecreaseReps: () => onAdjustReps(i, -1),
              onIncreaseReps: () => onAdjustReps(i, 1),
              onRemove: () => onRemoveSet(i),
            ),
          ],
          const SizedBox(height: 10),
          Material(
            color: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              side: BorderSide(color: colors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              key: const Key('workout-add-set-button'),
              onTap: onAddSet,
              hoverColor: hb.surfaceVariantTint,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add, size: 16, color: colors.primary),
                    const SizedBox(width: 6),
                    Text(
                      'Add Set',
                      style: HomeBaseTypography.labelMd(color: colors.primary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetLogRow extends StatelessWidget {
  const _SetLogRow({
    this.keyPrefix = 'workout-set',
    required this.setNumber,
    required this.reps,
    required this.done,
    required this.canRemove,
    required this.onToggleDone,
    required this.onDecreaseReps,
    required this.onIncreaseReps,
    required this.onRemove,
  });

  final String keyPrefix;
  final int setNumber;
  final int reps;
  final bool done;
  final bool canRemove;
  final VoidCallback onToggleDone;
  final VoidCallback onDecreaseReps;
  final VoidCallback onIncreaseReps;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final duration = AppMotion.resolveDuration(context, AppMotion.micro);

    return AnimatedContainer(
      duration: duration,
      curve: AppMotion.emphasizedDecelerate,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: done ? hb.surfaceVariantTint : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(
          color: done ? colors.primary : colors.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              key: Key('$keyPrefix-$setNumber'),
              borderRadius: BorderRadius.circular(AppTokens.radiusFull),
              onTap: onToggleDone,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: done
                            ? colors.primary
                            : colors.surfaceContainerLowest,
                        shape: BoxShape.circle,
                        border: done
                            ? null
                            : Border.all(color: colors.outlineVariant),
                      ),
                      child: Icon(
                        done ? Icons.check : Icons.radio_button_unchecked,
                        size: 14,
                        color: done
                            ? colors.onPrimary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Set $setNumber',
                        style: HomeBaseTypography.labelMd(
                          color: done ? colors.primary : colors.onSurface,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _SetCircleIconButton(
            buttonKey: Key('$keyPrefix-dec-$setNumber'),
            icon: Icons.remove,
            tooltip: 'Decrease reps for Set $setNumber',
            onTap: onDecreaseReps,
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 46),
            child: Text(
              '$reps reps',
              textAlign: TextAlign.center,
              style: HomeBaseTypography.monoSm(color: colors.onSurface),
            ),
          ),
          const SizedBox(width: 6),
          _SetCircleIconButton(
            buttonKey: Key('$keyPrefix-inc-$setNumber'),
            icon: Icons.add,
            tooltip: 'Increase reps for Set $setNumber',
            onTap: onIncreaseReps,
          ),
          const SizedBox(width: 4),
          Opacity(
            opacity: canRemove ? 1.0 : 0.4,
            child: Tooltip(
              message: 'Remove Set $setNumber',
              child: Material(
                type: MaterialType.transparency,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  key: Key('$keyPrefix-remove-$setNumber'),
                  customBorder: const CircleBorder(),
                  onTap: canRemove ? onRemove : null,
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: Icon(
                      Icons.close,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetCircleIconButton extends StatelessWidget {
  const _SetCircleIconButton({
    required this.buttonKey,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: colors.surfaceContainerLowest,
        shape: CircleBorder(side: BorderSide(color: colors.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          key: buttonKey,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 28,
            height: 28,
            child: Icon(icon, size: 15, color: colors.onSurface),
          ),
        ),
      ),
    );
  }
}

class _RadialWorkoutTimer extends StatelessWidget {
  const _RadialWorkoutTimer({
    super.key,
    required this.progress,
    required this.timeText,
    required this.caption,
  });

  final double progress;
  final String timeText;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      width: 236,
      height: 236,
      child: CustomPaint(
        painter: _RadialTimerPainter(
          progress: progress,
          trackColor: colors.outlineVariant.withValues(alpha: 0.45),
          activeColor: colors.primary,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                timeText,
                style: HomeBaseTypography.monoLg(color: colors.onSurface)
                    .copyWith(
                      fontSize: 40,
                      fontWeight: HomeBaseTypography.resolveWeight(
                        regular: FontWeight.w700,
                        macOs: FontWeight.w400,
                      ),
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                caption,
                style: HomeBaseTypography.bodyMd(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadialTimerPainter extends CustomPainter {
  const _RadialTimerPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
  });

  final double progress;
  final Color trackColor;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 14.0;
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    final clamped = progress.clamp(0.0, 1.0);
    if (clamped > 0) {
      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      final sweepAngle = 2 * math.pi * clamped;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweepAngle,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_RadialTimerPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.activeColor != activeColor;
  }
}

class _DialogActionButton extends StatelessWidget {
  const _DialogActionButton({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.iconColor,
    required this.textColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconColor;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: HomeBaseTypography.labelLg(color: textColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditSplitDialog extends StatefulWidget {
  const _EditSplitDialog({required this.split});

  final WorkoutRoutine split;

  @override
  State<_EditSplitDialog> createState() => _EditSplitDialogState();
}

class _EditSplitDialogState extends State<_EditSplitDialog> {
  late final TextEditingController _nameCtrl;
  late final Set<int> _selectedWeekdays;
  late final List<WorkoutExercise> _exercisesDraft;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.split.name);
    _selectedWeekdays = widget.split.scheduledWeekdays.toSet();
    _exercisesDraft = List<WorkoutExercise>.from(widget.split.exercises);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _editDraftExercise(int index) async {
    final updated = await showHomeBaseDialog<WorkoutExercise>(
      context: context,
      barrierDismissible: true,
      builder: (_) =>
          _EditWorkoutDialog(initialExercise: _exercisesDraft[index]),
    );
    if (updated != null && mounted) {
      setState(() => _exercisesDraft[index] = updated);
    }
  }

  void _save() {
    final cleanName = _nameCtrl.text.trim();
    if (cleanName.isEmpty) {
      setState(() => _nameError = 'Enter a split name');
      return;
    }
    final days = _selectedWeekdays.toList()..sort();
    Navigator.of(context).pop((
      name: cleanName,
      scheduledWeekdays: days,
      exercises: List<WorkoutExercise>.from(_exercisesDraft),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxListHeight = screenHeight > 0
        ? math.min(200.0, screenHeight * 0.3)
        : 200.0;

    return Dialog(
      insetPadding: AppTokens.dialogInsetPaddingWide,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppTokens.dialogMaxWidthWide,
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
                      child: Text(
                        'Edit Split',
                    style: HomeBaseTypography.titleLg(color: colors.onSurface),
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
                  tooltip: 'Close edit split',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Split Name',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('edit-split-name-input'),
              controller: _nameCtrl,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              decoration: InputDecoration(
                errorText: _nameError,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Repeat Days',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 6),
            _WeekdayPickerRow(
              keyPrefix: 'edit-split-day',
              selectedWeekdays: _selectedWeekdays,
              onToggle: (day) {
                setState(() {
                  if (_selectedWeekdays.contains(day)) {
                    _selectedWeekdays.remove(day);
                  } else {
                    _selectedWeekdays.add(day);
                  }
                });
              },
            ),
            const SizedBox(height: 12),
            Text(
              'Exercises',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 6),
            if (_exercisesDraft.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No exercises in this split.',
                  style: HomeBaseTypography.bodyMd(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxListHeight),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int i = 0; i < _exercisesDraft.length; i++) ...[
                        if (i > 0) const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusMd,
                            ),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _exercisesDraft[i].name,
                                      style: HomeBaseTypography.labelMd(
                                        color: colors.onSurface,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      _exercisesDraft[i].target,
                                      style: HomeBaseTypography.labelSm(
                                        color: colors.onSurfaceVariant,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => _editDraftExercise(i),
                                visualDensity: VisualDensity.compact,
                                iconSize: 18,
                                color: colors.primary,
                                icon: const Icon(Icons.edit_outlined),
                                tooltip: 'Edit ${_exercisesDraft[i].name}',
                              ),
                              IconButton(
                                onPressed: () {
                                  setState(() => _exercisesDraft.removeAt(i));
                                },
                                visualDensity: VisualDensity.compact,
                                iconSize: 18,
                                color: colors.onSurfaceVariant,
                                icon: const Icon(Icons.close),
                                tooltip: 'Remove ${_exercisesDraft[i].name}',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: _save,
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  child: const Text('Save Changes'),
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

class _EditWorkoutDialog extends StatefulWidget {
  const _EditWorkoutDialog({required this.initialExercise});

  final WorkoutExercise initialExercise;

  @override
  State<_EditWorkoutDialog> createState() => _EditWorkoutDialogState();
}

class _EditWorkoutDialogState extends State<_EditWorkoutDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _setsCtrl;
  late final TextEditingController _repsCtrl;
  late WorkoutTargetType _targetType;
  late Duration _targetDuration;

  @override
  void initState() {
    super.initState();
    final ex = widget.initialExercise;
    _nameCtrl = TextEditingController(text: ex.name);

    final hasSetsReps = RegExp(r'\d+\s*[×xX]\s*\d+').hasMatch(ex.target);
    final parsedDur = WorkoutViewModel.parseDurationSeconds(
      ex.target,
      WorkoutTargetType.duration,
    );
    final isDuration =
        ex.targetType == WorkoutTargetType.duration ||
        (!hasSetsReps && parsedDur != null && parsedDur > 0);

    if (isDuration) {
      _targetType = WorkoutTargetType.duration;
      _targetDuration = Duration(seconds: parsedDur ?? 45);
      _setsCtrl = TextEditingController(text: '3');
      _repsCtrl = TextEditingController(text: '12');
    } else {
      _targetType = WorkoutTargetType.reps;
      final parsed = WorkoutViewModel.parseSetsAndReps(ex.target);
      _setsCtrl = TextEditingController(text: parsed.sets.toString());
      _repsCtrl = TextEditingController(text: (parsed.reps ?? 12).toString());
      _targetDuration = const Duration(seconds: 45);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _setsCtrl.dispose();
    _repsCtrl.dispose();
    super.dispose();
  }

  Future<void> _openDurationPicker() async {
    final picked = await showHomeBaseDialog<Duration>(
      context: context,
      barrierDismissible: true,
      builder: (_) =>
          _GoogleClockDurationDialog(initialDuration: _targetDuration),
    );
    if (picked != null && picked.inSeconds > 0 && mounted) {
      setState(() => _targetDuration = picked);
    }
  }

  String? _nameError;

  void _save() {
    final cleanName = _nameCtrl.text.trim();
    if (cleanName.isEmpty) {
      setState(() => _nameError = 'Enter an exercise name');
      return;
    }

    final String resolvedTarget;
    if (_targetType == WorkoutTargetType.duration) {
      resolvedTarget = HomeBaseFormatters.formatDurationCompact(
        _targetDuration,
      );
    } else {
      final sets = (int.tryParse(_setsCtrl.text.trim()) ?? 3).clamp(1, 99);
      final reps = (int.tryParse(_repsCtrl.text.trim()) ?? 12).clamp(1, 999);
      resolvedTarget = '$sets × $reps reps';
    }

    Navigator.of(context).pop(
      WorkoutExercise(
        name: cleanName,
        target: resolvedTarget,
        targetType: _targetType,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Dialog(
      insetPadding: AppTokens.dialogInsetPaddingWide,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppTokens.dialogMaxWidthWide,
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
                      child: Text(
                        'Edit Workout',
                    style: HomeBaseTypography.titleLg(color: colors.onSurface),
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
                  tooltip: 'Close edit workout',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Exercise Name',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('edit-workout-name-input'),
              controller: _nameCtrl,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              decoration: InputDecoration(
                errorText: _nameError,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Target Type',
              style: HomeBaseTypography.labelMd(color: colors.onSurface),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _TargetTypeToggle(
                    label: 'Target Reps',
                    selected: _targetType == WorkoutTargetType.reps,
                    onTap: () =>
                        setState(() => _targetType = WorkoutTargetType.reps),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TargetTypeToggle(
                    label: 'Target Duration',
                    selected: _targetType == WorkoutTargetType.duration,
                    onTap: () => setState(
                      () => _targetType = WorkoutTargetType.duration,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_targetType == WorkoutTargetType.duration) ...[
              Text(
                'Target Duration',
                style: HomeBaseTypography.labelSm(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              _DurationPickerButton(
                key: const Key('edit-workout-duration-picker-button'),
                duration: _targetDuration,
                onTap: _openDurationPicker,
              ),
            ] else ...[
              Text(
                'Target Sets & Reps',
                style: HomeBaseTypography.labelSm(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: _NumericStepperField(
                      label: 'Sets',
                      fieldKey: const Key('edit-workout-sets-input'),
                      stepperKeyPrefix: 'edit-stepper',
                      controller: _setsCtrl,
                      min: 1,
                      max: 99,
                      fallbackValue: 3,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(
                      left: 8,
                      right: 8,
                      top: 16,
                    ),
                    child: Text(
                      '×',
                      style: HomeBaseTypography.titleLg(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _NumericStepperField(
                      label: 'Reps',
                      fieldKey: const Key('edit-workout-reps-input'),
                      stepperKeyPrefix: 'edit-stepper',
                      controller: _repsCtrl,
                      min: 1,
                      max: 999,
                      fallbackValue: 12,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: _save,
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  child: const Text('Save Workout'),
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

class _EditTrackedWorkoutDialog extends StatefulWidget {
  const _EditTrackedWorkoutDialog({required this.entry});

  final CompletedWorkoutLog entry;

  @override
  State<_EditTrackedWorkoutDialog> createState() =>
      _EditTrackedWorkoutDialogState();
}

class _EditTrackedWorkoutDialogState extends State<_EditTrackedWorkoutDialog> {
  late List<({int reps, bool done})> _setLogs;
  late int _defaultRepsPerSet;
  late Duration _duration;

  bool get _isSetsLog => widget.entry.totalSets != null;

  @override
  void initState() {
    super.initState();
    final parsed = WorkoutViewModel.parseSetsAndReps(widget.entry.target);
    _defaultRepsPerSet = parsed.reps ?? 10;
    if (widget.entry.setLogs != null && widget.entry.setLogs!.isNotEmpty) {
      _setLogs = List<({int reps, bool done})>.from(widget.entry.setLogs!);
    } else {
      final totalSets = widget.entry.totalSets ?? parsed.sets;
      final doneSets = widget.entry.completedSets ?? 0;
      _setLogs = List.generate(
        totalSets,
        (i) => (reps: _defaultRepsPerSet, done: i < doneSets),
      );
    }
    _duration = Duration(
      seconds: widget.entry.elapsedSeconds > 0 ? widget.entry.elapsedSeconds : 1,
    );
  }

  Future<void> _pickDuration() async {
    final picked = await showHomeBaseDialog<Duration>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _GoogleClockDurationDialog(initialDuration: _duration),
    );
    if (picked != null && picked.inSeconds > 0 && mounted) {
      setState(() => _duration = picked);
    }
  }

  void _save() {
    if (_isSetsLog) {
      final doneSets = _setLogs.where((s) => s.done).length;
      final totalReps = _setLogs
          .where((s) => s.done)
          .fold<int>(0, (sum, s) => sum + s.reps);
      Navigator.of(context).pop((
        elapsedSeconds: null,
        completedSets: doneSets,
        totalSets: _setLogs.length,
        totalReps: totalReps,
        setLogs: List<({int reps, bool done})>.from(_setLogs),
      ));
    } else {
      Navigator.of(context).pop((
        elapsedSeconds: _duration.inSeconds,
        completedSets: null,
        totalSets: null,
        totalReps: null,
        setLogs: null,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxListHeight = screenHeight > 0
        ? math.min(240.0, screenHeight * 0.35)
        : 240.0;
    final doneCount = _setLogs.where((s) => s.done).length;
    final doneReps = _setLogs
        .where((s) => s.done)
        .fold<int>(0, (sum, s) => sum + s.reps);

    return Dialog(
      insetPadding: _isSetsLog
          ? AppTokens.dialogInsetPaddingWide
          : AppTokens.dialogInsetPaddingMedium,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _isSetsLog
              ? AppTokens.dialogMaxWidthWide
              : AppTokens.dialogMaxWidthMedium,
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Edit Tracked Workout',
                            style: HomeBaseTypography.titleLg(
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${widget.entry.exerciseName} · ${widget.entry.splitName}',
                            style: HomeBaseTypography.labelSm(
                              color: colors.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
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
                      tooltip: 'Close edit tracked workout',
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_isSetsLog) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'LOG SETS & REPS',
                          style: HomeBaseTypography.labelSm(
                            color: colors.onSurfaceVariant,
                          ).copyWith(letterSpacing: 0.7),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$doneCount/${_setLogs.length} · $doneReps reps',
                        style: HomeBaseTypography.monoSm(color: colors.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxListHeight),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (int i = 0; i < _setLogs.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            _SetLogRow(
                              keyPrefix: 'edit-tracked-set',
                              setNumber: i + 1,
                              reps: _setLogs[i].reps,
                              done: _setLogs[i].done,
                              canRemove: _setLogs.length > 1,
                              onToggleDone: () {
                                setState(() {
                                  final item = _setLogs[i];
                                  _setLogs[i] = (
                                    reps: item.reps,
                                    done: !item.done,
                                  );
                                });
                              },
                              onDecreaseReps: () {
                                setState(() {
                                  final item = _setLogs[i];
                                  _setLogs[i] = (
                                    reps: (item.reps - 1).clamp(1, 999),
                                    done: item.done,
                                  );
                                });
                              },
                              onIncreaseReps: () {
                                setState(() {
                                  final item = _setLogs[i];
                                  _setLogs[i] = (
                                    reps: (item.reps + 1).clamp(1, 999),
                                    done: item.done,
                                  );
                                });
                              },
                              onRemove: () {
                                if (_setLogs.length <= 1) return;
                                setState(() => _setLogs.removeAt(i));
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Material(
                    color: colors.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      mouseCursor: WidgetStateMouseCursor.clickable,
                      key: const Key('edit-tracked-add-set-button'),
                      onTap: () {
                        setState(() {
                          _setLogs.add((
                            reps: _defaultRepsPerSet,
                            done: false,
                          ));
                        });
                      },
                      hoverColor: hb.surfaceVariantTint,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add, size: 16, color: colors.primary),
                            const SizedBox(width: 6),
                            Text(
                              'Add Set',
                              style: HomeBaseTypography.labelMd(
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  Text(
                    'Logged Duration',
                    style: HomeBaseTypography.labelSm(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _DurationPickerButton(
                    key: const Key('edit-tracked-duration-button'),
                    duration: _duration,
                    onTap: _pickDuration,
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: _save,
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('Save Changes'),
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
