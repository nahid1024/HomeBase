import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/google_drive_auth_service.dart';
import '../../../../data/services/platform_services.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../core/motion/app_motion.dart';
import '../../../core/platform/backup_file_channel.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/homebase_app_bar.dart';
import '../../../core/widgets/homebase_card.dart';
import '../../../core/widgets/homebase_switch.dart';
import '../../myday/view_models/myday_view_model.dart';
import '../../pomodoro/view_models/pomodoro_view_model.dart';
import '../../sync/google_drive_sync_controller.dart';
import '../view_models/settings_view_model.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({
    super.key,
    required this.viewModel,
    required this.myDayViewModel,
    required this.pomodoroViewModel,
    this.syncController,
    this.notificationService,
    this.dndService,
    this.calendarService,
    this.chimeService,
    required this.onExportBackup,
    required this.onImportBackup,
    required this.onResetAll,
    this.entranceEpoch = 0,
    this.showDesktopSettingsOverride,
  });

  final SettingsViewModel viewModel;
  final MyDayViewModel myDayViewModel;
  final PomodoroViewModel pomodoroViewModel;
  final GoogleDriveSyncController? syncController;
  final NotificationService? notificationService;
  final DndService? dndService;
  final CalendarService? calendarService;
  final ChimeService? chimeService;
  final Future<String> Function() onExportBackup;
  final Future<void> Function(String json) onImportBackup;
  final Future<void> Function() onResetAll;
  final int entranceEpoch;
  final bool? showDesktopSettingsOverride;

  Future<void> _pickChimeSound(BuildContext context) async {
    final service = chimeService;
    if (service == null || !service.supportsPicker) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Device sound picker is unavailable on this platform'),
          ),
        );
      return;
    }
    final picked = await service.pickChimeSound(
      currentUri: viewModel.settings.chimeSoundUri,
    );
    if (picked == null || !context.mounted) return;
    viewModel.setChimeSound(uri: picked.uri, title: picked.title);
    unawaited(service.playChime(soundUri: picked.uri));
  }

  Future<void> _syncMyDayCalendar() async {
    final s = viewModel.settings;
    await myDayViewModel.syncCalendarEvents(
      connected: s.calendarSyncConnected,
      selectedCalendarIds: s.selectedCalendarIds,
      use24HourClock: s.use24HourClock,
    );
  }

  Future<void> _handleCalendarSyncTap(BuildContext context) async {
    final service = calendarService;
    if (service == null) {
      viewModel.toggleCalendarSync(!viewModel.settings.calendarSyncConnected);
      return;
    }

    if (!viewModel.settings.calendarSyncConnected) {
      final granted = await service.requestPermission();
      if (!context.mounted) return;
      if (!granted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                'Calendar permission is needed to show today\'s events',
              ),
            ),
          );
        return;
      }
      viewModel.toggleCalendarSync(true);
      await _syncMyDayCalendar();
      if (!context.mounted) return;
    }

    await _openCalendarPickerSheet(context, service);
  }

  Future<void> _openCalendarPickerSheet(
    BuildContext context,
    CalendarService service,
  ) async {
    final calendars = await service.listCalendars();
    if (!context.mounted) return;

    await showHomeBaseBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final selectedIds = viewModel.settings.selectedCalendarIds;
            final allSelected = selectedIds == null;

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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Calendars in MyDay',
                          style: HomeBaseTypography.titleLg(
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      if (calendars.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            viewModel.setSelectedCalendarIds(null);
                            setSheetState(() {});
                            unawaited(_syncMyDayCalendar());
                          },
                          child: const Text('All'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (calendars.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No synced calendars found on this device.',
                        style: HomeBaseTypography.bodyMd(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: calendars.length,
                        itemBuilder: (context, index) {
                          final cal = calendars[index];
                          final isChecked =
                              allSelected || selectedIds.contains(cal.id);
                          return CheckboxListTile(
                            value: isChecked,
                            contentPadding: EdgeInsets.zero,
                            secondary: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: Color(cal.colorValue),
                                shape: BoxShape.circle,
                              ),
                            ),
                            title: Text(
                              cal.name,
                              style: HomeBaseTypography.titleMd(
                                color: colors.onSurface,
                              ),
                            ),
                            subtitle: cal.accountName.isNotEmpty
                                ? Text(
                                    cal.accountName,
                                    style: HomeBaseTypography.labelSm(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  )
                                : null,
                            onChanged: (checked) {
                              final allIds = [
                                for (final c in calendars) c.id,
                              ];
                              final nextSet = <String>{
                                ...(selectedIds ?? allIds),
                              };
                              if (checked == true) {
                                nextSet.add(cal.id);
                              } else {
                                nextSet.remove(cal.id);
                              }
                              if (nextSet.length == allIds.length) {
                                viewModel.setSelectedCalendarIds(null);
                              } else {
                                viewModel.setSelectedCalendarIds(
                                  nextSet.toList(),
                                );
                              }
                              setSheetState(() {});
                              unawaited(_syncMyDayCalendar());
                            },
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            viewModel.toggleCalendarSync(false);
                            unawaited(_syncMyDayCalendar());
                            Navigator.of(sheetContext).pop();
                          },
                          style: OutlinedButton.styleFrom(
                            shape: const StadiumBorder(),
                          ),
                          child: const Text('Disconnect'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          style: FilledButton.styleFrom(
                            shape: const StadiumBorder(),
                          ),
                          child: const Text('Done'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openBackgroundRemindersSheet(BuildContext context) async {
    final service = notificationService;
    if (service == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Reminder settings are unavailable on this platform'),
          ),
        );
      return;
    }

    Future<({bool notif, bool exact, bool battery})> loadStatus() async {
      final results = await Future.wait([
        service.hasPermission(),
        service.canScheduleExactAlarms(),
        service.isIgnoringBatteryOptimizations(),
      ]);
      return (notif: results[0], exact: results[1], battery: results[2]);
    }

    var status = await loadStatus();
    if (!context.mounted) return;

    await showHomeBaseBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final colors = context.colors;
            final hb = context.hbColors;

            Future<void> refresh() async {
              final next = await loadStatus();
              if (context.mounted) {
                setSheetState(() => status = next);
              }
            }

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
                    'Background Reminders',
                    style: HomeBaseTypography.titleLg(color: colors.onSurface),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Keep these enabled so reminders fire on time even when HomeBase is closed.',
                    style: HomeBaseTypography.bodyMd(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _ReminderStatusRow(
                    title: 'Notifications',
                    subtitle: 'Show reminder alerts on your device',
                    allowed: status.notif,
                    successColor: hb.success,
                    onAllow: () async {
                      await service.requestPermission();
                      await refresh();
                    },
                  ),
                  Divider(color: colors.outlineVariant, height: 20),
                  _ReminderStatusRow(
                    title: 'Exact Alarms',
                    subtitle: 'Fire reminders at the exact scheduled minute',
                    allowed: status.exact,
                    successColor: hb.success,
                    onAllow: () async {
                      await service.openExactAlarmSettings();
                      await refresh();
                    },
                  ),
                  Divider(color: colors.outlineVariant, height: 20),
                  _ReminderStatusRow(
                    title: 'Unrestricted Battery',
                    subtitle: 'Prevents background freeze when app is swiped away',
                    allowed: status.battery,
                    successColor: hb.success,
                    onAllow: () async {
                      await service.requestIgnoreBatteryOptimizations();
                      await refresh();
                    },
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: refresh,
                          style: OutlinedButton.styleFrom(
                            shape: const StadiumBorder(),
                          ),
                          child: const Text('Refresh Status'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          style: FilledButton.styleFrom(
                            shape: const StadiumBorder(),
                          ),
                          child: const Text('Done'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _maybePromptDndAccess(BuildContext context) async {
    final service = dndService;
    if (service == null || !service.isSupported) return;
    final hasAccess = await service.hasPolicyAccess();
    if (hasAccess || !context.mounted) return;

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
                : 'To silence notifications automatically during Pomodoro focus sessions and restore them afterward, grant Do Not Disturb access to HomeBase.',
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

  Future<void> _pickSyncInterval(BuildContext context) async {
    final chosen = await showHomeBaseBottomSheet<int>(
      context: context,
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        final current = viewModel.settings.syncIntervalMinutes;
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
                'Auto-Sync Interval',
                style: HomeBaseTypography.titleLg(color: colors.onSurface),
              ),
              const SizedBox(height: 4),
              Text(
                'Choose how often this device checks Google Drive in the background',
                style: HomeBaseTypography.bodyMd(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              for (final minutes in AppSettings.syncIntervalOptions)
                ListTile(
                  key: Key('sync-interval-option-$minutes'),
                  title: Text(AppSettings.formatSyncInterval(minutes)),
                  subtitle: Text(
                    minutes == 0
                        ? 'Only sync when editing, pulling to refresh, or tapping Sync Now'
                        : 'Also auto-syncs shortly after edits',
                  ),
                  trailing: current == minutes
                      ? Icon(Icons.check, color: colors.primary)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(minutes),
                ),
            ],
          ),
        );
      },
    );
    if (chosen != null) {
      viewModel.setSyncIntervalMinutes(chosen);
      syncController?.setPeriodicInterval(
        AppSettings(syncIntervalMinutes: chosen).syncIntervalDuration,
      );
    }
  }

  Future<void> _exportBackupToFile(BuildContext context) async {
    final String jsonText;
    try {
      jsonText = await onExportBackup();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Failed to create backup'),
            ),
          );
      }
      return;
    }

    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final fileName = 'homebase-backup-$timestamp.json';
    final bool? saved;
    try {
      saved = await BackupFileChannel.saveBackupFile(
        fileName: fileName,
        content: jsonText,
      );
    } on PlatformException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(e.message ?? 'Failed to save backup file'),
            ),
          );
      }
      return;
    }
    if (!context.mounted) return;
    if (saved == true) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Backup file saved'),
          ),
        );
    } else if (saved == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('File saving is unavailable on this device'),
          ),
        );
    }
  }

  Future<void> _importBackupFromFile(BuildContext context) async {
    final ({bool supported, String? content}) picked;
    try {
      picked = await BackupFileChannel.pickBackupFile();
    } on PlatformException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(e.message ?? 'Failed to read backup file'),
            ),
          );
      }
      return;
    }
    if (!context.mounted) return;
    if (!picked.supported) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('File picker is unavailable on this device'),
          ),
        );
      return;
    }
    final content = picked.content;
    if (content == null) return;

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
            'Restore Backup?',
            style: HomeBaseTypography.titleLg(color: colors.onSurface),
          ),
          content: Text(
            'Restore data from the selected backup file? This replaces all current data.',
            style: HomeBaseTypography.bodyMd(color: colors.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Restore'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await onImportBackup(content);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Backup restored successfully'),
            ),
          );
      }
    } catch (e) {
      if (context.mounted) {
        final message = e is FormatException
            ? e.message
            : 'Failed to restore backup.';
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(message),
            ),
          );
      }
    }
  }

  Future<void> _handleConnectDrive(BuildContext context) async {
    final controller = syncController;
    if (controller == null) return;
    try {
      await controller.connect();
    } on GoogleDriveConfigException catch (e) {
      if (!context.mounted) return;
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
              'Google Drive Setup Needed',
              style: HomeBaseTypography.titleLg(color: colors.onSurface),
            ),
            content: Text(
              '${e.message}\n\nFollow the instructions in docs/GOOGLE_DRIVE_SYNC_SETUP.md to configure your OAuth Client IDs.',
              style: HomeBaseTypography.bodyMd(color: colors.onSurfaceVariant),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Could not connect to Google Drive: $e'),
          ),
        );
    }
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
            'This wipes all routines, tasks, timers, expenses, workouts, and settings back to a clean blank slate.',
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
      await onResetAll();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('HomeBase wiped to a clean blank state'),
          ),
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
                                  mouseCursor: WidgetStateMouseCursor.clickable,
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
                                        onChanged: (v) {
                                          viewModel.toggle24HourClock(v);
                                          if (settings.calendarSyncConnected) {
                                            unawaited(_syncMyDayCalendar());
                                          }
                                        },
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
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  onTap: () => _handleCalendarSyncTap(context),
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
                                                !settings.calendarSyncConnected
                                                    ? 'Disconnected · Tap to connect'
                                                    : (settings.selectedCalendarIds ==
                                                              null
                                                          ? 'Connected · All calendars'
                                                          : 'Connected · ${settings.selectedCalendarIds!.length} selected'),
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
                                Divider(
                                  color: colors.outlineVariant,
                                  height: 1,
                                ),
                                InkWell(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  key: const Key('background-reminders-row'),
                                  onTap: () =>
                                      _openBackgroundRemindersSheet(context),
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
                                                'Background Reminders',
                                                style:
                                                    HomeBaseTypography.titleMd(
                                                      color: colors.onSurface,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Permissions & battery optimization',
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
                                InkWell(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  onTap:
                                      settings.autoDnd &&
                                          (dndService?.isSupported ?? false)
                                      ? () => unawaited(
                                          _maybePromptDndAccess(context),
                                        )
                                      : null,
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
                                                'Auto Do Not Disturb',
                                                style:
                                                    HomeBaseTypography.titleMd(
                                                      color: colors.onSurface,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Silence alerts during Pomodoro',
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
                                        HomeBaseSwitch(
                                          value: settings.autoDnd,
                                          onChanged: (v) {
                                            viewModel.toggleAutoDnd(v);
                                            pomodoroViewModel.setDnd(v);
                                            if (v) {
                                              unawaited(
                                                _maybePromptDndAccess(context),
                                              );
                                            }
                                          },
                                          semanticsLabel:
                                              'Toggle auto do not disturb',
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Divider(
                                  color: colors.outlineVariant,
                                  height: 1,
                                ),
                                InkWell(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  key: const Key('timer-chime-sound-row'),
                                  onTap: () => _pickChimeSound(context),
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
                                                'Timer Chime Sound',
                                                style:
                                                    HomeBaseTypography.titleMd(
                                                      color: colors.onSurface,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              HomeBaseAnimatedText(
                                                settings.chimeSoundTitle,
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
                                InkWell(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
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

                    // Cloud Sync (Google Drive)
                    HomeBaseStaggeredEntrance(
                      index: 3,
                      epoch: entranceEpoch,
                      child: _CloudSyncCard(
                        syncController: syncController,
                        syncIntervalMinutes: settings.syncIntervalMinutes,
                        onConnect: () => _handleConnectDrive(context),
                        onPickSyncInterval: () => _pickSyncInterval(context),
                      ),
                    ),
                    const SizedBox(height: AppTokens.sectionGap),

                    if (showDesktopSettingsOverride ??
                        (!kIsWeb &&
                            defaultTargetPlatform == TargetPlatform.macOS)) ...[
                      HomeBaseStaggeredEntrance(
                        index: 4,
                        epoch: entranceEpoch,
                        child: _DesktopMenuBarCard(
                          settings: settings,
                          onToggleMenuBar: viewModel.setMenuBarIconEnabled,
                          onSelectLaunchBehavior: viewModel.setLaunchBehavior,
                        ),
                      ),
                      const SizedBox(height: AppTokens.sectionGap),
                    ],

                    // Backup & Reset Row
                    HomeBaseStaggeredEntrance(
                      index: 5,
                      epoch: entranceEpoch,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () =>
                                      _exportBackupToFile(context),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor:
                                        colors.surfaceContainerLowest,
                                    side: BorderSide(
                                      color: colors.outlineVariant,
                                    ),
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
                                child: OutlinedButton(
                                  onPressed: () =>
                                      _importBackupFromFile(context),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor:
                                        colors.surfaceContainerLowest,
                                    side: BorderSide(
                                      color: colors.outlineVariant,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(
                                    'Import Backup',
                                    style: HomeBaseTypography.labelLg(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          FilledButton(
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
                          mouseCursor: WidgetStateMouseCursor.clickable,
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

class _ReminderStatusRow extends StatelessWidget {
  const _ReminderStatusRow({
    required this.title,
    required this.subtitle,
    required this.allowed,
    required this.successColor,
    required this.onAllow,
  });

  final String title;
  final String subtitle;
  final bool allowed;
  final Color successColor;
  final Future<void> Function() onAllow;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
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
        const SizedBox(width: 12),
        if (allowed)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle, size: 18, color: successColor),
              const SizedBox(width: 4),
              Text(
                'Allowed',
                style: HomeBaseTypography.labelMd(color: successColor),
              ),
            ],
          )
        else
          OutlinedButton(
            onPressed: onAllow,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: const StadiumBorder(),
            ),
            child: const Text('Allow'),
          ),
      ],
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

class _CloudSyncCard extends StatelessWidget {
  const _CloudSyncCard({
    required this.syncController,
    required this.syncIntervalMinutes,
    required this.onConnect,
    required this.onPickSyncInterval,
  });

  final GoogleDriveSyncController? syncController;
  final int syncIntervalMinutes;
  final VoidCallback onConnect;
  final VoidCallback onPickSyncInterval;

  String _formatSyncStatus(DateTime? lastSyncedAt) {
    if (lastSyncedAt == null) return 'Connected · Ready to sync';
    final diff = DateTime.now().toUtc().difference(lastSyncedAt.toUtc());
    if (diff.inMinutes < 1) return 'Synced just now';
    if (diff.inHours < 1) return 'Synced ${diff.inMinutes}m ago';
    if (diff.inDays < 1) return 'Synced ${diff.inHours}h ago';
    return 'Synced ${diff.inDays}d ago';
  }

  String _helperText(int minutes) => switch (minutes) {
    <= 0 => 'Auto-syncs on edits or pull to refresh (periodic off).',
    1 => 'Auto-syncs on edits, every 1 min, or pull to refresh.',
    60 => 'Auto-syncs on edits, every 1 hour, or pull to refresh.',
    _ => 'Auto-syncs on edits, every $minutes min, or pull to refresh.',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final controller = syncController;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'CLOUD SYNC',
          style: HomeBaseTypography.labelMd(
            color: colors.onSurfaceVariant,
          ).copyWith(letterSpacing: 0.8),
        ),
        const SizedBox(height: 10),
        ListenableBuilder(
          listenable: controller ?? Listenable.merge(const []),
          builder: (context, _) {
            final isConnected = controller?.isConnected ?? false;
            final isSyncing = controller?.isSyncing ?? false;
            final isError = controller?.state == GoogleDriveSyncState.error;
            final email = controller?.account?.email;

            final String subtitle;
            final Color subtitleColor;
            if (controller == null) {
              subtitle = 'Google Drive sync is unavailable';
              subtitleColor = colors.onSurfaceVariant;
            } else if (!isConnected) {
              subtitle =
                  'Not connected · Sync routines, tasks, timers, expenses & workouts';
              subtitleColor = colors.onSurfaceVariant;
            } else if (isSyncing) {
              subtitle = 'Syncing ${email ?? 'Google Drive'}…';
              subtitleColor = colors.primary;
            } else if (isError) {
              subtitle = controller.lastError ?? 'Sync failed';
              subtitleColor = colors.error;
            } else {
              final status = _formatSyncStatus(controller.lastSyncedAt);
              subtitle = email != null ? '$email · $status' : status;
              subtitleColor = colors.primary;
            }

            return HomeBaseCard(
              key: const Key('google-drive-sync-row'),
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: isConnected
                                    ? hb.surfaceVariantTint
                                    : colors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusMd,
                                ),
                                border: Border.all(
                                  color: colors.outlineVariant,
                                ),
                              ),
                              child: isSyncing
                                  ? Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: colors.primary,
                                      ),
                                    )
                                  : Icon(
                                      isError
                                          ? Icons.cloud_off_outlined
                                          : (isConnected
                                                ? Icons.cloud_done_outlined
                                                : Icons.add_to_drive_outlined),
                                      size: 20,
                                      color: isError
                                          ? colors.error
                                          : (isConnected
                                                ? colors.primary
                                                : colors.onSurfaceVariant),
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Sync with Google Drive',
                                    style: HomeBaseTypography.titleMd(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitle,
                                    style: HomeBaseTypography.bodyMd(
                                      color: subtitleColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _helperText(syncIntervalMinutes),
                          style: HomeBaseTypography.labelSm(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (!isConnected)
                          FilledButton.tonalIcon(
                            key: const Key('google-drive-connect-button'),
                            onPressed: controller == null ? null : onConnect,
                            icon: const Icon(Icons.login, size: 18),
                            label: const Text('Connect Google Drive'),
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                            ),
                          )
                        else
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: const Key(
                                    'google-drive-sync-now-button',
                                  ),
                                  onPressed: isSyncing
                                      ? null
                                      : () => unawaited(
                                          controller!.syncNow(
                                            userInitiated: true,
                                          ),
                                        ),
                                  icon: const Icon(Icons.sync, size: 18),
                                  label: Text(
                                    isSyncing ? 'Syncing…' : 'Sync Now',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    shape: const StadiumBorder(),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 11,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              TextButton(
                                key: const Key(
                                  'google-drive-disconnect-button',
                                ),
                                onPressed: isSyncing
                                    ? null
                                    : () => unawaited(controller!.disconnect()),
                                child: const Text('Disconnect'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Divider(color: colors.outlineVariant, height: 1),
                  InkWell(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    key: const Key('sync-interval-row'),
                    onTap: onPickSyncInterval,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Auto-Sync Interval',
                                  style: HomeBaseTypography.titleMd(
                                    color: colors.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                HomeBaseAnimatedText(
                                  AppSettings.formatSyncInterval(
                                    syncIntervalMinutes,
                                  ),
                                  style: HomeBaseTypography.bodyMd(
                                    color: colors.onSurfaceVariant,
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
            );
          },
        ),
      ],
    );
  }
}

class _DesktopMenuBarCard extends StatelessWidget {
  const _DesktopMenuBarCard({
    required this.settings,
    required this.onToggleMenuBar,
    required this.onSelectLaunchBehavior,
  });

  final AppSettings settings;
  final ValueChanged<bool> onToggleMenuBar;
  final ValueChanged<MacOsLaunchBehavior> onSelectLaunchBehavior;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final menuBarOn = settings.menuBarIconEnabled;
    final effectiveLaunch = settings.effectiveLaunchBehavior;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'DESKTOP & MENU BAR',
          style: HomeBaseTypography.labelMd(
            color: colors.onSurfaceVariant,
          ).copyWith(letterSpacing: 0.8),
        ),
        const SizedBox(height: 10),
        HomeBaseCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                key: const Key('macos-menubar-toggle'),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Menu Bar Icon',
                            style: HomeBaseTypography.titleMd(
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Show HomeBase compact view & live timer in menu bar',
                            style: HomeBaseTypography.bodyMd(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    HomeBaseSwitch(
                      value: menuBarOn,
                      onChanged: onToggleMenuBar,
                      semanticsLabel: 'Toggle menu bar icon',
                    ),
                  ],
                ),
              ),
              Divider(color: colors.outlineVariant, height: 1),
              Padding(
                key: const Key('macos-launch-behavior-section'),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Launch Behavior',
                      style: HomeBaseTypography.titleMd(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Choose how HomeBase opens when launched',
                      style: HomeBaseTypography.bodyMd(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _LaunchOptionTile(
                      key: const Key('launch-behavior-full-app'),
                      icon: Icons.desktop_mac_outlined,
                      title: 'Open Full App',
                      subtitle: 'Open the main desktop window on launch',
                      selected:
                          effectiveLaunch == MacOsLaunchBehavior.fullApp,
                      enabled: true,
                      onTap: () => onSelectLaunchBehavior(
                        MacOsLaunchBehavior.fullApp,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _LaunchOptionTile(
                      key: const Key('launch-behavior-menu-bar'),
                      icon: Icons.vertical_align_top_outlined,
                      title: 'Launch in Menu Bar',
                      subtitle: 'Start quietly in the macOS menu bar',
                      selected:
                          effectiveLaunch == MacOsLaunchBehavior.menuBarOnly,
                      enabled: menuBarOn,
                      onTap: menuBarOn
                          ? () => onSelectLaunchBehavior(
                              MacOsLaunchBehavior.menuBarOnly,
                            )
                          : null,
                    ),
                    if (!menuBarOn) ...[
                      const SizedBox(height: 8),
                      Row(
                        key: const Key('launch-behavior-menubar-disabled-hint'),
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 14,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Turn on Menu Bar Icon to use this option',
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
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LaunchOptionTile extends StatelessWidget {
  const _LaunchOptionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;

    final tile = DecoratedBox(
      decoration: BoxDecoration(
        color: selected && enabled
            ? hb.surfaceVariantTint
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(
          color: selected && enabled ? colors.primary : colors.outlineVariant,
          width: selected && enabled ? 1.5 : 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected && enabled
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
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
                      Text(
                        subtitle,
                        style: HomeBaseTypography.labelSm(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected && enabled
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 18,
                  color: selected && enabled
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (enabled) return tile;
    return Opacity(opacity: 0.48, child: tile);
  }
}
