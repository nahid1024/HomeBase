import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/workout_models.dart';
import '../../../core/motion/app_motion.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/homebase_app_bar.dart';
import '../../../core/widgets/homebase_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../view_models/workout_view_model.dart';

class WorkoutTrackerView extends StatefulWidget {
  const WorkoutTrackerView({
    super.key,
    required this.viewModel,
    this.entranceEpoch = 0,
  });

  final WorkoutViewModel viewModel;
  final int entranceEpoch;

  @override
  State<WorkoutTrackerView> createState() => _WorkoutTrackerViewState();
}

class _WorkoutTrackerViewState extends State<WorkoutTrackerView> {
  bool _showCreateForm = false;
  WorkoutTargetType _targetType = WorkoutTargetType.reps;
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _targetCtrl = TextEditingController();
  final TextEditingController _exercisesCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    _exercisesCtrl.dispose();
    super.dispose();
  }

  void _submitWorkout() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final exCount = int.tryParse(_exercisesCtrl.text.trim()) ?? 5;
    widget.viewModel.addWorkout(
      name: name,
      targetType: _targetType,
      targetLabel: _targetCtrl.text,
      exerciseCount: exCount,
    );
    _nameCtrl.clear();
    _targetCtrl.clear();
    _exercisesCtrl.clear();
    setState(() => _showCreateForm = false);
  }

  Future<void> _openWorkoutModal(WorkoutRoutine routine) async {
    widget.viewModel.startWorkout(routine);
    await showHomeBaseDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return ListenableBuilder(
          listenable: widget.viewModel,
          builder: (context, _) {
            final colors = context.colors;
            final vm = widget.viewModel;
            final active = vm.activeWorkout;
            if (active == null) {
              return const SizedBox.shrink();
            }

            return Dialog(
              backgroundColor: colors.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.radiusXl),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const StatusBadge(label: 'Workout Started'),
                        IconButton(
                          onPressed: () {
                            vm.dismissWorkout();
                            Navigator.of(dialogContext).pop();
                          },
                          icon: Icon(
                            Icons.close,
                            size: 20,
                            color: colors.onSurfaceVariant,
                          ),
                          tooltip: 'Minimize workout',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      active.name,
                      style: HomeBaseTypography.headlineMd(
                        color: colors.onSurface,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Target: ${active.targetLabel}',
                      style: HomeBaseTypography.bodyMd(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      HomeBaseFormatters.formatMmSs(vm.elapsedSeconds),
                      style: HomeBaseTypography.monoLg(color: colors.primary),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: vm.togglePauseWorkout,
                            style: OutlinedButton.styleFrom(
                              backgroundColor: colors.surfaceContainerLow,
                              side: BorderSide(color: colors.outlineVariant),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: const StadiumBorder(),
                            ),
                            child: AnimatedSwitcher(
                              duration: AppMotion.resolveDuration(
                                context,
                                AppMotion.micro,
                              ),
                              child: Text(
                                vm.isTimerRunning ? 'Pause' : 'Resume',
                                key: ValueKey<bool>(vm.isTimerRunning),
                                style: HomeBaseTypography.labelLg(
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              vm.finishWorkout();
                              Navigator.of(dialogContext).pop();
                            },
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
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
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (widget.viewModel.activeWorkout != null) {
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
              return SingleChildScrollView(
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
                                    '${vm.completedThisWeek} of ${vm.weeklyGoal} Workouts',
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

                    // Routines Header & New Workout Button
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
                                      'ROUTINES',
                                      style: HomeBaseTypography.labelMd(
                                        color: colors.onSurfaceVariant,
                                      ).copyWith(letterSpacing: 0.8),
                                    ),
                                    Text(
                                      'Tap any routine to start timer',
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
                                      'Workout Name',
                                      style: HomeBaseTypography.labelMd(
                                        color: colors.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    TextField(
                                      controller: _nameCtrl,
                                      decoration: const InputDecoration(
                                        hintText:
                                            'e.g., Leg Day or HIIT Sprint',
                                        isDense: true,
                                        border: OutlineInputBorder(),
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
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _targetType ==
                                                        WorkoutTargetType
                                                            .duration
                                                    ? 'Target Duration (e.g., 45s holds)'
                                                    : 'Target Reps (e.g., 3 x 12 reps)',
                                                style:
                                                    HomeBaseTypography.labelSm(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                              const SizedBox(height: 4),
                                              TextField(
                                                controller: _targetCtrl,
                                                style:
                                                    HomeBaseTypography.monoSm(
                                                      color: colors.onSurface,
                                                    ),
                                                decoration: InputDecoration(
                                                  hintText:
                                                      _targetType ==
                                                          WorkoutTargetType
                                                              .duration
                                                      ? '45s holds'
                                                      : '3 x 12 reps',
                                                  isDense: true,
                                                  border:
                                                      const OutlineInputBorder(),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Exercises',
                                                style:
                                                    HomeBaseTypography.labelSm(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                              const SizedBox(height: 4),
                                              TextField(
                                                controller: _exercisesCtrl,
                                                keyboardType:
                                                    TextInputType.number,
                                                style:
                                                    HomeBaseTypography.monoSm(
                                                      color: colors.onSurface,
                                                    ),
                                                decoration:
                                                    const InputDecoration(
                                                      hintText: '5',
                                                      isDense: true,
                                                      border:
                                                          OutlineInputBorder(),
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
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
                                          onPressed: _submitWorkout,
                                          style: FilledButton.styleFrom(
                                            shape: const StadiumBorder(),
                                          ),
                                          child: const Text('Save Workout'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Workout Cards
                          for (int i = 0; i < vm.workouts.length; i++) ...[
                            if (i > 0)
                              const SizedBox(height: AppTokens.cardGap),
                            _WorkoutRoutineCard(
                              routine: vm.workouts[i],
                              onTap: () => _openWorkoutModal(vm.workouts[i]),
                            ),
                          ],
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

class _WorkoutRoutineCard extends StatelessWidget {
  const _WorkoutRoutineCard({required this.routine, required this.onTap});

  final WorkoutRoutine routine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;

    return HomeBaseCard(
      onTap: onTap,
      borderColor: routine.isToday ? colors.primary : colors.outlineVariant,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            routine.name,
                            style: HomeBaseTypography.titleLg(
                              color: colors.onSurface,
                            ),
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
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusFull,
                              ),
                            ),
                            child: Text(
                              'Today',
                              style: HomeBaseTypography.labelSm(
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${routine.exerciseCount} exercises · ${routine.durationMinutes}m · Target: ${routine.targetLabel}',
                      style: HomeBaseTypography.bodyMd(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: routine.isToday
                      ? colors.primary
                      : colors.surfaceContainerLow,
                  shape: BoxShape.circle,
                  border: routine.isToday
                      ? null
                      : Border.all(color: colors.outlineVariant),
                ),
                child: Icon(
                  Icons.play_arrow,
                  size: 20,
                  color: routine.isToday ? colors.onPrimary : colors.onSurface,
                ),
              ),
            ],
          ),
          if (routine.exercises.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(color: colors.outlineVariant, height: 1),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final ex in routine.exercises)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(
                        AppTokens.radiusFull,
                      ),
                    ),
                    child: Text(
                      ex,
                      style: HomeBaseTypography.labelSm(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
