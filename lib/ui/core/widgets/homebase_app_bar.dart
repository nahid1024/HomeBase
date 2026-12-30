import 'package:material_ui/material_ui.dart';

import '../theme/app_themes.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'compact_view_scope.dart';
import 'desktop_sidebar_scope.dart';
import 'homebase_logo.dart';

/// Sticky top header bar matching HomeBase HTML shell.
class HomeBaseAppBar extends StatelessWidget {
  const HomeBaseAppBar({
    super.key,
    required this.title,
    this.trailing,
    this.showLogo = false,
  });

  final String title;
  final Widget? trailing;
  final bool showLogo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final compactScope = CompactViewScope.maybeOf(context);
    final sidebarScope = DesktopSidebarScope.maybeOf(context);
    final isDockedSidebarOpen = sidebarScope?.isDockedOpen ?? false;
    final isWideDesktop = sidebarScope?.isWideDesktop ?? false;
    final onOpenFullApp = compactScope?.onOpenFullApp;
    final onQuitApp = compactScope?.onQuitApp;
    final showCompactTrailing =
        trailing == null &&
        (compactScope?.isCompact ?? false) &&
        (onOpenFullApp != null || onQuitApp != null);
    final effectiveTrailing =
        trailing ??
        (showCompactTrailing
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onOpenFullApp != null)
                    _CompactFullAppButton(onPressed: onOpenFullApp),
                  if (onOpenFullApp != null && onQuitApp != null)
                    const SizedBox(width: 6),
                  if (onQuitApp != null)
                    _CompactQuitButton(onPressed: onQuitApp),
                ],
              )
            : null);

    return Material(
      color: colors.surface,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: colors.outlineVariant, width: 1),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.pageMargin,
              vertical: 12,
            ),
            child: Row(
              children: [
                if (!isDockedSidebarOpen) ...[
                  Builder(
                    builder: (innerContext) {
                      return Material(
                        color: colors.surfaceContainerLowest,
                        shape: CircleBorder(
                          side: BorderSide(
                            color: colors.outlineVariant,
                            width: 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          mouseCursor: WidgetStateMouseCursor.clickable,
                          key: isWideDesktop
                              ? const Key('sidebar-expand-button')
                              : null,
                          onTap: isWideDesktop
                              ? sidebarScope?.onToggleSidebar
                              : () => Scaffold.of(innerContext).openDrawer(),
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Center(
                              child: Semantics(
                                label: isWideDesktop
                                    ? 'Open navigation sidebar'
                                    : 'Open navigation menu',
                                button: true,
                                child: Icon(
                                  Icons.menu,
                                  size: 20,
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 12),
                ],
                if (showLogo) ...[
                  const HomeBaseLogo(size: 26),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: HomeBaseTypography.titleLg(color: colors.onSurface),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (effectiveTrailing != null) ...[
                  const SizedBox(width: 8),
                  effectiveTrailing,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactFullAppButton extends StatelessWidget {
  const _CompactFullAppButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    return Tooltip(
      message: 'Open Full App',
      child: Material(
        color: hb.surfaceVariantTint,
        shape: StadiumBorder(
          side: BorderSide(color: colors.outlineVariant, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          key: const Key('open-full-app-button'),
          onTap: onPressed,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.open_in_new, size: 15, color: colors.primary),
                const SizedBox(width: 5),
                Text(
                  'Full App',
                  style: HomeBaseTypography.labelMd(color: colors.primary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactQuitButton extends StatelessWidget {
  const _CompactQuitButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    return Tooltip(
      message: 'Quit HomeBase',
      child: Material(
        color: hb.surfaceVariantTint,
        shape: CircleBorder(
          side: BorderSide(color: colors.outlineVariant, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          key: const Key('quit-app-button'),
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 32,
            height: 32,
            child: Center(
              child: Semantics(
                label: 'Quit HomeBase',
                button: true,
                child: Icon(
                  Icons.power_settings_new,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
