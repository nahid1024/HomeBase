import 'package:material_ui/material_ui.dart';

import '../motion/app_motion.dart';
import '../theme/app_themes.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'animated_primitives.dart';

/// Pill status badge supporting an optional leading dot or icon with smooth state morphing.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.leadingDotColor,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
    this.tabular = false,
  });

  final String label;
  final Color? leadingDotColor;
  final IconData? icon;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hb = context.hbColors;
    final bg = backgroundColor ?? hb.surfaceVariantTint;
    final fg = foregroundColor ?? colors.primary;
    final duration = AppMotion.resolveDuration(context, AppMotion.micro);

    final textStyle = tabular
        ? HomeBaseTypography.labelSm(color: fg).copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          )
        : HomeBaseTypography.labelSm(color: fg);

    return AnimatedContainer(
      duration: duration,
      curve: AppMotion.emphasizedDecelerate,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingDotColor != null) ...[
            AnimatedContainer(
              duration: duration,
              curve: AppMotion.emphasizedDecelerate,
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: leadingDotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 6),
          ],
          HomeBaseAnimatedText(label, style: textStyle),
        ],
      ),
    );
  }
}
