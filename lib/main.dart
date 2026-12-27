import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/homebase_dependencies.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await HomeBaseDependencies.initialize();
  final viewModels = await dependencies.createHydratedViewModels();
  runApp(HomeBaseApp(dependencies: dependencies, viewModels: viewModels));
}
