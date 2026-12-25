import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/pomodoro_models.dart';
import '../../../core/motion/app_motion.dart';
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
import '../view_models/pomodoro_view_model.dart';

class PomodoroView extends StatelessWidget {
  const PomodoroView({
    super.key,
    required this.viewModel,
    required this.myDayViewModel,
    this.entranceEpoch = 0,
  });

  final PomodoroViewModel viewModel;
  final MyDayViewModel myDayViewModel;
  final int entranceEpoch;

  Future<void> _pickFocusTask(BuildContext context) async {
    final activeTodos = myDayViewModel.todos
        .where((t) => !t.isCompleted)
        .toList();
    if (activeTodos.isEmpty) return;

    final chosen = await showHomeBaseBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        return Padding(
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
              Text(
                'Link Task from MyDay',
                style: HomeBaseTypography.titleLg(color: colors.onSurface),
              ),
              const SizedBox(height: 12),
              for (final todo in activeTodos)
                ListTile(
                  leading: Icon(
                    Icons.task_alt,
                    color: colors.primary,
                    size: 20,
                  ),
                  title: Text(
                    todo.title,
                    style: HomeBaseTypography.bodyLg(
                      color: colors.onSurface,
                    ),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(todo.title),
                ),
            ],
          ),
        );
      },
    );
    if (chosen != null) {
      viewModel.setLinkedTask(chosen);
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
                    // 3-Mode Segmented Pill Switcher with sliding indicator
                    HomeBaseStaggeredEntrance(
                      index: 0,
                      epoch: entranceEpoch,
                      child: _SlidingModeSwitcher(
                        selectedMode: state.mode,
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Session ${state.sessionIndex} of ${state.totalSessions}',
                                  style: HomeBaseTypography.labelMd(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                StatusBadge(
                                  label: state.dndEnabled
                                      ? 'DND On'
                                      : 'DND Off',
                                  icon: Icons.do_not_disturb_on_outlined,
                                  backgroundColor: state.dndEnabled
                                      ? hb.surfaceVariantTint
                                      : colors.surfaceContainer,
                                  foregroundColor: state.dndEnabled
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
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

                            // Controls: Reset, Start/Pause, Skip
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
                                      onPressed: viewModel.toggleStartPause,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: colors.primary,
                                        foregroundColor: colors.onPrimary,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 14,
                                        ),
                                        shape: const StadiumBorder(),
                                      ),
                                      child: AnimatedSwitcher(
                                        duration: AppMotion.resolveDuration(
                                          context,
                                          AppMotion.micro,
                                        ),
                                        switchInCurve:
                                            AppMotion.emphasizedDecelerate,
                                        switchOutCurve:
                                            AppMotion.emphasizedAccelerate,
                                        child: Row(
                                          key: ValueKey<bool>(state.isRunning),
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              state.isRunning
                                                  ? Icons.pause
                                                  : Icons.play_arrow,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                state.isRunning
                                                    ? 'Pause'
                                                    : 'Start Focus',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    HomeBaseTypography.labelLg(
                                                      color: colors.onPrimary,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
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
                          Text(
                            'FOCUSING ON',
                            style: HomeBaseTypography.labelMd(
                              color: colors.onSurfaceVariant,
                            ).copyWith(letterSpacing: 0.8),
                          ),
                          const SizedBox(height: 10),
                          HomeBaseCard(
                            onTap: () => _pickFocusTask(context),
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
                                    Icons.task_alt,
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
                                        'Linked from MyDay · Deep Work',
                                        style: HomeBaseTypography.labelSm(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  state.completedSessionsLabel,
                                  style: HomeBaseTypography.monoSm(
                                    color: colors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Focus Mode Toggles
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
                                              'Do Not Disturb',
                                              style: HomeBaseTypography.titleMd(
                                                color: colors.onSurface,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Silence notifications during focus',
                                              style: HomeBaseTypography.bodyMd(
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      HomeBaseSwitch(
                                        value: state.dndEnabled,
                                        onChanged: viewModel.setDnd,
                                        semanticsLabel:
                                            'Toggle Do Not Disturb',
                                      ),
                                    ],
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

class _SlidingModeSwitcher extends StatelessWidget {
  const _SlidingModeSwitcher({
    required this.selectedMode,
    required this.onSelect,
  });

  final PomodoroMode selectedMode;
  final ValueChanged<PomodoroMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const modes = PomodoroMode.values;
    final selectedIndex = modes.indexOf(selectedMode);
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
                                  color: mode == selectedMode
                                      ? colors.onSurface
                                      : colors.onSurfaceVariant,
                                ),
                                child: Text(
                                  mode.label,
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
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 10) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;

    canvas.drawCircle(center, radius, trackPaint);

    final remainingFraction = (1.0 - progress).clamp(0.0, 1.0);
    if (remainingFraction <= 0) return;

    final arcPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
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
        oldDelegate.progressColor != progressColor;
  }
}
