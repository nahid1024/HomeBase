import 'package:material_ui/material_ui.dart';

/// Top-level pages accessible via Homepage cards and the navigation drawer.
enum AppDestination {
  homepage(
    appBarTitle: 'HomeBase',
    drawerLabel: 'Homepage',
    icon: Icons.home_outlined,
  ),
  myDay(
    appBarTitle: 'MyDay',
    drawerLabel: 'MyDay',
    icon: Icons.today_outlined,
  ),
  pomodoro(
    appBarTitle: 'Pomodoro Timer',
    drawerLabel: 'Pomodoro Timer',
    icon: Icons.timer_outlined,
  ),
  expenses(
    appBarTitle: 'Expense Tracker',
    drawerLabel: 'Expense Tracker',
    icon: Icons.account_balance_wallet_outlined,
  ),
  workouts(
    appBarTitle: 'Workout Tracker',
    drawerLabel: 'Workout Tracker',
    icon: Icons.fitness_center_outlined,
  ),
  settings(
    appBarTitle: 'Settings',
    drawerLabel: 'Settings & Themes',
    icon: Icons.settings_outlined,
  );

  const AppDestination({
    required this.appBarTitle,
    required this.drawerLabel,
    required this.icon,
  });

  final String appBarTitle;
  final String drawerLabel;
  final IconData icon;

  static const List<AppDestination> primaryDestinations = [
    homepage,
    myDay,
    pomodoro,
    expenses,
    workouts,
  ];
}
