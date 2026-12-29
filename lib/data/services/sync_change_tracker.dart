import 'package:flutter/foundation.dart';

/// Tracks local data mutations that should be pushed to Google Drive.
///
/// Remote merges run inside [runSuppressed] so applying synced data locally
/// does not re-trigger an immediate upload loop.
class SyncChangeTracker extends ChangeNotifier {
  bool _suppress = false;
  DateTime? _lastLocalChangeAt;

  bool get isSuppressed => _suppress;
  DateTime? get lastLocalChangeAt => _lastLocalChangeAt;

  void markDirty({DateTime? at}) {
    if (_suppress) return;
    _lastLocalChangeAt = (at ?? DateTime.now()).toUtc();
    notifyListeners();
  }

  Future<T> runSuppressed<T>(Future<T> Function() action) async {
    final prev = _suppress;
    _suppress = true;
    try {
      return await action();
    } finally {
      _suppress = prev;
    }
  }
}
