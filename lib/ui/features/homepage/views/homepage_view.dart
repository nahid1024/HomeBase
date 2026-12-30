import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/app_destination.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/homebase_app_bar.dart';
import '../../../core/widgets/homebase_card.dart';
import '../../../core/widgets/homebase_refreshable.dart';
import '../../../core/widgets/status_badge.dart';
import '../../expenses/view_models/expense_view_model.dart';
import '../../myday/view_models/myday_view_model.dart';
import '../../pomodoro/view_models/pomodoro_view_model.dart';
import '../../settings/view_models/settings_view_model.dart';
import '../../sync/google_drive_sync_controller.dart';
import '../../workouts/view_models/workout_view_model.dart';

class HomepageView extends StatefulWidget {
  const HomepageView({
    super.key,
    required this.myDayViewModel,
    required this.pomodoroViewModel,
    required this.expenseViewModel,
    required this.workoutViewModel,
    required this.settingsViewModel,
    required this.onNavigate,
    this.syncController,
    this.entranceEpoch = 0,
  });

  final MyDayViewModel myDayViewModel;
  final PomodoroViewModel pomodoroViewModel;
  final ExpenseViewModel expenseViewModel;
  final WorkoutViewModel workoutViewModel;
  final SettingsViewModel settingsViewModel;
  final GoogleDriveSyncController? syncController;
  final ValueChanged<AppDestination> onNavigate;
  final int entranceEpoch;

  @override
  State<HomepageView> createState() => _HomepageViewState();
}

class _HomepageViewState extends State<HomepageView> {
  late DateTime _now;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final merged = Listenable.merge([
      widget.myDayViewModel,
      widget.pomodoroViewModel,
      widget.expenseViewModel,
      widget.workoutViewModel,
      widget.settingsViewModel,
    ]);

