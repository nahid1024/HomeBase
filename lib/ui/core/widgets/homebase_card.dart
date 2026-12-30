import 'package:material_ui/material_ui.dart';

import '../motion/app_motion.dart';
import '../theme/app_themes.dart';
import '../theme/app_tokens.dart';

/// Flat editorial card with 16px rounded corners, crisp border transitions, and calm press scale.
class HomeBaseCard extends StatefulWidget {
  const HomeBaseCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppTokens.gutterMd),
    this.borderColor,
    this.borderWidth = 1,
    this.backgroundColor,
    this.radius = AppTokens.radiusLg,
    this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final double borderWidth;
  final Color? backgroundColor;
  final double radius;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<HomeBaseCard> createState() => _HomeBaseCardState();
}

class _HomeBaseCardState extends State<HomeBaseCard> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final resolvedBg = widget.backgroundColor ?? colors.surfaceContainerLowest;
    final resolvedBorder = widget.borderColor ?? colors.outlineVariant;
    final microDuration = AppMotion.resolveDuration(context, AppMotion.micro);
    final pressDuration = AppMotion.resolveDuration(context, AppMotion.press);
    final isInteractive = widget.onTap != null || widget.onLongPress != null;

    final cardContainer = AnimatedContainer(
      duration: microDuration,
      curve: AppMotion.emphasizedDecelerate,
      decoration: BoxDecoration(
        color: resolvedBg,
        borderRadius: BorderRadius.circular(widget.radius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(color: resolvedBorder, width: widget.borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: isInteractive
            ? InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: widget.onTap,
                onLongPress: widget.onLongPress,
                onHighlightChanged: (highlighted) {
                  if (_isPressed != highlighted) {
                    setState(() => _isPressed = highlighted);
                  }
                },
                splashColor: colors.primary.withValues(alpha: 0.08),
                highlightColor: colors.surfaceContainerLow,
                child: Padding(padding: widget.padding, child: widget.child),
              )
            : Padding(padding: widget.padding, child: widget.child),
      ),
    );

    if (!isInteractive) {
      return cardContainer;
    }

    return AnimatedScale(
      scale: _isPressed ? 0.98 : 1.0,
      duration: pressDuration,
      curve: AppMotion.emphasizedDecelerate,
      child: cardContainer,
    );
  }
}
