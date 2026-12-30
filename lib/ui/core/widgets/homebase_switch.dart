import 'package:material_ui/material_ui.dart';

import '../motion/app_motion.dart';
import '../theme/app_themes.dart';
import '../theme/app_tokens.dart';

/// Custom editorial pill toggle matching the 44x24 Stitch switch design.
class HomeBaseSwitch extends StatelessWidget {
  const HomeBaseSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticsLabel,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duration = AppMotion.resolveDuration(
      context,
      AppMotion.switchToggle,
    );

    return Semantics(
      toggled: value,
      label: semanticsLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => onChanged(!value),
          child: AnimatedContainer(
            duration: duration,
            curve: AppMotion.emphasizedDecelerate,
            width: 44,
            height: 24,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value ? colors.primary : colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppTokens.radiusFull),
              border: value
                  ? null
                  : Border.all(color: colors.outlineVariant, width: 1),
            ),
            child: AnimatedAlign(
              duration: duration,
              curve: AppMotion.emphasizedDecelerate,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: value
                      ? colors.onPrimary
                      : colors.surfaceContainerLowest,
                  border: value
                      ? null
                      : Border.all(color: colors.outlineVariant, width: 1),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
