import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/models/routine_models.dart';

abstract class NotificationService {
  Future<bool> hasPermission();
  Future<bool> requestPermission();
  Future<bool> canScheduleExactAlarms();
  Future<void> openExactAlarmSettings();
  Future<bool> isIgnoringBatteryOptimizations();
  Future<void> requestIgnoreBatteryOptimizations();
  Future<void> scheduleTodoReminder({
    required String id,
    required String title,
    required DateTime triggerAt,
  });
  Future<void> cancelTodoReminder(String id);
  Future<void> startPomodoroNotifications({
    required String ongoingTitle,
    required String ongoingSubtitle,
    required String completeTitle,
    required String completeBody,
    required DateTime targetEndTime,
    required bool chimeEnabled,
    String? chimeSoundUri,
    required bool restoreDnd,
  });
  Future<void> cancelPomodoroNotifications();
  Future<void> cancelAll();
  Future<String?> getInitialDestination();
  void setOnNotificationTap(void Function(String destination)? handler);
}

abstract class DndService {
  bool get isSupported;
  Future<bool> hasPolicyAccess();
  Future<void> openPolicyAccessSettings();
  Future<bool> enableFocusDnd();
  Future<void> restorePreviousDnd();
}

abstract class ChimeService {
  bool get supportsPicker;
  Future<void> playChime({String? soundUri});
  Future<({String? uri, String title})?> pickChimeSound({String? currentUri});
}

abstract class CalendarService {
  Future<bool> hasPermission();
  Future<bool> requestPermission();
  Future<List<DeviceCalendar>> listCalendars();
  Future<List<CalendarEvent>> fetchTodayEvents({
    List<String>? calendarIds,
    bool use24HourClock = false,
  });
}

class PlatformNotificationService implements NotificationService {
  PlatformNotificationService();

  static const MethodChannel _channel = MethodChannel(
    'com.homebase.homebase/notifications',
  );

  void Function(String destination)? _tapHandler;
  bool _handlerRegistered = false;

  @override
  Future<bool> hasPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> canScheduleExactAlarms() async {
    try {
      return await _channel.invokeMethod<bool>('canScheduleExactAlarms') ??
          true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return true;
    }
  }

  @override
  Future<void> openExactAlarmSettings() async {
    try {
      await _channel.invokeMethod<void>('openExactAlarmSettings');
    } on MissingPluginException {
      // No-op on unsupported embedders.
    } on PlatformException {
      // Ignore transient platform errors.
    }
  }

  @override
  Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      return await _channel.invokeMethod<bool>(
            'isIgnoringBatteryOptimizations',
          ) ??
          true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return true;
    }
  }

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {
    try {
      await _channel.invokeMethod<void>('requestIgnoreBatteryOptimizations');
    } on MissingPluginException {
      // No-op on unsupported embedders.
    } on PlatformException {
      // Ignore transient platform errors.
    }
  }

  @override
  Future<void> scheduleTodoReminder({
    required String id,
    required String title,
    required DateTime triggerAt,
  }) async {
    try {
      await _channel.invokeMethod<void>('scheduleTodoReminder', {
        'id': id,
        'title': title,
        'triggerAtMillis': triggerAt.millisecondsSinceEpoch,
      });
    } on MissingPluginException {
      // No-op on unsupported embedders.
    } on PlatformException {
      // Ignore transient platform errors.
    }
  }

  @override
  Future<void> cancelTodoReminder(String id) async {
    try {
      await _channel.invokeMethod<void>('cancelTodoReminder', {'id': id});
    } on MissingPluginException {
      // No-op.
    } on PlatformException {
      // Ignore.
    }
  }

  @override
  Future<void> startPomodoroNotifications({
    required String ongoingTitle,
    required String ongoingSubtitle,
    required String completeTitle,
    required String completeBody,
    required DateTime targetEndTime,
    required bool chimeEnabled,
    String? chimeSoundUri,
    required bool restoreDnd,
  }) async {
    try {
      await _channel.invokeMethod<void>('startPomodoroNotifications', {
        'ongoingTitle': ongoingTitle,
        'ongoingSubtitle': ongoingSubtitle,
        'completeTitle': completeTitle,
        'completeBody': completeBody,
        'targetEndMillis': targetEndTime.millisecondsSinceEpoch,
        'chimeEnabled': chimeEnabled,
        'chimeSoundUri': chimeSoundUri,
        'restoreDnd': restoreDnd,
      });
    } on MissingPluginException {
      // No-op.
    } on PlatformException {
      // Ignore.
    }
  }

  @override
  Future<void> cancelPomodoroNotifications() async {
    try {
      await _channel.invokeMethod<void>('cancelPomodoroNotifications');
    } on MissingPluginException {
      // No-op.
    } on PlatformException {
      // Ignore.
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await _channel.invokeMethod<void>('cancelAll');
    } on MissingPluginException {
      // No-op.
    } on PlatformException {
      // Ignore.
    }
  }

  @override
  Future<String?> getInitialDestination() async {
    try {
      return await _channel.invokeMethod<String>('getInitialDestination');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  void setOnNotificationTap(void Function(String destination)? handler) {
    _tapHandler = handler;
    if (!_handlerRegistered) {
      _handlerRegistered = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onNotificationTap') {
          final dest = call.arguments as String?;
          if (dest != null) {
            _tapHandler?.call(dest);
          }
        }
      });
    }
  }
}

