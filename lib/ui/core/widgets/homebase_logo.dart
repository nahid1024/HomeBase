import 'package:material_ui/material_ui.dart';

/// Displays the transparent HomeBase house mark.
class HomeBaseLogo extends StatelessWidget {
  const HomeBaseLogo({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/homebase_logo.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'HomeBase logo',
    );
  }
}
