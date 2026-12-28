import 'package:flutter/services.dart';

/// Native Android SAF file picker/saver backed by `MethodChannel("com.homebase.homebase/backup")`.
abstract final class BackupFileChannel {
  static const MethodChannel _channel = MethodChannel(
    'com.homebase.homebase/backup',
  );

  /// Launches Android's Create Document dialog and writes [content] to the chosen URI.
  /// Returns `true` if saved, `false` if cancelled, or `null` when unsupported.
  /// Throws [PlatformException] if writing the file fails.
  static Future<bool?> saveBackupFile({
    required String fileName,
    required String content,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('saveBackupFile', {
        'fileName': fileName,
        'content': content,
      });
    } on MissingPluginException {
      return null;
    }
  }

  /// Launches Android's Open Document dialog and returns the selected JSON content.
  /// Returns `supported: false` when unsupported, or `content: null` if cancelled.
  /// Throws [PlatformException] if reading the file fails.
  static Future<({bool supported, String? content})> pickBackupFile() async {
    try {
      final content = await _channel.invokeMethod<String>('pickBackupFile');
      return (supported: true, content: content);
    } on MissingPluginException {
      return (supported: false, content: null);
    }
  }
}
