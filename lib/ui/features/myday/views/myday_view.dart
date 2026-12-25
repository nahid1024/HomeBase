import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/routine_models.dart';
import '../../../core/motion/app_motion.dart';
import '../../../core/theme/app_themes.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/homebase_app_bar.dart';
import '../../../core/widgets/homebase_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../view_models/myday_view_model.dart';

class MyDayView extends StatefulWidget {
  const MyDayView({
    super.key,
    required this.viewModel,
    this.entranceEpoch = 0,
  });

  final MyDayViewModel viewModel;
  final int entranceEpoch;

  @override
  State<MyDayView> createState() => _MyDayViewState();
}

class _MyDayViewState extends State<MyDayView> {
  bool _showAddBlockForm = false;
  final TextEditingController _blockTimeController = TextEditingController();
  final TextEditingController _blockTitleController = TextEditingController();
  final TextEditingController _todoController = TextEditingController();

  @override
  void dispose() {
    _blockTimeController.dispose();
    _blockTitleController.dispose();
    _todoController.dispose();
    super.dispose();
  }

  void _submitBlock() {
    final title = _blockTitleController.text.trim();
    if (title.isEmpty) return;
    widget.viewModel.addRoutineBlock(
      time: _blockTimeController.text,
      title: title,
    );
    _blockTimeController.clear();
    _blockTitleController.clear();
    setState(() => _showAddBlockForm = false);
  }

  void _submitTodo() {
    final title = _todoController.text.trim();
    if (title.isEmpty) return;
    widget.viewModel.addTodo(title);
    _todoController.clear();
  }

