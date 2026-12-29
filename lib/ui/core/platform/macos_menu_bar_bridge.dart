import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../features/pomodoro/view_models/pomodoro_view_model.dart';
import '../../features/workouts/view_models/workout_view_model.dart';
import '../utils/formatters.dart';

@immutable
class MacOsShellInfo {
  const MacOsShellInfo({
    required this.mainViewId,
    this.popoverViewId,
  });

  final int mainViewId;
  final int? popoverViewId;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MacOsShellInfo &&
        other.mainViewId == mainViewId &&
        other.popoverViewId == popoverViewId;
  }

  @override
  int get hashCode => Object.hash(mainViewId, popoverViewId);

  @override
  String toString() =>
      'MacOsShellInfo(mainViewId: $mainViewId, popoverViewId: $popoverViewId)';
}

/// Bridge for native macOS menu bar & multi-view shell lifecycle via
/// `MethodChannel('com.homebase.homebase/macos_shell')`.
abstract final class MacOsShellBridge {
  static const String channelName = 'com.homebase.homebase/macos_shell';
  static const MethodChannel _channel = MethodChannel(channelName);

  static final List<void Function(MacOsShellInfo info)>
  _shellConfiguredListeners = <void Function(MacOsShellInfo info)>[];
  static bool _handlerRegistered = false;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  static void ensureInitialized() {
    if (kIsWeb || _handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  static void addShellConfiguredListener(
    void Function(MacOsShellInfo info) listener,
  ) {
    ensureInitialized();
    if (!_shellConfiguredListeners.contains(listener)) {
      _shellConfiguredListeners.add(listener);
    }
  }

  static void removeShellConfiguredListener(
    void Function(MacOsShellInfo info) listener,
  ) {
    _shellConfiguredListeners.remove(listener);
  }

  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onShellConfigured') {
      final info = _parseShellInfo(call.arguments);
      if (info != null) {
        for (final listener in List<void Function(MacOsShellInfo)>.of(
          _shellConfiguredListeners,
        )) {
          listener(info);
        }
      }
    }
    return null;
  }

  static MacOsShellInfo? _parseShellInfo(dynamic raw) {
    if (raw is! Map) return null;
    final mainViewId = (raw['mainViewId'] as num?)?.toInt();
    if (mainViewId == null) return null;
    final popoverViewId = (raw['popoverViewId'] as num?)?.toInt();
    return MacOsShellInfo(
      mainViewId: mainViewId,
      popoverViewId: popoverViewId,
    );
  }

  static Future<MacOsShellInfo?> getShellInfo() async {
    if (kIsWeb) return null;
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'getShellInfo',
      );
      return _parseShellInfo(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> openFullApp() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('openFullApp');
    } on MissingPluginException {
      // No-op on non-macOS embedders.
    } on PlatformException {
      // Ignore transient platform channel errors.
    }
  }

  static Future<void> closePopover() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('closePopover');
    } on MissingPluginException {
      // No-op on non-macOS embedders.
    } on PlatformException {
      // Ignore transient platform channel errors.
    }
  }

  static Future<void> quitApp() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('quitApp');
    } on MissingPluginException {
      // No-op on non-macOS embedders.
    } on PlatformException {
      // Ignore transient platform channel errors.
    }
  }

  static Future<void> updateMenuBarTimer(String? text) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('updateMenuBarTimer', {
        'text': text,
      });
    } on MissingPluginException {
      // No-op on non-macOS embedders.
    } on PlatformException {
      // Ignore transient platform channel errors.
    }
  }

  static Future<void> setMenuBarEnabled(bool enabled) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('setMenuBarEnabled', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // No-op on non-macOS embedders.
    } on PlatformException {
      // Ignore transient platform channel errors.
    }
  }

  static Future<void> setLaunchBehavior(String mode) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('setLaunchBehavior', {
        'mode': mode,
      });
    } on MissingPluginException {
      // No-op on non-macOS embedders.
    } on PlatformException {
      // Ignore transient platform channel errors.
    }
  }

  static Future<String?> getGoogleClientId() async {
    if (kIsWeb) return null;
    try {
      final raw = await _channel.invokeMethod<String>('getGoogleClientId');
      final trimmed = raw?.trim();
      return (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

/// Native macOS `ASWebAuthenticationSession` bridge for OAuth 2.0 PKCE sign-in.
abstract final class MacOsOAuthBridge {
  static const String channelName = 'com.homebase.homebase/macos_oauth';
  static const MethodChannel _channel = MethodChannel(channelName);

  static Future<String?> authenticate({
    required String authUrl,
    required String callbackScheme,
  }) async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<String>('authenticate', {
        'authUrl': authUrl,
        'callbackScheme': callbackScheme,
      });
    } on MissingPluginException {
      return null;
    }
  }
}

/// Coordinates active countdown timer text between [PomodoroViewModel],
/// [WorkoutViewModel], and the native macOS menu bar status item.
class MenuBarTimerCoordinator extends ChangeNotifier {
  MenuBarTimerCoordinator({
    required this.pomodoroViewModel,
    required this.workoutViewModel,
    Future<void> Function(String? text)? onUpdateMenuBarTimer,
    this.listenToShellConfigured = true,
  }) : _onUpdateMenuBarTimer =
           onUpdateMenuBarTimer ?? MacOsShellBridge.updateMenuBarTimer {
    pomodoroViewModel.addListener(_handleTimerSourceChanged);
    workoutViewModel.addListener(_handleTimerSourceChanged);
    if (listenToShellConfigured) {
      MacOsShellBridge.addShellConfiguredListener(_handleShellConfigured);
    }
    syncNow(force: true);
  }

  final PomodoroViewModel pomodoroViewModel;
  final WorkoutViewModel workoutViewModel;
  final Future<void> Function(String? text) _onUpdateMenuBarTimer;
  final bool listenToShellConfigured;

  String? _lastSentText;
  bool _hasSyncedOnce = false;
  bool _disposed = false;

  static String? resolveTimerText({
    required PomodoroViewModel pomodoroViewModel,
    required WorkoutViewModel workoutViewModel,
  }) {
    if (pomodoroViewModel.state.isRunning) {
      return HomeBaseFormatters.formatMmSs(
        pomodoroViewModel.state.remainingSeconds,
      );
    }
    if (workoutViewModel.isCountdown && workoutViewModel.isTimerRunning) {
      return HomeBaseFormatters.formatMmSs(workoutViewModel.timerSeconds);
    }
    return null;
  }

  String? get currentTimerText => resolveTimerText(
    pomodoroViewModel: pomodoroViewModel,
    workoutViewModel: workoutViewModel,
  );

  String? get lastSentTimerText => _lastSentText;

  void _handleTimerSourceChanged() {
    syncNow();
  }

  void _handleShellConfigured(MacOsShellInfo _) {
    syncNow(force: true);
  }

  void syncNow({bool force = false}) {
    if (_disposed) return;
    final nextText = currentTimerText;
    if (!force && _hasSyncedOnce && nextText == _lastSentText) {
      return;
    }
    _hasSyncedOnce = true;
    _lastSentText = nextText;
    unawaited(_onUpdateMenuBarTimer(nextText));
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    pomodoroViewModel.removeListener(_handleTimerSourceChanged);
    workoutViewModel.removeListener(_handleTimerSourceChanged);
    if (listenToShellConfigured) {
      MacOsShellBridge.removeShellConfiguredListener(_handleShellConfigured);
    }
    super.dispose();
  }
}
