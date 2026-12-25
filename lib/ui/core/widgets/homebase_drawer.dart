import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/app_destination.dart';
import '../motion/app_motion.dart';
import '../theme/app_themes.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'homebase_logo.dart';

/// Left slide-out navigation drawer matching components/drawer.html.
class HomeBaseDrawer extends StatelessWidget {
  const HomeBaseDrawer({
    super.key,
    required this.currentDestination,
    required this.onSelectDestination,
  });

  final AppDestination currentDestination;
  final ValueChanged<AppDestination> onSelectDestination;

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
      child: SafeArea(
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
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: Icon(
                          Icons.close,
                          size: 20,
                          color: colors.onSurfaceVariant,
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
                            onTap: () {
                              Navigator.of(context).pop();
                              onSelectDestination(dest);
                            },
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
                child: _DrawerNavTile(
                  destination: AppDestination.settings,
                  isSelected: currentDestination == AppDestination.settings,
                  onTap: () {
                    Navigator.of(context).pop();
                    onSelectDestination(AppDestination.settings);
                  },
                ),
              ),
            ],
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
