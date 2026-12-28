import 'package:material_ui/material_ui.dart';

import '../motion/app_motion.dart';
import '../theme/app_tokens.dart';

/// Smoothly expands and collapses inline forms and optional panels.
class HomeBaseExpandable extends StatelessWidget {
  const HomeBaseExpandable({
    super.key,
    required this.expanded,
    required this.child,
  });

  final bool expanded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final expandDuration = AppMotion.resolveDuration(
      context,
      AppMotion.formExpand,
    );
    final switchDuration = AppMotion.resolveDuration(
      context,
      const Duration(milliseconds: 280),
    );

    return AnimatedSize(
      duration: expandDuration,
      curve: AppMotion.emphasizedDecelerate,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.antiAlias,
      child: AnimatedSwitcher(
        duration: switchDuration,
        switchInCurve: AppMotion.emphasizedDecelerate,
        switchOutCurve: AppMotion.emphasizedAccelerate,
        transitionBuilder: (widget, animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.04),
                end: Offset.zero,
              ).animate(animation),
              child: widget,
            ),
          );
        },
        child: expanded
            ? KeyedSubtree(key: const ValueKey<bool>(true), child: child)
            : const SizedBox.shrink(key: ValueKey<bool>(false)),
      ),
    );
  }
}

/// Smoothly animated linear progress bar for budgets and todo completion.
class HomeBaseProgressBar extends StatelessWidget {
  const HomeBaseProgressBar({
    super.key,
    required this.value,
    required this.color,
    required this.backgroundColor,
    this.minHeight = 8,
  });

  final double value;
  final Color color;
  final Color backgroundColor;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);
    final duration = AppMotion.resolveDuration(context, AppMotion.progressFill);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.radiusFull),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: clamped),
        duration: duration,
        curve: AppMotion.emphasizedDecelerate,
        builder: (context, animatedValue, _) {
          return LinearProgressIndicator(
            value: animatedValue,
            minHeight: minHeight,
            backgroundColor: backgroundColor,
            color: color,
          );
        },
      ),
    );
  }
}

/// Plain default text display without slide/fade overlap effects on text changes.
class HomeBaseAnimatedText extends StatelessWidget {
  const HomeBaseAnimatedText(
    this.text, {
    super.key,
    required this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

/// Calm staggered card reveal used during initial app launch (`epoch > 0`).
class HomeBaseStaggeredEntrance extends StatefulWidget {
  const HomeBaseStaggeredEntrance({
    super.key,
    required this.index,
    required this.epoch,
    required this.child,
  });

  final int index;
  final int epoch;
  final Widget child;

  @override
  State<HomeBaseStaggeredEntrance> createState() =>
      _HomeBaseStaggeredEntranceState();
}

class _HomeBaseStaggeredEntranceState extends State<HomeBaseStaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late CurvedAnimation _curved;
  bool _started = false;

  void _configureAnimation() {
    final delayMs = 100 + widget.index.clamp(0, 12) * 55;
    const itemMs = 440;
    final totalMs = delayMs + itemMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        delayMs / totalMs,
        1.0,
        curve: AppMotion.emphasizedDecelerate,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _configureAnimation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (widget.epoch <= 0 || reducedMotion) {
      _controller.value = 1.0;
      _started = true;
    } else if (!_started) {
      _started = true;
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant HomeBaseStaggeredEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      final delayMs = 100 + widget.index.clamp(0, 12) * 55;
      const itemMs = 440;
      final totalMs = delayMs + itemMs;
      _controller.duration = Duration(milliseconds: totalMs);
      _curved.dispose();
      _curved = CurvedAnimation(
        parent: _controller,
        curve: Interval(
          delayMs / totalMs,
          1.0,
          curve: AppMotion.emphasizedDecelerate,
        ),
      );
    }
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (widget.epoch <= 0 || reducedMotion) {
      _controller.value = 1.0;
    } else if (widget.epoch != oldWidget.epoch) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.epoch <= 0 || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _curved,
      child: widget.child,
      builder: (context, child) {
        final t = _curved.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}
