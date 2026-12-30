import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/app_destination.dart';
import '../../features/sync/google_drive_sync_controller.dart';
import '../motion/app_motion.dart';
import '../theme/app_themes.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'compact_view_scope.dart';
import 'homebase_logo.dart';

/// Left slide-out navigation drawer matching components/drawer.html.
class HomeBaseDrawer extends StatelessWidget {
  const HomeBaseDrawer({
    super.key,
    required this.currentDestination,
    required this.onSelectDestination,
    this.syncController,
  });

  final AppDestination currentDestination;
  final ValueChanged<AppDestination> onSelectDestination;
  final GoogleDriveSyncController? syncController;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final drawerWidth = math.min(288.0, screenWidth * 0.85);

    return Drawer(
      width: drawerWidth,
      elevation: 0,
      backgroundColor: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(color: colors.outlineVariant, width: 1),
      ),
      child: _SidebarContent(
        currentDestination: currentDestination,
        isDocked: false,
        syncController: syncController,
        onCloseOrCollapse: () => Navigator.of(context).pop(),
        onSelectDestination: (dest) {
          Navigator.of(context).pop();
          onSelectDestination(dest);
        },
        onOpenFullAppSelected: (callback) {
          Navigator.of(context).pop();
          callback();
        },
        onQuitAppSelected: (callback) {
          Navigator.of(context).pop();
          callback();
        },
      ),
    );
  }
}

/// Persistent docked left navigation sidebar for desktop layouts.
class HomeBaseSidebar extends StatelessWidget {
  const HomeBaseSidebar({
    super.key,
    required this.currentDestination,
    required this.onSelectDestination,
    this.onCollapse,
    this.syncController,
  });

  static const double width = 260.0;

  final AppDestination currentDestination;
  final ValueChanged<AppDestination> onSelectDestination;
  final VoidCallback? onCollapse;
  final GoogleDriveSyncController? syncController;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      key: const Key('desktop-sidebar'),
      color: colors.surfaceContainerLowest,
      child: Container(
        width: width,
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(color: colors.outlineVariant, width: 1),
          ),
        ),
        child: _SidebarContent(
          currentDestination: currentDestination,
          isDocked: true,
          syncController: syncController,
          onCloseOrCollapse: onCollapse,
          onSelectDestination: onSelectDestination,
          onOpenFullAppSelected: (callback) => callback(),
          onQuitAppSelected: (callback) => callback(),
        ),
      ),
    );
  }
}

class _SidebarContent extends StatelessWidget {
  const _SidebarContent({
    required this.currentDestination,
    required this.isDocked,
    required this.syncController,
    required this.onCloseOrCollapse,
    required this.onSelectDestination,
    required this.onOpenFullAppSelected,
    required this.onQuitAppSelected,
  });

