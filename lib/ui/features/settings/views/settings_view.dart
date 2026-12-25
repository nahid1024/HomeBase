import 'package:material_ui/material_ui.dart';

import '../../../core/motion/app_motion.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/homebase_app_bar.dart';
import '../../../core/widgets/homebase_card.dart';
import '../../../core/widgets/homebase_switch.dart';
import '../../myday/view_models/myday_view_model.dart';
import '../../pomodoro/view_models/pomodoro_view_model.dart';
import '../view_models/settings_view_model.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({
    super.key,
    required this.viewModel,
    required this.myDayViewModel,
    required this.pomodoroViewModel,
    required this.onExportBackup,
    required this.onResetAll,
    this.entranceEpoch = 0,
  });

  final SettingsViewModel viewModel;
  final MyDayViewModel myDayViewModel;
  final PomodoroViewModel pomodoroViewModel;
  final String Function() onExportBackup;
  final VoidCallback onResetAll;
  final int entranceEpoch;

  Future<void> _pickDefaultProfile(BuildContext context) async {
    final selected = await showHomeBaseBottomSheet<String>(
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
                'Default Routine Profile',
                style: HomeBaseTypography.titleLg(color: colors.onSurface),
              ),
              const SizedBox(height: 8),
              for (final p in myDayViewModel.profiles)
                ListTile(
                  title: Text(p.name),
                  trailing:
                      viewModel.settings.defaultRoutineProfile == p.name
                      ? Icon(Icons.check, color: colors.primary)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(p.name),
                ),
            ],
          ),
        );
      },
    );
    if (selected != null) {
      viewModel.setDefaultProfile(selected);
      myDayViewModel.selectProfile(selected);
    }
  }

  Future<void> _pickCurrency(BuildContext context) async {
    const options = [
      ('BDT', '৳'),
      ('USD', r'$'),
      ('EUR', '€'),
      ('GBP', '£'),
      ('JPY', '¥'),
    ];
    final chosen = await showHomeBaseBottomSheet<(String, String)>(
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
                'Primary Currency',
                style: HomeBaseTypography.titleLg(color: colors.onSurface),
              ),
              const SizedBox(height: 8),
              for (final opt in options)
                ListTile(
                  title: Text('${opt.$1} (${opt.$2})'),
                  trailing: viewModel.settings.currencyCode == opt.$1
                      ? Icon(Icons.check, color: colors.primary)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(opt),
                ),
            ],
          ),
        );
      },
    );
    if (chosen != null) {
      viewModel.setCurrency(chosen.$1, chosen.$2);
    }
  }

  Future<void> _showExportDialog(BuildContext context) async {
    final jsonText = onExportBackup();
    await showHomeBaseDialog<void>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return AlertDialog(
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            side: BorderSide(color: colors.outlineVariant),
          ),
          title: Text(
            'Backup Snapshot',
            style: HomeBaseTypography.titleLg(color: colors.onSurface),
          ),
          content: SingleChildScrollView(
            child: Text(
              jsonText,
              style: HomeBaseTypography.monoSm(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showHomeBaseDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return AlertDialog(
          backgroundColor: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            side: BorderSide(color: colors.outlineVariant),
          ),
          title: Text(
            'Reset HomeBase Data?',
            style: HomeBaseTypography.titleLg(color: colors.onSurface),
          ),
          content: Text(
            'This restores all routines, tasks, timers, expenses, workouts, and theme settings to their defaults.',
            style: HomeBaseTypography.bodyMd(color: colors.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Reset Data'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      onResetAll();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('HomeBase data reset to defaults')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const HomeBaseAppBar(title: 'Settings'),
        Expanded(
          child: ListenableBuilder(
            listenable: viewModel,
            builder: (context, _) {
              final colors = context.colors;
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final settings = viewModel.settings;
              final modeLabel = switch (settings.themeMode) {
                ThemeMode.system => isDark ? 'System · Dark' : 'System · Light',
                ThemeMode.light => 'Light Mode',
                ThemeMode.dark => 'Dark Mode',
              };
              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.pageMargin,
                  vertical: 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Appearance (System / Light / Dark)
                    Text(
                      'APPEARANCE',
                      style: HomeBaseTypography.labelMd(
                        color: colors.onSurfaceVariant,
                      ).copyWith(letterSpacing: 0.8),
                    ),
                    const SizedBox(height: 10),
                    _AppearanceModeSwitcher(
                      selectedMode: settings.themeMode,
                      onSelect: viewModel.setThemeMode,
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Theme Options Header + Grid
                    HomeBaseStaggeredEntrance(
                      index: 0,
                      epoch: entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'THEME OPTIONS',
                                style: HomeBaseTypography.labelMd(
                                  color: colors.onSurfaceVariant,
                                ).copyWith(letterSpacing: 0.8),
                              ),
                              Text(
                                modeLabel,
                                style: HomeBaseTypography.labelSm(
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: HomeBaseThemes.presets.length,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  mainAxisExtent: 104,
                                ),
                            itemBuilder: (context, index) {
                              final preset = HomeBaseThemes.presets[index];
                              final selected = preset.id == settings.themeId;
                              final checkDuration = AppMotion.resolveDuration(
                                context,
                                AppMotion.micro,
                              );
                              return HomeBaseCard(
                                onTap: () => viewModel.selectTheme(preset.id),
                                padding: const EdgeInsets.all(14),
                                borderColor: selected
                                    ? colors.primary
                                    : colors.outlineVariant,
                                borderWidth: selected ? 2 : 1,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            _SwatchCircle(
                                              color: isDark
                                                  ? preset.darkColorScheme.primary
                                                  : preset.swatchPrimary,
                                            ),
                                            const SizedBox(width: 6),
                                            _SwatchCircle(
                                              color: isDark
                                                  ? preset.darkColorScheme.secondary
                                                  : preset.swatchAccent,
                                            ),
                                          ],
                                        ),
                                        AnimatedScale(
                                          scale: selected ? 1.0 : 0.6,
                                          duration: checkDuration,
                                          curve: AppMotion.emphasizedDecelerate,
                                          child: AnimatedOpacity(
                                            opacity: selected ? 1.0 : 0.0,
                                            duration: checkDuration,
                                            child: Icon(
                                              Icons.check_circle,
                                              size: 18,
                                              color: colors.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          preset.name,
                                          style: HomeBaseTypography.titleMd(
                                            color: colors.onSurface,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          preset.subtitle,
                                          style: HomeBaseTypography.labelSm(
                                            color: colors.onSurfaceVariant,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // MyDay & Clock
                    HomeBaseStaggeredEntrance(
                      index: 1,
                      epoch: entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'MYDAY & CLOCK',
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
                                  onTap: () => _pickDefaultProfile(context),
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
                                                'Default Routine Profile',
                                                style:
                                                    HomeBaseTypography.titleMd(
                                                      color: colors.onSurface,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              HomeBaseAnimatedText(
                                                settings.defaultRoutineProfile,
                                                style:
                                                    HomeBaseTypography.bodyMd(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          size: 20,
                                          color: colors.onSurfaceVariant,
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
                                              '24-Hour Clock',
                                              style: HomeBaseTypography.titleMd(
                                                color: colors.onSurface,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Show 17:45 instead of 5:45 PM',
                                              style: HomeBaseTypography.bodyMd(
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      HomeBaseSwitch(
                                        value: settings.use24HourClock,
                                        onChanged: viewModel.toggle24HourClock,
                                        semanticsLabel: 'Toggle 24-hour clock',
                                      ),
                                    ],
                                  ),
                                ),
                                Divider(
                                  color: colors.outlineVariant,
                                  height: 1,
                                ),
                                InkWell(
                                  onTap: () => viewModel.toggleCalendarSync(
                                    !settings.calendarSyncConnected,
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
                                                'Calendar Sync',
                                                style:
                                                    HomeBaseTypography.titleMd(
                                                      color: colors.onSurface,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              HomeBaseAnimatedText(
                                                settings.calendarSyncConnected
                                                    ? 'Connected · Google Calendar'
                                                    : 'Disconnected · Tap to connect',
                                                style:
                                                    HomeBaseTypography.bodyMd(
                                                      color:
                                                          settings
                                                              .calendarSyncConnected
                                                          ? colors.primary
                                                          : colors
                                                                .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          size: 20,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Focus & Finance
                    HomeBaseStaggeredEntrance(
                      index: 2,
                      epoch: entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'FOCUS & FINANCE',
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
                                              'Auto Do Not Disturb',
                                              style: HomeBaseTypography.titleMd(
                                                color: colors.onSurface,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Silence alerts during Pomodoro',
                                              style: HomeBaseTypography.bodyMd(
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      HomeBaseSwitch(
                                        value: settings.autoDnd,
                                        onChanged: (v) {
                                          viewModel.toggleAutoDnd(v);
                                          pomodoroViewModel.setDnd(v);
                                        },
                                        semanticsLabel:
                                            'Toggle auto do not disturb',
                                      ),
                                    ],
                                  ),
                                ),
                                Divider(
                                  color: colors.outlineVariant,
                                  height: 1,
                                ),
                                InkWell(
                                  onTap: () => _pickCurrency(context),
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
                                                'Primary Currency',
                                                style:
                                                    HomeBaseTypography.titleMd(
                                                      color: colors.onSurface,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              HomeBaseAnimatedText(
                                                '${settings.currencyCode} (${settings.currencySymbol}) · Multi-account enabled',
                                                style:
                                                    HomeBaseTypography.bodyMd(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          size: 20,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    // Backup & Reset Row
                    HomeBaseStaggeredEntrance(
                      index: 3,
                      epoch: entranceEpoch,
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _showExportDialog(context),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: colors.surfaceContainerLowest,
                                side: BorderSide(color: colors.outlineVariant),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                'Export Backup',
                                style: HomeBaseTypography.labelLg(
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: () => _confirmReset(context),
                              style: FilledButton.styleFrom(
                                backgroundColor: colors.errorContainer,
                                foregroundColor: colors.onErrorContainer,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                'Reset Data',
                                style: HomeBaseTypography.labelLg(
                                  color: colors.onErrorContainer,
                                ),
                              ),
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

class _AppearanceModeSwitcher extends StatelessWidget {
  const _AppearanceModeSwitcher({
    required this.selectedMode,
    required this.onSelect,
  });

  final ThemeMode selectedMode;
  final ValueChanged<ThemeMode> onSelect;

  static const List<(ThemeMode, String, IconData)> _options = [
    (ThemeMode.system, 'System', Icons.brightness_auto_outlined),
    (ThemeMode.light, 'Light', Icons.light_mode_outlined),
    (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selectedIndex = _options.indexWhere((o) => o.$1 == selectedMode);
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
          final segmentWidth = constraints.maxWidth / _options.length;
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
                  for (final opt in _options)
                    Expanded(
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusFull,
                          ),
                          onTap: () => onSelect(opt.$1),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 9,
                              horizontal: 6,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  opt.$3,
                                  size: 16,
                                  color: opt.$1 == selectedMode
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    opt.$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: HomeBaseTypography.labelMd(
                                      color: opt.$1 == selectedMode
                                          ? colors.onSurface
                                          : colors.onSurfaceVariant,
                                    ),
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
            ],
          );
        },
      ),
    );
  }
}

class _SwatchCircle extends StatelessWidget {
  const _SwatchCircle({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: colors.outlineVariant, width: 1),
      ),
    );
  }
}