class PlatformDndService implements DndService {
  const PlatformDndService();

  static const MethodChannel _channel = MethodChannel(
    'com.homebase.homebase/dnd',
  );

  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  Future<bool> hasPolicyAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasPolicyAccess') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> openPolicyAccessSettings() async {
    try {
      await _channel.invokeMethod<void>('openPolicyAccessSettings');
    } on MissingPluginException {
      // No-op.
    } on PlatformException {
      // Ignore.
    }
  }

  @override
  Future<bool> enableFocusDnd() async {
    try {
      return await _channel.invokeMethod<bool>('enableFocusDnd') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> restorePreviousDnd() async {
    try {
      await _channel.invokeMethod<void>('restorePreviousDnd');
    } on MissingPluginException {
      // No-op.
    } on PlatformException {
      // Ignore.
    }
  }
}

class PlatformChimeService implements ChimeService {
  const PlatformChimeService();

  static const MethodChannel _channel = MethodChannel(
    'com.homebase.homebase/chime',
  );

  @override
  bool get supportsPicker =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> playChime({String? soundUri}) async {
    try {
      await _channel.invokeMethod<void>('playChime', {
        'soundUri': soundUri,
      });
    } on MissingPluginException {
      // No-op.
    } on PlatformException {
      // Ignore.
    }
  }

  @override
  Future<({String? uri, String title})?> pickChimeSound({
    String? currentUri,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'pickChimeSound',
        {'currentUri': currentUri},
      );
      if (result == null) return null;
      return (
        uri: result['uri'] as String?,
        title: (result['title'] as String?) ?? 'Default device chime',
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

class PlatformCalendarService implements CalendarService {
  const PlatformCalendarService();

  static const MethodChannel _channel = MethodChannel(
    'com.homebase.homebase/calendar',
  );

  @override
  Future<bool> hasPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<List<DeviceCalendar>> listCalendars() async {
    try {
      final raw = await _channel.invokeListMethod<dynamic>('listCalendars');
      if (raw == null) return const [];
      return [
        for (final item in raw)
          if (item is Map)
            DeviceCalendar(
              id: (item['id'] as String?) ?? '',
              name: (item['name'] as String?) ?? 'Calendar',
              accountName: (item['accountName'] as String?) ?? '',
              colorValue: (item['colorValue'] as num?)?.toInt() ?? 0xFF4A6B5D,
              isPrimary: item['isPrimary'] as bool? ?? false,
            ),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<List<CalendarEvent>> fetchTodayEvents({
    List<String>? calendarIds,
    bool use24HourClock = false,
  }) async {
    try {
      final raw = await _channel.invokeListMethod<dynamic>('fetchTodayEvents', {
        'calendarIds': calendarIds,
        'use24HourClock': use24HourClock,
      });
      if (raw == null) return const [];
      return [
        for (final item in raw)
          if (item is Map)
            CalendarEvent(
              id: (item['id'] as String?) ?? '',
              title: (item['title'] as String?) ?? 'Untitled Event',
              subtitle: (item['subtitle'] as String?) ?? '',
              time: (item['time'] as String?) ?? '',
              isVideoCall: item['isVideoCall'] as bool? ?? false,
            ),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }
}

class NoopNotificationService implements NotificationService {
  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> cancelPomodoroNotifications() async {}

  @override
  Future<void> cancelTodoReminder(String id) async {}

  @override
  Future<String?> getInitialDestination() async => null;

  @override
  Future<bool> hasPermission() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> canScheduleExactAlarms() async => true;

  @override
  Future<void> openExactAlarmSettings() async {}

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => true;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}

  @override
  Future<void> scheduleTodoReminder({
    required String id,
    required String title,
    required DateTime triggerAt,
  }) async {}

  @override
  void setOnNotificationTap(void Function(String destination)? handler) {}

  @override
  Future<void> startPomodoroNotifications({
    required String ongoingTitle,
    required String ongoingSubtitle,
    required String completeTitle,
    required String completeBody,
    required DateTime targetEndTime,
    required bool chimeEnabled,
    String? chimeSoundUri,
    required bool restoreDnd,
  }) async {}
}

class NoopDndService implements DndService {
  const NoopDndService();

  @override
  bool get isSupported => false;

  @override
  Future<bool> enableFocusDnd() async => false;

  @override
  Future<bool> hasPolicyAccess() async => false;

  @override
  Future<void> openPolicyAccessSettings() async {}

  @override
  Future<void> restorePreviousDnd() async {}
}

class NoopChimeService implements ChimeService {
  const NoopChimeService();

  @override
  bool get supportsPicker => false;

  @override
  Future<void> playChime({String? soundUri}) async {}

  @override
  Future<({String? uri, String title})?> pickChimeSound({
    String? currentUri,
  }) async => null;
}

class NoopCalendarService implements CalendarService {
  const NoopCalendarService();

  @override
  Future<List<CalendarEvent>> fetchTodayEvents({
    List<String>? calendarIds,
    bool use24HourClock = false,
  }) async => const [];

  @override
  Future<bool> hasPermission() async => false;

  @override
  Future<List<DeviceCalendar>> listCalendars() async => const [];

  @override
  Future<bool> requestPermission() async => false;
}
