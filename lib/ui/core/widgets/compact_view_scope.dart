import 'package:material_ui/material_ui.dart';

/// Exposes whether the current widget tree is hosted inside the compact
/// macOS menu bar popover and provides the callback to open the full desktop app.
class CompactViewScope extends InheritedWidget {
  const CompactViewScope({
    super.key,
    required this.isCompact,
    this.onOpenFullApp,
    this.onQuitApp,
    required super.child,
  });

  final bool isCompact;
  final VoidCallback? onOpenFullApp;
  final VoidCallback? onQuitApp;

  static CompactViewScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<CompactViewScope>();
  }

  static CompactViewScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'No CompactViewScope found in context.');
    return scope!;
  }

  @override
  bool updateShouldNotify(CompactViewScope oldWidget) {
    return isCompact != oldWidget.isCompact ||
        onOpenFullApp != oldWidget.onOpenFullApp ||
        onQuitApp != oldWidget.onQuitApp;
  }
}
