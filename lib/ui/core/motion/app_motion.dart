import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_themes.dart';
import '../theme/app_tokens.dart';

/// Calm & Fluid motion tokens and modal presentation helpers for HomeBase.
abstract final class AppMotion {
  static const Curve emphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Curve emphasizedAccelerate = Cubic(0.3, 0.0, 0.8, 0.15);
  static const Curve standard = Cubic(0.2, 0.0, 0.0, 1.0);

  static const Duration press = Duration(milliseconds: 140);
  static const Duration micro = Duration(milliseconds: 240);
  static const Duration switchToggle = Duration(milliseconds: 220);
  static const Duration modeSlide = Duration(milliseconds: 280);
  static const Duration formExpand = Duration(milliseconds: 320);

  static const Duration screenForward = Duration(milliseconds: 360);
  static const Duration screenBack = Duration(milliseconds: 320);
  static const Duration screenPeer = Duration(milliseconds: 340);

  static const Duration dialogEnter = Duration(milliseconds: 340);
  static const Duration dialogExit = Duration(milliseconds: 240);
  static const Duration sheetEnter = Duration(milliseconds: 360);
  static const Duration sheetExit = Duration(milliseconds: 260);

  static const Duration themeChange = Duration(milliseconds: 360);
  static const Duration progressFill = Duration(milliseconds: 420);
  static const Duration staggerStep = Duration(milliseconds: 35);
  static const Duration staggerItem = Duration(milliseconds: 340);

  static Duration resolveDuration(BuildContext context, Duration normal) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
  }
}

/// Presents a centered dialog with soft scale + fade over a subtly blurred scrim.
Future<T?> showHomeBaseDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return Navigator.of(context, rootNavigator: true).push<T>(
    _HomeBaseDialogRoute<T>(
      builder: builder,
      barrierDismissible: barrierDismissible,
      reducedMotion: MediaQuery.disableAnimationsOf(context),
      scrimMaxAlpha: isDark ? 0.56 : 0.32,
    ),
  );
}

/// Presents a bottom sheet with smooth slide-up over a softly blurred scrim.
Future<T?> showHomeBaseBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return Navigator.of(context, rootNavigator: true).push<T>(
    _HomeBaseBottomSheetRoute<T>(
      builder: builder,
      reducedMotion: MediaQuery.disableAnimationsOf(context),
      scrimMaxAlpha: isDark ? 0.56 : 0.32,
    ),
  );
}

class _HomeBaseDialogRoute<T> extends PopupRoute<T> {
  _HomeBaseDialogRoute({
    required this.builder,
    required this.barrierDismissible,
    required this.reducedMotion,
    required this.scrimMaxAlpha,
  });

  final WidgetBuilder builder;
  @override
  final bool barrierDismissible;
  final bool reducedMotion;
  final double scrimMaxAlpha;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => 'Dismiss dialog';

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.dialogEnter;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.dialogExit;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final child = builder(context);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: child,
        ),
      );
    }
    return child;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: AppMotion.emphasizedDecelerate,
      reverseCurve: AppMotion.emphasizedAccelerate,
    );

    return Stack(
      children: [
        _BlurredBarrier(
          animation: curved,
          maxAlpha: scrimMaxAlpha,
          dismissible: barrierDismissible,
          onDismiss: () => Navigator.of(context).maybePop(),
        ),
        FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.03),
              end: Offset.zero,
            ).animate(curved),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeBaseBottomSheetRoute<T> extends PopupRoute<T> {
  _HomeBaseBottomSheetRoute({
    required this.builder,
    required this.reducedMotion,
    required this.scrimMaxAlpha,
  });

  final WidgetBuilder builder;
  final bool reducedMotion;
  final double scrimMaxAlpha;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Dismiss bottom sheet';

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.sheetEnter;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.sheetExit;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _HomeBaseSheetContainer(child: builder(context));
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: AppMotion.emphasizedDecelerate,
      reverseCurve: AppMotion.emphasizedAccelerate,
    );

    return Stack(
      children: [
        _BlurredBarrier(
          animation: curved,
          maxAlpha: scrimMaxAlpha,
          dismissible: true,
          onDismiss: () => Navigator.of(context).maybePop(),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: FadeTransition(
            opacity: Tween<double>(begin: 0.6, end: 1.0).animate(curved),
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeBaseSheetContainer extends StatefulWidget {
  const _HomeBaseSheetContainer({required this.child});

  final Widget child;

  @override
  State<_HomeBaseSheetContainer> createState() =>
      _HomeBaseSheetContainerState();
}

class _HomeBaseSheetContainerState extends State<_HomeBaseSheetContainer> {
  double _dragOffset = 0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sheetContent = GestureDetector(
      onVerticalDragUpdate: (details) {
        if (details.delta.dy > 0 || _dragOffset > 0) {
          setState(() {
            _dragOffset = (_dragOffset + details.delta.dy).clamp(0.0, 220.0);
          });
        }
      },
      onVerticalDragEnd: (details) {
        if (_dragOffset > 72 || (details.primaryVelocity ?? 0) > 500) {
          Navigator.of(context).maybePop();
        } else {
          setState(() => _dragOffset = 0);
        }
      },
      child: AnimatedContainer(
        duration: _dragOffset == 0 ? AppMotion.micro : Duration.zero,
        curve: AppMotion.emphasizedDecelerate,
        transform: Matrix4.translationValues(0, _dragOffset, 0),
        child: Material(
          color: colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            side: BorderSide(color: colors.outlineVariant, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  ),
                ),
                const SizedBox(height: 4),
                widget.child,
              ],
            ),
          ),
        ),
      ),
    );
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: sheetContent,
      );
    }
    return sheetContent;
  }
}

class _BlurredBarrier extends StatelessWidget {
  const _BlurredBarrier({
    required this.animation,
    required this.maxAlpha,
    required this.dismissible,
    required this.onDismiss,
  });

  final Animation<double> animation;
  final double maxAlpha;
  final bool dismissible;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value.clamp(0.0, 1.0);
        if (t <= 0.01) {
          return const SizedBox.shrink();
        }
        return Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: dismissible ? onDismiss : null,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 3.5 * t, sigmaY: 3.5 * t),
              child: ColoredBox(
                color: Colors.black.withValues(alpha: maxAlpha * t),
              ),
            ),
          ),
        );
      },
    );
  }
}
