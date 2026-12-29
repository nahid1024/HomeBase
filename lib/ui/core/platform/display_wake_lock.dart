import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native wake lock helper backed by Android's `FLAG_KEEP_SCREEN_ON`.
abstract final class DisplayWakeLock {
  static const MethodChannel _channel = MethodChannel(
    'com.homebase.homebase/display',
  );

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform != TargetPlatform.macOS;

  static Future<void> setEnabled(bool enabled) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // No-op when running widget tests or non-Android embedders.
    } on PlatformException {
      // Ignore transient platform channel errors.
    }
  }
}
