import 'package:material_ui/material_ui.dart';

import '../../features/sync/google_drive_sync_controller.dart';
import '../theme/app_themes.dart';

/// Wraps a scrollable page body with pull-to-refresh Google Drive sync.
class HomeBaseRefreshable extends StatelessWidget {
  const HomeBaseRefreshable({
    super.key,
    required this.syncController,
    required this.child,
    this.onRefreshExtras,
  });

  final GoogleDriveSyncController? syncController;
  final Future<void> Function()? onRefreshExtras;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = syncController;
    if (controller == null && onRefreshExtras == null) {
      return child;
    }

    final colors = context.colors;
    return RefreshIndicator(
      color: colors.primary,
      backgroundColor: colors.surfaceContainerLowest,
      onRefresh: () async {
        if (onRefreshExtras != null) {
          await onRefreshExtras!();
        }
        if (controller == null) return;
        if (!controller.isConnected) {
          if (context.mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text(
                    'Connect Google Drive in Settings to sync across devices',
                  ),
                ),
              );
          }
          return;
        }
        final ok = await controller.syncNow(userInitiated: true);
        if (!ok && context.mounted && controller.lastError != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(controller.lastError!),
              ),
            );
        }
      },
      child: child,
    );
  }
}
