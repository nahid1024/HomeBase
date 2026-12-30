import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../data/services/platform_services.dart';
import '../../../../domain/models/routine_models.dart';
import '../../../core/motion/app_motion.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/homebase_app_bar.dart';
import '../../../core/widgets/homebase_card.dart';
import '../../../core/widgets/homebase_refreshable.dart';
import '../../../core/widgets/status_badge.dart';
import '../../settings/view_models/settings_view_model.dart';
import '../../sync/google_drive_sync_controller.dart';
import '../view_models/myday_view_model.dart';

class MyDayView extends StatefulWidget {
  const MyDayView({
    super.key,
    required this.viewModel,
    this.settingsViewModel,
    this.syncController,
    this.notificationService,
    this.entranceEpoch = 0,
  });

  final MyDayViewModel viewModel;
  final SettingsViewModel? settingsViewModel;
  final GoogleDriveSyncController? syncController;
  final NotificationService? notificationService;
  final int entranceEpoch;

  @override
  State<MyDayView> createState() => _MyDayViewState();
}

class _MyDayViewState extends State<MyDayView> {
  bool _showAddBlockForm = false;
  bool _eventsExpanded = false;
  String? _selectedRoutineId;
  String? _selectedTodoId;
  String? _todoError;
  String? _blockError;
  TimeOfDay _newBlockTime = const TimeOfDay(hour: 19, minute: 0);
  DateTime? _draftTodoReminder;
  final TextEditingController _blockTitleController = TextEditingController();
  final TextEditingController _todoController = TextEditingController();

  @override
  void dispose() {
    _blockTitleController.dispose();
    _todoController.dispose();
    super.dispose();
  }

  void _clearSelection() {
    if (_selectedRoutineId == null && _selectedTodoId == null) return;
    setState(() {
      _selectedRoutineId = null;
      _selectedTodoId = null;
    });
  }

  void _toggleRoutineSelection(String id) {
    setState(() {
      _selectedTodoId = null;
      _selectedRoutineId = _selectedRoutineId == id ? null : id;
    });
  }

  void _toggleTodoSelection(String id) {
    setState(() {
      _selectedRoutineId = null;
      _selectedTodoId = _selectedTodoId == id ? null : id;
    });
  }