  Future<void> _showNewProfileDialog() async {
    final controller = TextEditingController();
    final created = await showHomeBaseDialog<String>(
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
            'New Routine Profile',
            style: HomeBaseTypography.titleLg(color: colors.onSurface),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'e.g., Deep Sprint Week',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (v) => Navigator.of(dialogContext).pop(v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (created != null && created.trim().isNotEmpty) {
      widget.viewModel.addProfile(created);
    }
  }

  Future<void> _showEditBlockDialog(RoutineBlock block) async {
    final timeCtrl = TextEditingController(text: block.time);
    final titleCtrl = TextEditingController(text: block.title);
    final result = await showHomeBaseDialog<String>(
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
            'Edit Routine Block',
            style: HomeBaseTypography.titleLg(color: colors.onSurface),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: timeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Time',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Block Title',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('delete'),
              style: TextButton.styleFrom(foregroundColor: colors.error),
              child: const Text('Delete'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop('save'),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (result == 'save') {
      widget.viewModel.updateRoutineBlock(
        id: block.id,
        time: timeCtrl.text,
        title: titleCtrl.text,
      );
    } else if (result == 'delete') {
      widget.viewModel.deleteRoutineBlock(block.id);
    }
    timeCtrl.dispose();
    titleCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;

    return Column(
      children: [
        const HomeBaseAppBar(title: 'MyDay'),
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
                                    onTap: () => vm.selectProfile(profile.name),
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
                                    onTap: vm.togglePause,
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
                            children: [
                              Expanded(
                                child: Text(
                                  'DAILY ROUTINE',
                                  style: HomeBaseTypography.labelMd(
                                    color: colors.onSurfaceVariant,
                                  ).copyWith(letterSpacing: 0.8),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              InkWell(
                                onTap: () => setState(
                                  () => _showAddBlockForm = !_showAddBlockForm,
                                ),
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
                                        Expanded(
                                          flex: 1,
                                          child: _EditorialInput(
                                            controller: _blockTimeController,
                                            hintText: '07:00 PM',
                                            isMono: true,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 2,
                                          child: _EditorialInput(
                                            controller: _blockTitleController,
                                            hintText: 'Evening reading',
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        TextButton(
                                          onPressed: () => setState(
                                            () => _showAddBlockForm = false,
                                          ),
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
                            child: Column(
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
                                    onToggleCompleted: () =>
                                        vm.toggleRoutineBlockCompleted(
                                          vm.activeProfile.blocks[i].id,
                                        ),
                                    onSetCompleted: (completed) =>
                                        vm.setRoutineBlockCompleted(
                                          vm.activeProfile.blocks[i].id,
                                          completed,
                                        ),
                                    onEdit: () => _showEditBlockDialog(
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
                                'Google Calendar',
                                style: HomeBaseTypography.labelSm(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          HomeBaseCard(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: [
                                for (int i = 0; i < vm.events.length; i++) ...[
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
                                            color: colors.surfaceContainerLow,
                                            borderRadius: BorderRadius.circular(
                                              AppTokens.radiusMd,
                                            ),
                                          ),
                                          child: Icon(
                                            vm.events[i].isVideoCall
                                                ? Icons.videocam_outlined
                                                : Icons.event_outlined,
                                            size: 20,
                                            color: vm.events[i].isVideoCall
                                                ? colors.secondary
                                                : colors.primary,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                vm.events[i].title,
                                                style:
                                                    HomeBaseTypography.titleMd(
                                                      color: colors.onSurface,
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
                                          style: HomeBaseTypography.monoSm(
                                            color: vm.events[i].isVideoCall
                                                ? colors.secondary
                                                : colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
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
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _todoController,
                                  onSubmitted: (_) => _submitTodo(),
                                  style: HomeBaseTypography.bodyMd(
                                    color: colors.onSurface,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Add a task for today...',
                                    hintStyle: HomeBaseTypography.bodyMd(
                                      color: colors.onSurfaceVariant,
                                    ),
                                    filled: true,
                                    fillColor: colors.surfaceContainerLowest,
                                    contentPadding: const EdgeInsets.symmetric(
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
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _submitTodo,
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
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
                                          onToggle: () =>
                                              vm.toggleTodo(vm.todos[i].id),
                                          onSetCompleted: (completed) =>
                                              vm.setTodoCompleted(
                                                vm.todos[i].id,
                                                completed,
                                              ),
                                          onDelete: () =>
                                              vm.deleteTodo(vm.todos[i].id),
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
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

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
          onTap: onTap,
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

class _SwipeableTaskRow extends StatelessWidget {
  const _SwipeableTaskRow({
    required this.itemKey,
    required this.isCompleted,
    required this.onSetCompleted,
    required this.child,
  });

  final Key itemKey;
  final bool isCompleted;
  final ValueChanged<bool> onSetCompleted;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final movementDuration = AppMotion.resolveDuration(
      context,
      AppMotion.micro,
    );

    return Dismissible(
      key: itemKey,
      direction: isCompleted
          ? DismissDirection.endToStart
          : DismissDirection.startToEnd,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.25,
        DismissDirection.endToStart: 0.25,
      },
      movementDuration: movementDuration,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          onSetCompleted(true);
        } else if (direction == DismissDirection.endToStart) {
          onSetCompleted(false);
        }
        return false;
      },
      background: Container(
        color: hb.surfaceVariantTint,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline, size: 20, color: hb.success),
            const SizedBox(width: 8),
            Text(
              'Complete',
              style: HomeBaseTypography.labelMd(color: hb.success),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        color: colors.surfaceContainerHigh,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Incomplete',
              style: HomeBaseTypography.labelMd(color: colors.secondary),
            ),
            const SizedBox(width: 8),
            Icon(Icons.undo, size: 20, color: colors.secondary),
          ],
        ),
      ),
      child: child,
    );
  }
}

class _RoutineBlockRow extends StatelessWidget {
  const _RoutineBlockRow({
    required this.block,
    required this.onToggleCompleted,
    required this.onSetCompleted,
    required this.onEdit,
  });

  final RoutineBlock block;
  final VoidCallback onToggleCompleted;
  final ValueChanged<bool> onSetCompleted;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final highlightBg = block.isUpNext && !block.isCompleted
        ? colors.surfaceContainerLow
        : Colors.transparent;

    return _SwipeableTaskRow(
      itemKey: ValueKey<String>('routine-${block.id}'),
      isCompleted: block.isCompleted,
      onSetCompleted: onSetCompleted,
      child: AnimatedContainer(
        duration: AppMotion.resolveDuration(context, AppMotion.micro),
        curve: AppMotion.emphasizedDecelerate,
        color: highlightBg,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Text(
              block.time,
              style: HomeBaseTypography.monoSm(
                color: block.isUpNext && !block.isCompleted
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                onTap: onToggleCompleted,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      block.title,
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
            ),
            if (block.isCompleted)
              IconButton(
                onPressed: onToggleCompleted,
                icon: Icon(Icons.check_circle, size: 20, color: hb.success),
                tooltip: 'Mark incomplete',
              )
            else
              IconButton(
                onPressed: onEdit,
                icon: Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                tooltip: 'Edit ${block.title}',
              ),
          ],
        ),
      ),
    );
  }
}

class _TodoRow extends StatelessWidget {
  const _TodoRow({
    required this.todo,
    required this.onToggle,
    required this.onSetCompleted,
    required this.onDelete,
  });

  final TodoItem todo;
  final VoidCallback onToggle;
  final ValueChanged<bool> onSetCompleted;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return _SwipeableTaskRow(
      itemKey: ValueKey<String>('todo-${todo.id}'),
      isCompleted: todo.isCompleted,
      onSetCompleted: onSetCompleted,
      child: AnimatedContainer(
        duration: AppMotion.resolveDuration(context, AppMotion.micro),
        curve: AppMotion.emphasizedDecelerate,
        color: todo.isCompleted
            ? colors.surfaceContainerLow
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          children: [
            Checkbox(
              value: todo.isCompleted,
              onChanged: (_) => onToggle(),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    todo.title,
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
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: onDelete,
              icon: Icon(Icons.close, size: 18, color: colors.onSurfaceVariant),
              tooltip: 'Delete task',
            ),
          ],
        ),
      ),
    );
  }
}

class _EditorialInput extends StatelessWidget {
  const _EditorialInput({
    required this.controller,
    required this.hintText,
    this.isMono = false,
  });

  final TextEditingController controller;
  final String hintText;
  final bool isMono;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextField(
      controller: controller,
      style: isMono
          ? HomeBaseTypography.monoSm(color: colors.onSurface)
          : HomeBaseTypography.bodyMd(color: colors.onSurface),
      decoration: InputDecoration(
        hintText: hintText,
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
      ),
    );
  }
}
