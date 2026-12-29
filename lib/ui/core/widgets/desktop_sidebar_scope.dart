import 'package:material_ui/material_ui.dart';

/// Exposes desktop docked-sidebar state to descendants such as [HomeBaseAppBar].
class DesktopSidebarScope extends InheritedWidget {
  const DesktopSidebarScope({
    super.key,
    required this.isWideDesktop,
    required this.isDockedOpen,
    this.onToggleSidebar,
    required super.child,
  });

  final bool isWideDesktop;
  final bool isDockedOpen;
  final VoidCallback? onToggleSidebar;

  static DesktopSidebarScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<DesktopSidebarScope>();
  }

  @override
  bool updateShouldNotify(DesktopSidebarScope oldWidget) {
    return isWideDesktop != oldWidget.isWideDesktop ||
        isDockedOpen != oldWidget.isDockedOpen ||
        onToggleSidebar != oldWidget.onToggleSidebar;
  }
}