  Future<TimeOfDay?> _pickRoutineTime(TimeOfDay initialTime) {
    final use24Hour =
        widget.settingsViewModel?.settings.use24HourClock ?? false;
    return showTimePicker(
      context: context,
      initialTime: initialTime,
      initialEntryMode: TimePickerEntryMode.dial,
      builder: (pickerContext, child) {
        return MediaQuery(
          data: MediaQuery.of(pickerContext).copyWith(
            alwaysUse24HourFormat: use24Hour,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }

  DateTime _defaultReminderDateTime(DateTime now) {
    final todaySevenPm = DateTime(now.year, now.month, now.day, 19, 0);
    if (todaySevenPm.isAfter(now)) return todaySevenPm;
    return DateTime(now.year, now.month, now.day, now.hour, now.minute)
        .add(const Duration(hours: 1));
  }

  void _submitBlock() {
    final title = _blockTitleController.text.trim();
    if (title.isEmpty) {
      setState(() => _blockError = 'Enter a block title');
      return;
    }
    widget.viewModel.addRoutineBlock(
      time: _newBlockTime,
      title: title,
    );
    _blockTitleController.clear();
    setState(() {
      _blockError = null;
      _newBlockTime = const TimeOfDay(hour: 19, minute: 0);
      _showAddBlockForm = false;
    });
  }

  void _submitTodo() {
    final title = _todoController.text.trim();
    if (title.isEmpty) {
      setState(() => _todoError = 'Enter a task name');
      return;
    }
    final hadReminder = _draftTodoReminder != null;
    widget.viewModel.addTodo(title, reminder: _draftTodoReminder);
    _todoController.clear();
    setState(() {
      _todoError = null;
      _draftTodoReminder = null;
    });
    if (hadReminder) {
      unawaited(_ensureReminderDeliveryReady());
    }
  }

  Future<void> _ensureReminderDeliveryReady() async {
    final service = widget.notificationService;
    if (service == null) return;
    var hasNotif = await service.hasPermission();
    if (!hasNotif) {
      hasNotif = await service.requestPermission();
    }
    if (!mounted) return;
    if (!hasNotif) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Enable notifications in Settings to receive reminders',
            ),
          ),
        );
      return;
    }
    final exactOk = await service.canScheduleExactAlarms();
    if (!mounted || exactOk) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: const Text(
            'Allow exact alarms so reminders fire when app is closed',
          ),
          action: SnackBarAction(
            label: 'Allow',
            onPressed: () => unawaited(service.openExactAlarmSettings()),
          ),
        ),
      );
  }

  Future<void> _showDraftTodoReminderDialog() async {
    _clearSelection();
    final taskPreview = _todoController.text.trim();
    if (taskPreview.isEmpty) {
      setState(() => _todoError = 'Enter a task name first');
      return;
    }
    final use24Hour =
        widget.settingsViewModel?.settings.use24HourClock ?? false;
    final now = DateTime.now();
    final initial = _draftTodoReminder ?? _defaultReminderDateTime(now);

    final result = await showHomeBaseDialog<({bool clear, DateTime? reminder})>(
      context: context,
      builder: (_) => _TodoReminderDialog(
        taskTitle: taskPreview,
        initialDateTime: initial,
        hasExistingReminder: _draftTodoReminder != null,
        use24Hour: use24Hour,
        onPickDate: _pickReminderDate,
        onPickTime: _pickRoutineTime,
      ),
    );

    if (result == null || !mounted) return;
    if (result.clear) {
      setState(() => _draftTodoReminder = null);
    } else if (result.reminder != null) {
      setState(() => _draftTodoReminder = result.reminder);
    }
  }

  Future<void> _showNewProfileDialog() async {
    _clearSelection();
    final created = await showHomeBaseDialog<String>(
      context: context,
      builder: (_) => _PromptTextDialog(
        title: 'New Routine Profile',
        hintText: 'e.g., Deep Sprint Week',
        confirmLabel: 'Create',
        validator: (value) {
          final exists = widget.viewModel.profiles.any(
            (p) => p.name.toLowerCase() == value.toLowerCase(),
          );
          return exists ? 'A profile with that name already exists' : null;
        },
      ),
    );
    if (created != null && created.trim().isNotEmpty) {
      widget.viewModel.addProfile(created);
    }
  }

  Future<void> _showProfileActionsSheet(RoutineProfile profile) async {
    _clearSelection();
    final action = await showHomeBaseBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                profile.name,
                style: HomeBaseTypography.titleLg(color: colors.onSurface),
              ),
              const SizedBox(height: 2),
              Text(
                '${profile.blocks.length} routine blocks',
                style: HomeBaseTypography.labelSm(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Divider(color: colors.outlineVariant, height: 1),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.edit_outlined, color: colors.onSurface),
                title: Text(
                  'Edit Profile Name',
                  style: HomeBaseTypography.titleMd(color: colors.onSurface),
                ),
                onTap: () => Navigator.of(sheetContext).pop('edit'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.delete_outline, color: colors.error),
                title: Text(
                  'Delete Profile',
                  style: HomeBaseTypography.titleMd(color: colors.error),
                ),
                onTap: () => Navigator.of(sheetContext).pop('delete'),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted) return;
    if (action == 'edit') {
      await _showRenameProfileDialog(profile);
    } else if (action == 'delete') {
      await _confirmDeleteProfile(profile);
    }
  }

  Future<void> _showRenameProfileDialog(RoutineProfile profile) async {
    _clearSelection();
    final updatedName = await showHomeBaseDialog<String>(
      context: context,
      builder: (_) => _PromptTextDialog(
        title: 'Rename Routine Profile',
        initialValue: profile.name,
        labelText: 'Profile Name',
        confirmLabel: 'Save',
        validator: (value) {
          final duplicate = widget.viewModel.profiles.any(
            (p) => p.id != profile.id && p.name.toLowerCase() == value.toLowerCase(),
          );
          return duplicate ? 'A profile with that name already exists' : null;
        },
      ),
    );

    if (!mounted || updatedName == null) return;
    final trimmed = updatedName.trim();
    if (trimmed.isEmpty || trimmed == profile.name) return;

    final renamed = widget.viewModel.renameProfile(
      id: profile.id,
      name: trimmed,
    );
    if (renamed) {
      final settingsVm = widget.settingsViewModel;
      if (settingsVm != null &&
          settingsVm.settings.defaultRoutineProfile == profile.name) {
        settingsVm.setDefaultProfile(trimmed);
      }
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('A profile with that name already exists'),
          ),
        );
    }
  }

  Future<void> _confirmDeleteProfile(RoutineProfile profile) async {
    _clearSelection();
    final vm = widget.viewModel;
    if (vm.profiles.length <= 1) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Keep at least one routine profile'),
          ),
        );
      return;
    }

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
            'Delete "${profile.name}"?',
            style: HomeBaseTypography.titleLg(color: colors.onSurface),
          ),
          content: Text(
            'This removes the profile and its ${profile.blocks.length} routine blocks.',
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
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      final deleted = vm.deleteProfile(profile.id);
      if (deleted) {
        final settingsVm = widget.settingsViewModel;
        if (settingsVm != null &&
            settingsVm.settings.defaultRoutineProfile == profile.name) {
          settingsVm.setDefaultProfile(vm.activeProfile.name);
        }
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Deleted "${profile.name}"'),
            ),
          );
      }
    }
  }

  Future<void> _showEditBlockDialog(RoutineBlock block) async {
    _clearSelection();
    final use24Hour =
        widget.settingsViewModel?.settings.use24HourClock ?? false;
    final result = await showHomeBaseDialog<({TimeOfDay time, String title})>(
      context: context,
      builder: (_) => _EditRoutineBlockDialog(
        initialTime: block.time,
        initialTitle: block.title,
        use24Hour: use24Hour,
        onPickTime: _pickRoutineTime,
      ),
    );

    if (result != null) {
      widget.viewModel.updateRoutineBlock(
        id: block.id,
        time: result.time,
        title: result.title,
      );
    }
  }

  Future<void> _showEditTodoDialog(TodoItem todo) async {
    _clearSelection();
    final updatedTitle = await showHomeBaseDialog<String>(
      context: context,
      builder: (_) => _PromptTextDialog(
        title: 'Edit Task',
        initialValue: todo.title,
        labelText: 'Task Title',
        confirmLabel: 'Save',
      ),
    );

    if (updatedTitle != null) {
      widget.viewModel.updateTodo(id: todo.id, title: updatedTitle);
    }
  }

  Future<DateTime?> _pickReminderDate(DateTime initialDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final safeInitial = DateTime(
      initialDate.year,
      initialDate.month,
      initialDate.day,
    );
    final firstDate = safeInitial.isBefore(today) ? safeInitial : today;
    return showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: firstDate,
      lastDate: DateTime(today.year + 2, 12, 31),
    );
  }

  Future<void> _showTodoReminderDialog(TodoItem todo) async {
    _clearSelection();
    final use24Hour =
        widget.settingsViewModel?.settings.use24HourClock ?? false;
    final now = DateTime.now();
    final initial = todo.reminder ?? _defaultReminderDateTime(now);

    final result = await showHomeBaseDialog<({bool clear, DateTime? reminder})>(
      context: context,
      builder: (_) => _TodoReminderDialog(
        taskTitle: todo.title,
        initialDateTime: initial,
        hasExistingReminder: todo.reminder != null,
        use24Hour: use24Hour,
        onPickDate: _pickReminderDate,
        onPickTime: _pickRoutineTime,
      ),
    );

    if (result == null) return;
    if (result.clear) {
      widget.viewModel.setTodoReminder(todo.id, null);
    } else if (result.reminder != null) {
      widget.viewModel.setTodoReminder(todo.id, result.reminder);
      unawaited(_ensureReminderDeliveryReady());
    }
  }

  void _deleteRoutineBlockWithUndo(int index, RoutineBlock block) {
    _clearSelection();
    widget.viewModel.deleteRoutineBlock(block.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Removed "${block.title}"'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                widget.viewModel.insertRoutineBlockAt(index, block),
          ),
        ),
      );
  }

  void _deleteTodoWithUndo(int index, TodoItem todo) {
    _clearSelection();
    widget.viewModel.deleteTodo(todo.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Removed "${todo.title}"'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => widget.viewModel.insertTodoAt(index, todo),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final mergedListenable = Listenable.merge([
      widget.viewModel,
      if (widget.settingsViewModel != null) widget.settingsViewModel!,
    ]);

    return Column(
      children: [
        const HomeBaseAppBar(title: 'MyDay'),
        Expanded(
          child: ListenableBuilder(
            listenable: mergedListenable,
            builder: (context, _) {
              final vm = widget.viewModel;
              final use24Hour =
                  widget.settingsViewModel?.settings.use24HourClock ?? false;
              return GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _clearSelection,
                child: HomeBaseRefreshable(
                  syncController: widget.syncController,
                  onRefreshExtras: () {
                    final s = widget.settingsViewModel?.settings;
                    if (s == null) return Future<void>.value();
                    return vm.syncCalendarEvents(
                      connected: s.calendarSyncConnected,
                      selectedCalendarIds: s.selectedCalendarIds,
                      use24HourClock: s.use24HourClock,
                    );
                  },
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.pageMargin,
                      vertical: 20,
                    ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Active Routine Profile Card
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
                                          'ACTIVE ROUTINE PROFILE',
                                          style: HomeBaseTypography.labelSm(
                                            color: colors.onSurfaceVariant,
                                          ).copyWith(letterSpacing: 0.7),
                                        ),
                                        const SizedBox(height: 2),
                                        HomeBaseAnimatedText(
                                          vm.activeProfile.name,
                                          style: HomeBaseTypography.headlineMd(
                                            color: colors.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  StatusBadge(
                                    label: vm.isPaused ? 'Paused' : 'Running',
                                    leadingDotColor: vm.isPaused
                                        ? colors.secondary
                                        : colors.primary,
                                    backgroundColor: vm.isPaused
                                        ? colors.surfaceContainer
                                        : hb.surfaceVariantTint,
                                    foregroundColor: vm.isPaused
                                        ? colors.secondary
                                        : colors.primary,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final profile in vm.profiles)
                                    _ProfileChip(
                                      label: profile.name,
                                      selected:
                                          profile.id == vm.activeProfile.id,
                                      onTap: () {
                                        _clearSelection();
                                        vm.selectProfile(profile.name);
                                      },
                                      onLongPress: () =>
                                          _showProfileActionsSheet(profile),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Divider(color: colors.outlineVariant, height: 1),
                              const SizedBox(height: 10),
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  Material(
                                    color: colors.surfaceContainerLow,
                                    shape: StadiumBorder(
                                      side: BorderSide(
                                        color: colors.outlineVariant,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      mouseCursor:
                                          WidgetStateMouseCursor.clickable,
                                      onTap: () {
                                        _clearSelection();
                                        vm.togglePause();
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 7,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              vm.isPaused
                                                  ? Icons.play_arrow
                                                  : Icons.pause,
                                              size: 16,
                                              color: colors.onSurface,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              vm.isPaused
                                                  ? 'Resume Routine'
                                                  : 'Pause Routine',
                                              style: HomeBaseTypography.labelMd(
                                                color: colors.onSurface,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: _showNewProfileDialog,
                                    icon: Icon(
                                      Icons.add,
                                      size: 16,
                                      color: colors.primary,
                                    ),
                                    label: Text(
                                      'New Profile',
                                      style: HomeBaseTypography.labelMd(
                                        color: colors.primary,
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

                      // Daily Routine Header + Add Block
                      HomeBaseStaggeredEntrance(
                        index: 1,
                        epoch: widget.entranceEpoch,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'DAILY ROUTINE',
                                        style: HomeBaseTypography.labelMd(
                                          color: colors.onSurfaceVariant,
                                        ).copyWith(letterSpacing: 0.8),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Swipe to toggle · Hold to edit',
                                        style: HomeBaseTypography.labelSm(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                InkWell(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  onTap: () {
                                    _clearSelection();
                                    setState(
                                      () => _showAddBlockForm =
                                          !_showAddBlockForm,
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.radiusFull,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.add,
                                          size: 16,
                                          color: colors.primary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Add Block',
                                          style: HomeBaseTypography.labelMd(
                                            color: colors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            HomeBaseExpandable(
                              expanded: _showAddBlockForm,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: HomeBaseCard(
                                  borderColor: colors.primary,
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          _TimePickerButton(
                                            key: const Key(
                                              'add-block-time-picker',
                                            ),
                                            time: _newBlockTime,
                                            use24Hour: use24Hour,
                                            onTap: () async {
                                              final picked =
                                                  await _pickRoutineTime(
                                                    _newBlockTime,
                                                  );
                                              if (picked != null && mounted) {
                                                setState(
                                                  () => _newBlockTime = picked,
                                                );
                                              }
                                            },
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: _EditorialInput(
                                              controller: _blockTitleController,
                                              hintText: 'Evening reading',
                                              errorText: _blockError,
                                              onChanged: (_) {
                                                if (_blockError != null) {
                                                  setState(
                                                    () => _blockError = null,
                                                  );
                                                }
                                              },
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          TextButton(
                                            onPressed: () => setState(() {
                                              _blockError = null;
                                              _showAddBlockForm = false;
                                            }),
                                            child: const Text('Cancel'),
                                          ),
                                          const SizedBox(width: 8),
                                          FilledButton(
                                            onPressed: _submitBlock,
                                            style: FilledButton.styleFrom(
                                              shape: const StadiumBorder(),
                                            ),
                                            child: const Text('Save Block'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // Routine Timeline Card
                            HomeBaseCard(
                              padding: EdgeInsets.zero,
                              child: vm.activeProfile.blocks.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Text(
                                        'No routine blocks in this profile.',
                                        style: HomeBaseTypography.bodyMd(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        for (
                                          int i = 0;
                                          i < vm.activeProfile.blocks.length;
                                          i++
                                        ) ...[
                                          if (i > 0)
                                            Divider(
                                              color: colors.outlineVariant,
                                              height: 1,
                                            ),
                                          _RoutineBlockRow(
                                            block: vm.activeProfile.blocks[i],
                                            use24Hour: use24Hour,
                                            showActions:
                                                _selectedRoutineId ==
                                                vm.activeProfile.blocks[i].id,
                                            onLongPress: () =>
                                                _toggleRoutineSelection(
                                                  vm.activeProfile.blocks[i].id,
                                                ),
                                            onDismissSelection: _clearSelection,
                                            onDragStart: _clearSelection,
                                            onSetCompleted: (completed) =>
                                                vm.setRoutineBlockCompleted(
                                                  vm.activeProfile.blocks[i].id,
                                                  completed,
                                                ),
                                            onEdit: () => _showEditBlockDialog(
                                              vm.activeProfile.blocks[i],
                                            ),
                                            onDelete: () =>
                                                _deleteRoutineBlockWithUndo(
                                                  i,
                                                  vm.activeProfile.blocks[i],
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppTokens.sectionGap),

                      // Upcoming Events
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
                                    'UPCOMING EVENTS',
                                    style: HomeBaseTypography.labelMd(
                                      color: colors.onSurfaceVariant,
                                    ).copyWith(letterSpacing: 0.8),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  vm.events.isEmpty
                                      ? 'Device Calendar'
                                      : '${vm.events.length} today',
                                  style: HomeBaseTypography.labelSm(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            HomeBaseCard(
                              padding: EdgeInsets.zero,
                              child: vm.events.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Text(
                                        (widget
                                                    .settingsViewModel
                                                    ?.settings
                                                    .calendarSyncConnected ??
                                                false)
                                            ? 'No upcoming events today.'
                                            : 'No upcoming events · Connect Calendar Sync in Settings.',
                                        style: HomeBaseTypography.bodyMd(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        for (
                                          int i = 0;
                                          i <
                                              (_eventsExpanded ||
                                                      vm.events.length <= 1
                                                  ? vm.events.length
                                                  : 1);
                                          i++
                                        ) ...[
                                          if (i > 0)
                                            Divider(
                                              color: colors.outlineVariant,
                                              height: 1,
                                            ),
                                          Padding(
                                            padding: const EdgeInsets.all(14),
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 36,
                                                  height: 36,
                                                  decoration: BoxDecoration(
                                                    color: colors
                                                        .surfaceContainerLow,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          AppTokens.radiusMd,
                                                        ),
                                                  ),
                                                  child: Icon(
                                                    vm.events[i].isVideoCall
                                                        ? Icons
                                                              .videocam_outlined
                                                        : Icons.event_outlined,
                                                    size: 20,
                                                    color:
                                                        vm.events[i].isVideoCall
                                                        ? colors.secondary
                                                        : colors.primary,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        vm.events[i].title,
                                                        style:
                                                            HomeBaseTypography.titleMd(
                                                              color: colors
                                                                  .onSurface,
                                                            ),
                                                      ),
                                                      Text(
                                                        vm.events[i].subtitle,
                                                        style:
                                                            HomeBaseTypography.bodyMd(
                                                              color: colors
                                                                  .onSurfaceVariant,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  vm.events[i].time,
                                                  style:
                                                      HomeBaseTypography.monoSm(
                                                        color:
                                                            vm
                                                                .events[i]
                                                                .isVideoCall
                                                            ? colors.secondary
                                                            : colors
                                                                  .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                        if (vm.events.length > 1) ...[
                                          Divider(
                                            color: colors.outlineVariant,
                                            height: 1,
                                          ),
                                          InkWell(
                                            mouseCursor:
                                                WidgetStateMouseCursor.clickable,
                                            key: const Key(
                                              'toggle-more-events-button',
                                            ),
                                            onTap: () => setState(
                                              () => _eventsExpanded =
                                                  !_eventsExpanded,
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 11,
                                                  ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    _eventsExpanded
                                                        ? 'Show less'
                                                        : 'Show ${vm.events.length - 1} more',
                                                    style:
                                                        HomeBaseTypography.labelMd(
                                                          color: colors.primary,
                                                        ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Icon(
                                                    _eventsExpanded
                                                        ? Icons.expand_less
                                                        : Icons.expand_more,
                                                    size: 18,
                                                    color: colors.primary,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppTokens.sectionGap),

                      // Todo List
                      HomeBaseStaggeredEntrance(
                        index: 3,
                        epoch: widget.entranceEpoch,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'TODO LIST',
                                    style: HomeBaseTypography.labelMd(
                                      color: colors.onSurfaceVariant,
                                    ).copyWith(letterSpacing: 0.8),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusBadge(
                                  label: '${vm.remainingTodosCount} left',
                                  tabular: true,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _todoController,
                                    onChanged: (_) {
                                      if (_todoError != null) {
                                        setState(() => _todoError = null);
                                      }
                                    },
                                    onSubmitted: (_) => _submitTodo(),
                                    style: HomeBaseTypography.bodyMd(
                                      color: colors.onSurface,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Add a task for today...',
                                      errorText: _todoError,
                                      hintStyle: HomeBaseTypography.bodyMd(
                                        color: colors.onSurfaceVariant,
                                      ),
                                      filled: true,
                                      fillColor: colors.surfaceContainerLowest,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          AppTokens.radiusLg,
                                        ),
                                        borderSide: BorderSide(
                                          color: colors.outlineVariant,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          AppTokens.radiusLg,
                                        ),
                                        borderSide: BorderSide(
                                          color: colors.primary,
                                          width: 2,
                                        ),
                                      ),
                                      errorBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          AppTokens.radiusLg,
                                        ),
                                        borderSide: BorderSide(
                                          color: colors.error,
                                        ),
                                      ),
                                      focusedErrorBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          AppTokens.radiusLg,
                                        ),
                                        borderSide: BorderSide(
                                          color: colors.error,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Tooltip(
                                  message: _draftTodoReminder == null
                                      ? 'Set reminder'
                                      : 'Edit reminder',
                                  child: Material(
                                    color: _draftTodoReminder == null
                                        ? colors.surfaceContainerLowest
                                        : hb.surfaceVariantTint,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppTokens.radiusLg,
                                      ),
                                      side: BorderSide(
                                        color: _draftTodoReminder == null
                                            ? colors.outlineVariant
                                            : colors.primary,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      mouseCursor:
                                          WidgetStateMouseCursor.clickable,
                                      key: const Key(
                                        'draft-todo-reminder-button',
                                      ),
                                      onTap: _showDraftTodoReminderDialog,
                                      child: SizedBox(
                                        width: 48,
                                        height: 48,
                                        child: Center(
                                          child: Icon(
                                            _draftTodoReminder == null
                                                ? Icons
                                                      .notifications_none_outlined
                                                : Icons
                                                      .notifications_active_outlined,
                                            size: 20,
                                            color: _draftTodoReminder == null
                                                ? colors.onSurfaceVariant
                                                : colors.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: _submitTodo,
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppTokens.radiusLg,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    'Add',
                                    style: HomeBaseTypography.labelLg(
                                      color: colors.onPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            HomeBaseExpandable(
                              expanded: _draftTodoReminder != null,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Material(
                                    color: hb.surfaceVariantTint,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppTokens.radiusFull,
                                      ),
                                      side: BorderSide(
                                        color: colors.outlineVariant,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      mouseCursor:
                                          WidgetStateMouseCursor.clickable,
                                      onTap: _showDraftTodoReminderDialog,
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          10,
                                          5,
                                          6,
                                          5,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons
                                                  .notifications_active_outlined,
                                              size: 14,
                                              color: colors.primary,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              _draftTodoReminder != null
                                                  ? HomeBaseFormatters
                                                        .formatReminder(
                                                          _draftTodoReminder!,
                                                          use24Hour: use24Hour,
                                                        )
                                                  : '',
                                              style: HomeBaseTypography.labelSm(
                                                color: colors.primary,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            InkWell(
                                              mouseCursor:
                                                  WidgetStateMouseCursor
                                                      .clickable,
                                              key: const Key(
                                                'clear-draft-reminder-button',
                                              ),
                                              onTap: () => setState(
                                                () => _draftTodoReminder = null,
                                              ),
                                              customBorder:
                                                  const CircleBorder(),
                                              child: Tooltip(
                                                message: 'Clear reminder',
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.all(2),
                                                  child: Icon(
                                                    Icons.close,
                                                    size: 14,
                                                    color: colors.primary,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            HomeBaseCard(
                              padding: EdgeInsets.zero,
                              child: vm.todos.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Text(
                                        'No tasks left for today.',
                                        style: HomeBaseTypography.bodyMd(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        for (
                                          int i = 0;
                                          i < vm.todos.length;
                                          i++
                                        ) ...[
                                          if (i > 0)
                                            Divider(
                                              color: colors.outlineVariant,
                                              height: 1,
                                            ),
                                          _TodoRow(
                                            todo: vm.todos[i],
                                            use24Hour: use24Hour,
                                            showActions:
                                                _selectedTodoId ==
                                                vm.todos[i].id,
                                            onLongPress: () =>
                                                _toggleTodoSelection(
                                                  vm.todos[i].id,
                                                ),
                                            onDismissSelection: _clearSelection,
                                            onDragStart: _clearSelection,
                                            onToggleCheckbox: () {
                                              _clearSelection();
                                              vm.toggleTodo(vm.todos[i].id);
                                            },
                                            onSetCompleted: (completed) =>
                                                vm.setTodoCompleted(
                                                  vm.todos[i].id,
                                                  completed,
                                                ),
                                            onSetReminder: () =>
                                                _showTodoReminderDialog(
                                                  vm.todos[i],
                                                ),
                                            onEdit: () => _showEditTodoDialog(
                                              vm.todos[i],
                                            ),
                                            onDelete: () => _deleteTodoWithUndo(
                                              i,
                                              vm.todos[i],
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
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ProfileChip extends StatelessWidget {
  const _ProfileChip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duration = AppMotion.resolveDuration(context, AppMotion.micro);
    return AnimatedContainer(
      duration: duration,
      curve: AppMotion.emphasizedDecelerate,
      decoration: BoxDecoration(
        color: selected ? colors.primary : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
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
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              label,
              style: HomeBaseTypography.labelMd(
                color: selected ? colors.onPrimary : colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SwipeableTaskRow extends StatefulWidget {
  const _SwipeableTaskRow({
    required this.itemKey,
    required this.isCompleted,
    required this.onSetCompleted,
    required this.child,
    this.onDragStart,
  });

  final Key itemKey;
  final bool isCompleted;
  final ValueChanged<bool> onSetCompleted;
  final Widget child;
  final VoidCallback? onDragStart;

  @override
  State<_SwipeableTaskRow> createState() => _SwipeableTaskRowState();
}

class _SwipeableTaskRowState extends State<_SwipeableTaskRow>
    with SingleTickerProviderStateMixin {
  static const double _triggerThreshold = 64.0;
  static const double _maxDragOffset = 64.0;
  static const double _holdOffset = 58.0;
  static const double _expandEnd = 0.13;
  static const double _holdEnd = 0.71;

  late final AnimationController _settleController;
  double _rawDx = 0.0;
  double _visualOffset = 0.0;
  double _settleStartOffset = 0.0;
  double _targetHoldOffset = 0.0;
  bool? _latchedForCompleted;
  bool _latchedArmed = false;

  @override
  void initState() {
    super.initState();
    _settleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 860),
    )
      ..addListener(_onSettleTick)
      ..addStatusListener(_onSettleStatus);
  }

  double _dampedDragOffset(double validDx) {
    if (validDx == 0) return 0.0;
    final absVal = validDx.abs();
    return validDx.sign * _maxDragOffset * (1.0 - math.exp(-absVal / 70.0));
  }

  void _onSettleTick() {
    final v = _settleController.value;
    if (_latchedArmed) {
      if (v <= _expandEnd) {
        final t = (v / _expandEnd).clamp(0.0, 1.0);
        final eased = AppMotion.emphasizedDecelerate.transform(t);
        setState(() {
          _visualOffset =
              _settleStartOffset +
              (_targetHoldOffset - _settleStartOffset) * eased;
        });
      } else if (v <= _holdEnd) {
        setState(() {
          _visualOffset = _targetHoldOffset;
        });
      } else {
        final t = ((v - _holdEnd) / (1.0 - _holdEnd)).clamp(0.0, 1.0);
        final eased = AppMotion.emphasizedDecelerate.transform(t);
        setState(() {
          _visualOffset = _targetHoldOffset * (1.0 - eased);
        });
      }
    } else {
      final eased = AppMotion.emphasizedDecelerate.transform(v);
      setState(() {
        _visualOffset = _settleStartOffset * (1.0 - eased);
      });
    }
  }

  void _onSettleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      final shouldFire = _latchedArmed && _latchedForCompleted != null;
      final targetState = _latchedForCompleted != null
          ? !_latchedForCompleted!
          : null;
      setState(() {
        _rawDx = 0.0;
        _visualOffset = 0.0;
        _latchedArmed = false;
        _latchedForCompleted = null;
      });
      if (shouldFire && targetState != null) {
        widget.onSetCompleted(targetState);
      }
    }
  }

  @override
  void dispose() {
    _settleController.removeListener(_onSettleTick);
    _settleController.removeStatusListener(_onSettleStatus);
    _settleController.dispose();
    super.dispose();
  }

  bool get _effectiveCompleted => _latchedForCompleted ?? widget.isCompleted;

  double get _validDx =>
      _effectiveCompleted ? math.min(0.0, _rawDx) : math.max(0.0, _rawDx);

  double get _progress => (_validDx.abs() / _triggerThreshold).clamp(0.0, 1.0);

  void _handleDragStart(DragStartDetails details) {
    if (_settleController.isAnimating) {
      _settleController.stop();
    }
    setState(() {
      _latchedForCompleted = widget.isCompleted;
      _latchedArmed = false;
      _visualOffset = _dampedDragOffset(_validDx);
    });
    widget.onDragStart?.call();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final completed = _effectiveCompleted;
    setState(() {
      _rawDx += details.delta.dx;
      if (completed) {
        _rawDx = _rawDx.clamp(-180.0, 0.0);
      } else {
        _rawDx = _rawDx.clamp(0.0, 180.0);
      }
      _visualOffset = _dampedDragOffset(_validDx);
    });
  }

  void _finishDrag(double velocityX) {
    final completed = _effectiveCompleted;
    final validAbs = _validDx.abs();
    final flicked =
        validAbs >= 24.0 &&
        ((!completed && velocityX > 450) || (completed && velocityX < -450));
    final armed = validAbs >= _triggerThreshold || flicked;

    if (MediaQuery.disableAnimationsOf(context)) {
      final targetState = armed ? !completed : null;
      setState(() {
        _rawDx = 0.0;
        _visualOffset = 0.0;
        _latchedArmed = false;
        _latchedForCompleted = null;
      });
      if (targetState != null) {
        widget.onSetCompleted(targetState);
      }
      return;
    }

    _latchedArmed = armed;
    _settleStartOffset = _visualOffset;
    _targetHoldOffset = completed ? -_holdOffset : _holdOffset;
    _settleController.duration = Duration(milliseconds: armed ? 860 : 240);
    _settleController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final completed = _effectiveCompleted;
    final offsetX = _visualOffset;
    final progress = _progress;
    final armed = _latchedArmed || progress >= 1.0;

    final pillColor = completed ? colors.secondary : hb.success;
    final onPillColor = completed ? colors.onSecondary : hb.onSuccess;
    final pillScale = armed ? 1.08 : (0.45 + 0.55 * progress);
    final pillOpacity = (armed || _visualOffset.abs() > 4) ? 1.0 : 0.0;

    final pillWidget = AnimatedOpacity(
      opacity: pillOpacity,
      duration: AppMotion.resolveDuration(
        context,
        const Duration(milliseconds: 120),
      ),
      child: AnimatedScale(
        scale: pillScale,
        duration: AppMotion.resolveDuration(
          context,
          const Duration(milliseconds: 140),
        ),
        curve: AppMotion.emphasizedDecelerate,
        child: AnimatedContainer(
          duration: AppMotion.resolveDuration(
            context,
            const Duration(milliseconds: 140),
          ),
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: armed ? pillColor : Colors.transparent,
            border: Border.all(color: pillColor, width: 1.5),
          ),
          child: Icon(
            completed ? Icons.undo : Icons.check,
            size: 16,
            color: armed ? onPillColor : pillColor,
          ),
        ),
      ),
    );

    return GestureDetector(
      key: widget.itemKey,
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _handleDragStart,
      onHorizontalDragUpdate: _handleDragUpdate,
      onHorizontalDragEnd: (details) =>
          _finishDrag(details.velocity.pixelsPerSecond.dx),
      onHorizontalDragCancel: () => _finishDrag(0),
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(
                color: colors.surfaceContainerLow,
                child: Align(
                  alignment: completed
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: SizedBox(
                    width: 58,
                    child: Center(child: pillWidget),
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: Offset(offsetX, 0),
              child: ColoredBox(
                color: colors.surfaceContainerLowest,
                child: widget.child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RowActionButtons extends StatelessWidget {
  const _RowActionButtons({
    required this.showActions,
    required this.editTooltip,
    required this.deleteTooltip,
    required this.onEdit,
    required this.onDelete,
    this.fallbackTrailing,
  });

  final bool showActions;
  final String editTooltip;
  final String deleteTooltip;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Widget? fallbackTrailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedSize(
      duration: AppMotion.resolveDuration(context, AppMotion.micro),
      curve: AppMotion.emphasizedDecelerate,
      child: AnimatedSwitcher(
        duration: AppMotion.resolveDuration(context, AppMotion.micro),
        switchInCurve: AppMotion.emphasizedDecelerate,
        switchOutCurve: AppMotion.emphasizedAccelerate,
        child: showActions
            ? Row(
                key: const ValueKey<bool>(true),
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: onEdit,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                    tooltip: editTooltip,
                  ),
                  IconButton(
                    onPressed: onDelete,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: colors.error,
                    ),
                    tooltip: deleteTooltip,
                  ),
                ],
              )
            : (fallbackTrailing ?? const SizedBox.shrink()),
      ),
    );
  }
}

class _RoutineBlockRow extends StatelessWidget {
  const _RoutineBlockRow({
    required this.block,
    required this.use24Hour,
    required this.showActions,
    required this.onLongPress,
    required this.onDismissSelection,
    required this.onDragStart,
    required this.onSetCompleted,
    required this.onEdit,
    required this.onDelete,
  });

  final RoutineBlock block;
  final bool use24Hour;
  final bool showActions;
  final VoidCallback onLongPress;
  final VoidCallback onDismissSelection;
  final VoidCallback onDragStart;
  final ValueChanged<bool> onSetCompleted;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final rowBg = showActions
        ? hb.surfaceVariantTint.withValues(alpha: 0.45)
        : (block.isUpNext && !block.isCompleted
              ? colors.surfaceContainerLow
              : Colors.transparent);

    return _SwipeableTaskRow(
      itemKey: ValueKey<String>('routine-${block.id}'),
      isCompleted: block.isCompleted,
      onSetCompleted: onSetCompleted,
      onDragStart: onDragStart,
      child: MouseRegion(
        cursor: showActions ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: showActions ? onDismissSelection : null,
          onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: AppMotion.resolveDuration(context, AppMotion.micro),
          curve: AppMotion.emphasizedDecelerate,
          color: rowBg,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Text(
                HomeBaseFormatters.formatTimeOfDay(
                  block.time,
                  use24Hour: use24Hour,
                ),
                style: HomeBaseTypography.monoSm(
                  color: block.isUpNext && !block.isCompleted
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: AppMotion.resolveDuration(
                        context,
                        AppMotion.micro,
                      ),
                      curve: AppMotion.emphasizedDecelerate,
                      style:
                          HomeBaseTypography.titleMd(
                            color: block.isCompleted
                                ? colors.onSurfaceVariant
                                : colors.onSurface,
                          ).copyWith(
                            decoration: block.isCompleted
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                      child: Text(block.title),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      block.subtitle,
                      style: HomeBaseTypography.labelSm(
                        color: block.isCompleted
                            ? hb.success
                            : (block.isUpNext
                                  ? colors.primary
                                  : colors.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
              _RowActionButtons(
                showActions: showActions,
                editTooltip: 'Edit ${block.title}',
                deleteTooltip: 'Delete ${block.title}',
                onEdit: onEdit,
                onDelete: onDelete,
                fallbackTrailing: block.isCompleted
                    ? Padding(
                        key: const ValueKey<String>('routine-done-icon'),
                        padding: const EdgeInsets.only(left: 8),
                        child: Icon(
                          Icons.check_circle,
                          size: 20,
                          color: hb.success,
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _TodoRow extends StatelessWidget {
  const _TodoRow({
    required this.todo,
    required this.use24Hour,
    required this.showActions,
    required this.onLongPress,
    required this.onDismissSelection,
    required this.onDragStart,
    required this.onToggleCheckbox,
    required this.onSetCompleted,
    required this.onSetReminder,
    required this.onEdit,
    required this.onDelete,
  });

  final TodoItem todo;
  final bool use24Hour;
  final bool showActions;
  final VoidCallback onLongPress;
  final VoidCallback onDismissSelection;
  final VoidCallback onDragStart;
  final VoidCallback onToggleCheckbox;
  final ValueChanged<bool> onSetCompleted;
  final VoidCallback onSetReminder;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final rowBg = showActions
        ? hb.surfaceVariantTint.withValues(alpha: 0.45)
        : (todo.isCompleted ? colors.surfaceContainerLow : Colors.transparent);
    final reminder = todo.reminder;

    return _SwipeableTaskRow(
      itemKey: ValueKey<String>('todo-${todo.id}'),
      isCompleted: todo.isCompleted,
      onSetCompleted: onSetCompleted,
      onDragStart: onDragStart,
      child: MouseRegion(
        cursor: showActions ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: showActions ? onDismissSelection : null,
          onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: AppMotion.resolveDuration(context, AppMotion.micro),
          curve: AppMotion.emphasizedDecelerate,
          color: rowBg,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Checkbox(
                value: todo.isCompleted,
                onChanged: (_) => onToggleCheckbox(),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedDefaultTextStyle(
                        duration: AppMotion.resolveDuration(
                          context,
                          AppMotion.micro,
                        ),
                        curve: AppMotion.emphasizedDecelerate,
                        style:
                            HomeBaseTypography.bodyLg(
                              color: todo.isCompleted
                                  ? colors.onSurfaceVariant
                                  : colors.onSurface,
                            ).copyWith(
                              decoration: todo.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                        child: Text(todo.title),
                      ),
                      if (reminder != null) ...[
                        const SizedBox(height: 4),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: onSetReminder,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.notifications_active_outlined,
                                  size: 13,
                                  color: todo.isCompleted
                                      ? colors.onSurfaceVariant
                                      : colors.primary,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    HomeBaseFormatters.formatReminder(
                                      reminder,
                                      use24Hour: use24Hour,
                                    ),
                                    style: HomeBaseTypography.labelSm(
                                      color: todo.isCompleted
                                          ? colors.onSurfaceVariant
                                          : colors.primary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              _RowActionButtons(
                showActions: showActions,
                editTooltip: 'Edit task',
                deleteTooltip: 'Delete task',
                onEdit: onEdit,
                onDelete: onDelete,
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _PromptTextDialog extends StatefulWidget {
  const _PromptTextDialog({
    required this.title,
    required this.confirmLabel,
    this.initialValue = '',
    this.labelText,
    this.hintText,
    this.validator,
  });

  final String title;
  final String confirmLabel;
  final String initialValue;
  final String? labelText;
  final String? hintText;
  final String? Function(String trimmed)? validator;

  @override
  State<_PromptTextDialog> createState() => _PromptTextDialogState();
}

class _PromptTextDialogState extends State<_PromptTextDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = 'This field cannot be empty');
      return;
    }
    final customError = widget.validator?.call(trimmed);
    if (customError != null) {
      setState(() => _errorText = customError);
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      insetPadding: AppTokens.dialogInsetPaddingMedium,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: BorderSide(color: colors.outlineVariant),
      ),
      title: Text(
        widget.title,
        style: HomeBaseTypography.titleLg(color: colors.onSurface),
      ),
      content: SizedBox(
        width: AppTokens.dialogMaxWidthMedium,
        child: TextField(
          controller: _controller,
          autofocus: true,
          onChanged: (_) {
            if (_errorText != null) setState(() => _errorText = null);
          },
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            errorText: _errorText,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _EditRoutineBlockDialog extends StatefulWidget {
  const _EditRoutineBlockDialog({
    required this.initialTime,
    required this.initialTitle,
    required this.use24Hour,
    required this.onPickTime,
  });

  final TimeOfDay initialTime;
  final String initialTitle;
  final bool use24Hour;
  final Future<TimeOfDay?> Function(TimeOfDay) onPickTime;

  @override
  State<_EditRoutineBlockDialog> createState() =>
      _EditRoutineBlockDialogState();
}

class _EditRoutineBlockDialogState extends State<_EditRoutineBlockDialog> {
  late TimeOfDay _selectedTime;
  late final TextEditingController _titleController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedTime = widget.initialTime;
    _titleController = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _save() {
    final trimmed = _titleController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = 'Enter a block title');
      return;
    }
    Navigator.of(context).pop((time: _selectedTime, title: trimmed));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      insetPadding: AppTokens.dialogInsetPaddingMedium,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: BorderSide(color: colors.outlineVariant),
      ),
      title: Text(
        'Edit Routine Block',
        style: HomeBaseTypography.titleLg(color: colors.onSurface),
      ),
      content: SizedBox(
        width: AppTokens.dialogMaxWidthMedium,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Time',
              style: HomeBaseTypography.labelSm(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            _TimePickerButton(
              key: const Key('edit-block-time-picker'),
              time: _selectedTime,
              use24Hour: widget.use24Hour,
              onTap: () async {
                final picked = await widget.onPickTime(_selectedTime);
                if (picked != null && mounted) {
                  setState(() => _selectedTime = picked);
                }
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                labelText: 'Block Title',
                errorText: _errorText,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _TodoReminderDialog extends StatefulWidget {
  const _TodoReminderDialog({
    required this.taskTitle,
    required this.initialDateTime,
    required this.hasExistingReminder,
    required this.use24Hour,
    required this.onPickDate,
    required this.onPickTime,
  });

  final String taskTitle;
  final DateTime initialDateTime;
  final bool hasExistingReminder;
  final bool use24Hour;
  final Future<DateTime?> Function(DateTime) onPickDate;
  final Future<TimeOfDay?> Function(TimeOfDay) onPickTime;

  @override
  State<_TodoReminderDialog> createState() => _TodoReminderDialogState();
}

class _TodoReminderDialogState extends State<_TodoReminderDialog> {
  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime(
      widget.initialDateTime.year,
      widget.initialDateTime.month,
      widget.initialDateTime.day,
    );
    _selectedTime = TimeOfDay.fromDateTime(widget.initialDateTime);
  }

  DateTime get _combinedDateTime => DateTime(
    _selectedDate.year,
    _selectedDate.month,
    _selectedDate.day,
    _selectedTime.hour,
    _selectedTime.minute,
  );

  void _save() {
    final target = _combinedDateTime;
    if (!target.isAfter(DateTime.now())) {
      setState(() => _errorText = 'Choose a future date and time');
      return;
    }
    Navigator.of(context).pop((clear: false, reminder: target));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      insetPadding: AppTokens.dialogInsetPaddingMedium,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: BorderSide(color: colors.outlineVariant),
      ),
      title: Text(
        'Set Reminder',
        style: HomeBaseTypography.titleLg(color: colors.onSurface),
      ),
      content: SizedBox(
        width: AppTokens.dialogMaxWidthMedium,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.taskTitle,
              style: HomeBaseTypography.bodyMd(color: colors.onSurfaceVariant),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 14),
            Text(
              'Date',
              style: HomeBaseTypography.labelSm(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            Material(
              color: colors.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                side: BorderSide(color: colors.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                key: const Key('reminder-date-picker-button'),
                onTap: () async {
                  final picked = await widget.onPickDate(_selectedDate);
                  if (picked != null && mounted) {
                    setState(() {
                      _errorText = null;
                      _selectedDate = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                      );
                    });
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 16,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          HomeBaseFormatters.formatDateHeader(_selectedDate),
                          style: HomeBaseTypography.monoSm(
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Time',
              style: HomeBaseTypography.labelSm(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            _TimePickerButton(
              key: const Key('reminder-time-picker-button'),
              time: _selectedTime,
              use24Hour: widget.use24Hour,
              onTap: () async {
                final picked = await widget.onPickTime(_selectedTime);
                if (picked != null && mounted) {
                  setState(() {
                    _errorText = null;
                    _selectedTime = picked;
                  });
                }
              },
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: HomeBaseTypography.labelSm(color: colors.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (widget.hasExistingReminder)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: colors.error),
            onPressed: () => Navigator.of(
              context,
            ).pop((clear: true, reminder: null)),
            child: const Text('Clear'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _TimePickerButton extends StatelessWidget {
  const _TimePickerButton({
    super.key,
    required this.time,
    required this.use24Hour,
    required this.onTap,
  });

  final TimeOfDay time;
  final bool use24Hour;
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.schedule_outlined, size: 16, color: colors.primary),
              const SizedBox(width: 6),
              Text(
                HomeBaseFormatters.formatTimeOfDay(time, use24Hour: use24Hour),
                style: HomeBaseTypography.monoSm(color: colors.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorialInput extends StatelessWidget {
  const _EditorialInput({
    required this.controller,
    required this.hintText,
    this.errorText,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: HomeBaseTypography.bodyMd(color: colors.onSurface),
      decoration: InputDecoration(
        hintText: hintText,
        errorText: errorText,
        filled: true,
        fillColor: colors.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: colors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: colors.error, width: 2),
        ),
      ),
    );
  }
}