  final AppDestination currentDestination;
  final bool isDocked;
  final GoogleDriveSyncController? syncController;
  final VoidCallback? onCloseOrCollapse;
  final ValueChanged<AppDestination> onSelectDestination;
  final void Function(VoidCallback callback) onOpenFullAppSelected;
  final void Function(VoidCallback callback) onQuitAppSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final compactScope = CompactViewScope.maybeOf(context);
    final onOpenFullApp = compactScope?.onOpenFullApp;
    final onQuitApp = compactScope?.onQuitApp;
    final showOpenFullApp =
        (compactScope?.isCompact ?? false) && onOpenFullApp != null;
    final showQuitApp =
        (compactScope?.isCompact ?? false) && onQuitApp != null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.gutterMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: colors.outlineVariant, width: 1),
                ),
              ),
              child: Row(
                children: [
                  const HomeBaseLogo(size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'HomeBase',
                          style: HomeBaseTypography.titleMd(
                            color: colors.onSurface,
                          ),
                        ),
                        Text(
                          'Personal Command Center',
                          style: HomeBaseTypography.labelSm(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onCloseOrCollapse != null)
                    Tooltip(
                      message: isDocked ? 'Collapse sidebar' : 'Close menu',
                      child: InkWell(
                        mouseCursor: WidgetStateMouseCursor.clickable,
                        key: isDocked
                            ? const Key('sidebar-collapse-button')
                            : null,
                        onTap: onCloseOrCollapse,
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: Semantics(
                            label: isDocked
                                ? 'Collapse navigation sidebar'
                                : 'Close navigation menu',
                            button: true,
                            child: Icon(
                              isDocked ? Icons.menu_open : Icons.close,
                              size: 20,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final dest in AppDestination.primaryDestinations)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: _DrawerNavTile(
                          destination: dest,
                          isSelected: dest == currentDestination,
                          onTap: () => onSelectDestination(dest),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: colors.outlineVariant, width: 1),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showOpenFullApp) ...[
                    _DrawerActionTile(
                      key: const Key('drawer-open-full-app-button'),
                      icon: Icons.open_in_new,
                      label: 'Open Full App',
                      onTap: () => onOpenFullAppSelected(onOpenFullApp),
                    ),
                    const SizedBox(height: 4),
                  ],
                  if (syncController != null)
                    _SidebarSyncStatusTile(controller: syncController!),
                  _DrawerNavTile(
                    destination: AppDestination.settings,
                    isSelected: currentDestination == AppDestination.settings,
                    onTap: () => onSelectDestination(AppDestination.settings),
                  ),
                  if (showQuitApp) ...[
                    const SizedBox(height: 4),
                    _DrawerActionTile(
                      key: const Key('drawer-quit-app-button'),
                      icon: Icons.power_settings_new,
                      label: 'Quit HomeBase',
                      foregroundColor: colors.error,
                      onTap: () => onQuitAppSelected(onQuitApp),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarSyncStatusTile extends StatelessWidget {
  const _SidebarSyncStatusTile({required this.controller});

  final GoogleDriveSyncController controller;

  String _relativeSyncTime(DateTime? lastSyncedAt) {
    if (lastSyncedAt == null) return 'Ready';
    final diff = DateTime.now().toUtc().difference(lastSyncedAt.toUtc());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isConnected) return const SizedBox.shrink();
        final colors = context.colors;
        final isSyncing = controller.isSyncing;
        final isError = controller.state == GoogleDriveSyncState.error;
        final statusLabel = isSyncing
            ? 'Syncing…'
            : (isError ? 'Retry' : _relativeSyncTime(controller.lastSyncedAt));

        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              key: const Key('sidebar-sync-button'),
              onTap: isSyncing
                  ? null
                  : () => unawaited(controller.syncNow(userInitiated: true)),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    if (isSyncing)
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.primary,
                        ),
                      )
                    else
                      Icon(
                        isError
                            ? Icons.cloud_off_outlined
                            : Icons.cloud_done_outlined,
                        size: 20,
                        color: isError ? colors.error : colors.primary,
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        isSyncing ? 'Syncing Drive…' : 'Sync Now',
                        style: HomeBaseTypography.labelLg(
                          color: isError ? colors.error : colors.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      statusLabel,
                      style: HomeBaseTypography.labelSm(
                        color: isError ? colors.error : colors.onSurfaceVariant,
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
  }
}

class _DrawerActionTile extends StatelessWidget {
  const _DrawerActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.foregroundColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final effectiveColor = foregroundColor ?? colors.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 20, color: effectiveColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: HomeBaseTypography.labelLg(color: effectiveColor),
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

class _DrawerNavTile extends StatelessWidget {
  const _DrawerNavTile({
    required this.destination,
    required this.isSelected,
    required this.onTap,
  });

  final AppDestination destination;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final bgColor = isSelected ? hb.surfaceVariantTint : Colors.transparent;
    final fgColor = isSelected ? colors.primary : colors.onSurfaceVariant;
    final duration = AppMotion.resolveDuration(context, AppMotion.micro);

    return AnimatedContainer(
      duration: duration,
      curve: AppMotion.emphasizedDecelerate,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(destination.icon, size: 20, color: fgColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    destination.drawerLabel,
                    style: HomeBaseTypography.labelLg(color: fgColor),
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