    return Column(
      children: [
        const HomeBaseAppBar(title: 'HomeBase', showLogo: true),
        Expanded(
          child: ListenableBuilder(
            listenable: merged,
            builder: (context, _) {
              final myDay = widget.myDayViewModel;
              final pomo = widget.pomodoroViewModel.state;
              final expense = widget.expenseViewModel;
              final workout = widget.workoutViewModel;
              final settings = widget.settingsViewModel.settings;

              final nextBlock = myDay.nextRoutineBlock;
              final nextEvent = myDay.nextCalendarEvent;
              final primaryBudget = expense.primaryBudget;
              final todayWorkout = workout.todayWorkout;

              return HomeBaseRefreshable(
                syncController: widget.syncController,
                onRefreshExtras: () => myDay.syncCalendarEvents(
                  connected: settings.calendarSyncConnected,
                  selectedCalendarIds: settings.selectedCalendarIds,
                  use24HourClock: settings.use24HourClock,
                ),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.pageMargin,
                    vertical: 20,
                  ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Clock Hero & Active Routine Profile
                    HomeBaseStaggeredEntrance(
                      index: 0,
                      epoch: widget.entranceEpoch,
                      child: HomeBaseCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        HomeBaseFormatters.formatDateHeader(
                                          _now,
                                        ),
                                        style: HomeBaseTypography.labelMd(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        HomeBaseFormatters.formatClock(
                                          _now,
                                          use24Hour: settings.use24HourClock,
                                        ),
                                        key: const Key('live-clock-text'),
                                        style: HomeBaseTypography.monoLg(
                                          color: colors.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusBadge(
                                  label: myDay.activeProfile.name,
                                  leadingDotColor: myDay.isPaused
                                      ? colors.secondary
                                      : colors.primary,
                                  backgroundColor: myDay.isPaused
                                      ? colors.surfaceContainer
                                      : hb.surfaceVariantTint,
                                  foregroundColor: myDay.isPaused
                                      ? colors.secondary
                                      : colors.primary,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Divider(color: colors.outlineVariant, height: 1),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: HomeBaseAnimatedText(
                                    myDay.routineStatusLine,
                                    style: HomeBaseTypography.bodyMd(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Material(
                                  color: colors.surfaceContainerLow,
                                  shape: StadiumBorder(
                                    side: BorderSide(
                                      color: colors.outlineVariant,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    mouseCursor: WidgetStateMouseCursor.clickable,
                                    onTap: myDay.cycleProfile,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.swap_horiz,
                                            size: 16,
                                            color: colors.onSurface,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Switch',
                                            style: HomeBaseTypography.labelMd(
                                              color: colors.onSurface,
                                            ),
                                          ),
                                        ],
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
                    const SizedBox(height: AppTokens.sectionGap),

                    // Next Up Spotlight
                    HomeBaseStaggeredEntrance(
                      index: 1,
                      epoch: widget.entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SectionHeader(
                            title: 'NEXT UP',
                            trailing: Text(
                              'Today',
                              style: HomeBaseTypography.labelSm(
                                color: colors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          HomeBaseCard(
                            onTap: () =>
                                widget.onNavigate(AppDestination.myDay),
                            child: Column(
                              children: [
                                if (nextBlock == null && nextEvent == null)
                                  _SpotlightRow(
                                    icon: Icons.event_available_outlined,
                                    iconBg: hb.surfaceVariantTint,
                                    iconFg: colors.primary,
                                    title: 'Nothing scheduled yet',
                                    subtitle:
                                        'Tap to plan your routine in MyDay',
                                    timeText: 'Today',
                                    timeColor: colors.onSurfaceVariant,
                                  ),
                                if (nextBlock != null)
                                  _SpotlightRow(
                                    icon: Icons.schedule_outlined,
                                    iconBg: hb.surfaceVariantTint,
                                    iconFg: colors.primary,
                                    title: nextBlock.title,
                                    subtitle:
                                        'Day Planner · ${nextBlock.durationMinutes}m focus block',
                                    timeText: HomeBaseFormatters.formatTimeOfDay(
                                      nextBlock.time,
                                      use24Hour: settings.use24HourClock,
                                    ),
                                    timeColor: colors.primary,
                                  ),
                                if (nextBlock != null && nextEvent != null) ...[
                                  const SizedBox(height: 12),
                                  Divider(
                                    color: colors.outlineVariant,
                                    height: 1,
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (nextEvent != null)
                                  _SpotlightRow(
                                    icon: Icons.event_outlined,
                                    iconBg: colors.surfaceContainerLow,
                                    iconFg: colors.secondary,
                                    title: nextEvent.title,
                                    subtitle:
                                        'Calendar · ${nextEvent.subtitle}',
                                    timeText: nextEvent.time,
                                    timeColor: colors.secondary,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Command Center Bento Cards
                    HomeBaseStaggeredEntrance(
                      index: 2,
                      epoch: widget.entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SectionHeader(
                            title: 'COMMAND CENTER',
                            trailing: Text(
                              'Tap a card to open',
                              style: HomeBaseTypography.labelSm(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),

                          // MyDay Summary Card (Full Width)
                          HomeBaseCard(
                            onTap: () =>
                                widget.onNavigate(AppDestination.myDay),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.today_outlined,
                                      size: 20,
                                      color: colors.primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'MyDay',
                                        style: HomeBaseTypography.titleMd(
                                          color: colors.onSurface,
                                        ),
                                      ),
                                    ),
                                    StatusBadge(
                                      label: '${myDay.remainingTodosCount} left',
                                      tabular: true,
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      Icons.chevron_right,
                                      size: 18,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                HomeBaseAnimatedText(
                                  '${myDay.completedTodosCount} of ${myDay.totalTodosCount} todos completed · ${myDay.events.length} upcoming events',
                                  style: HomeBaseTypography.bodyMd(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                HomeBaseProgressBar(
                                  value: myDay.todoProgress,
                                  minHeight: 8,
                                  backgroundColor: colors.surfaceContainer,
                                  color: colors.primary,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.cardGap),

                    // 2-Column Compact Cards (Pomodoro + Workouts)
                    HomeBaseStaggeredEntrance(
                      index: 3,
                      epoch: widget.entranceEpoch,
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: HomeBaseCard(
                                onTap: () =>
                                    widget.onNavigate(AppDestination.pomodoro),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.timer_outlined,
                                          size: 20,
                                          color: colors.secondary,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            'Pomodoro',
                                            style: HomeBaseTypography.titleMd(
                                              color: colors.onSurface,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          size: 18,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          HomeBaseFormatters.formatMmSs(
                                            pomo.remainingSeconds,
                                          ),
                                          style: HomeBaseTypography.monoMd(
                                            color: colors.secondary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${pomo.isRunning ? "Focusing" : "Focus ready"} · ${pomo.dndEnabled ? "DND on" : "DND off"}',
                                          style: HomeBaseTypography.bodyMd(
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: AppTokens.cardGap),
                            Expanded(
                              child: HomeBaseCard(
                                onTap: () =>
                                    widget.onNavigate(AppDestination.workouts),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.fitness_center_outlined,
                                          size: 20,
                                          color: colors.primary,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            'Workouts',
                                            style: HomeBaseTypography.titleMd(
                                              color: colors.onSurface,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          size: 18,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          todayWorkout?.name ?? 'Workout',
                                          style: HomeBaseTypography.titleMd(
                                            color: colors.onSurface,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          todayWorkout != null
                                              ? '${todayWorkout.exerciseCount} exercises · ${todayWorkout.durationMinutes}m'
                                              : 'Tap to create routine',
                                          style: HomeBaseTypography.bodyMd(
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTokens.cardGap),

                    // Expense Tracker Summary Card (Full Width)
                    HomeBaseStaggeredEntrance(
                      index: 4,
                      epoch: widget.entranceEpoch,
                      child: HomeBaseCard(
                        onTap: () => widget.onNavigate(AppDestination.expenses),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.account_balance_wallet_outlined,
                                  size: 20,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Expense Tracker',
                                    style: HomeBaseTypography.titleMd(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                                if (primaryBudget != null)
                                  HomeBaseAnimatedText(
                                    '${HomeBaseFormatters.formatCurrency(primaryBudget.remaining, settings.currencySymbol, showDecimals: false)} left',
                                    style: HomeBaseTypography.monoSm(
                                      color: hb.success,
                                    ),
                                  ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.chevron_right,
                                  size: 18,
                                  color: colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (primaryBudget != null) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      primaryBudget.name,
                                      style: HomeBaseTypography.bodyMd(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  HomeBaseAnimatedText(
                                    '${HomeBaseFormatters.formatCurrency(primaryBudget.spent, settings.currencySymbol, showDecimals: false)} / ${HomeBaseFormatters.formatCurrency(primaryBudget.limit, settings.currencySymbol, showDecimals: false)}',
                                    style: HomeBaseTypography.monoSm(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              HomeBaseProgressBar(
                                value: primaryBudget.progress,
                                minHeight: 8,
                                backgroundColor: colors.surfaceContainer,
                                color: colors.primary,
                              ),
                              const SizedBox(height: 12),
                            ],
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (primaryBudget == null &&
                                    expense.accounts.isEmpty)
                                  Text(
                                    'No accounts or budgets yet · Tap to set up',
                                    style: HomeBaseTypography.bodyMd(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                for (final acc in expense.accounts.take(2))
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
                                      '${acc.name} ${HomeBaseFormatters.formatCurrency(acc.balance, settings.currencySymbol, showDecimals: false)}',
                                      style: HomeBaseTypography.monoSm(
                                        color: colors.onSurfaceVariant,
                                      ).copyWith(fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: HomeBaseTypography.labelMd(
              color: colors.onSurfaceVariant,
            ).copyWith(letterSpacing: 0.8),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) const SizedBox(width: 8),
        ?trailing,
      ],
    );
  }
}

class _SpotlightRow extends StatelessWidget {
  const _SpotlightRow({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.title,
    required this.subtitle,
    required this.timeText,
    required this.timeColor,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String title;
  final String subtitle;
  final String timeText;
  final Color timeColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          ),
          child: Icon(icon, size: 20, color: iconFg),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: HomeBaseTypography.titleMd(color: colors.onSurface),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: HomeBaseTypography.bodyMd(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          timeText,
          style: HomeBaseTypography.monoSm(color: timeColor),
        ),
      ],
    );
  }
}
