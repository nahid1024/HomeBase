import 'package:material_ui/material_ui.dart';

import '../theme/app_themes.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';

/// Sticky top header bar matching HomeBase HTML shell.
class HomeBaseAppBar extends StatelessWidget {
  const HomeBaseAppBar({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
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
                        onTap: () => Scaffold.of(innerContext).openDrawer(),
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Center(
                            child: Semantics(
                              label: 'Open navigation menu',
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
                Expanded(
                  child: Text(
                    title,
                    style: HomeBaseTypography.titleLg(color: colors.onSurface),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
