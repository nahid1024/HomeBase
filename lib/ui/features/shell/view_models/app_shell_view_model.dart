import 'package:flutter/foundation.dart';

import '../../../../domain/models/app_destination.dart';

class AppShellViewModel extends ChangeNotifier {
  AppDestination _currentDestination = AppDestination.homepage;

  AppDestination get currentDestination => _currentDestination;

  void navigateTo(AppDestination destination) {
    if (_currentDestination == destination) return;
    _currentDestination = destination;
    notifyListeners();
  }
}
