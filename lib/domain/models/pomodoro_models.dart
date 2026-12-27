import 'package:flutter/foundation.dart';

enum PomodoroMode {
  focus,
  shortBreak,
  longBreak;

  String labelForMinutes(int minutes) => switch (this) {
    PomodoroMode.focus => 'Focus ${minutes}m',
    PomodoroMode.shortBreak => 'Short ${minutes}m',
    PomodoroMode.longBreak => 'Long ${minutes}m',
  };
}

enum PomodoroFocusTargetType { todo, routine, workout }

@immutable
class PomodoroState {
  const PomodoroState({
    this.mode = PomodoroMode.focus,
    this.focusMinutes = 25,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.remainingSeconds = 25 * 60,
    this.isRunning = false,
    this.hasCompletedSession = false,
    this.sessionIndex = 1,
    this.totalSessions = 4,
    this.dndEnabled = false,
    this.chimeEnabled = true,
    this.linkedTaskId,
    this.linkedTaskTitle = 'Free Focus',
    this.linkedTaskSubtitle = 'Tap to pick a routine or to-do',
    this.linkedTaskBadge = '0/4',
    this.linkedTaskType = PomodoroFocusTargetType.todo,
    this.targetEndTime,
  });

  final PomodoroMode mode;
  final int focusMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final int remainingSeconds;
  final bool isRunning;
  final bool hasCompletedSession;
  final int sessionIndex;
  final int totalSessions;
  final bool dndEnabled;
  final bool chimeEnabled;
  final String? linkedTaskId;
  final String linkedTaskTitle;
  final String linkedTaskSubtitle;
  final String linkedTaskBadge;
  final PomodoroFocusTargetType linkedTaskType;
  final DateTime? targetEndTime;

  int minutesForMode(PomodoroMode targetMode) => switch (targetMode) {
    PomodoroMode.focus => focusMinutes,
    PomodoroMode.shortBreak => shortBreakMinutes,
    PomodoroMode.longBreak => longBreakMinutes,
  };

  String labelForMode(PomodoroMode targetMode) =>
      targetMode.labelForMinutes(minutesForMode(targetMode));

  int get totalSeconds => minutesForMode(mode) * 60;

  String get timersSummary =>
      '${focusMinutes}m focus · ${shortBreakMinutes}m short · ${longBreakMinutes}m long';

  String get completedSessionsLabel => linkedTaskBadge;

  double get progress {
    if (totalSeconds <= 0) return 0;
    return (1 - remainingSeconds / totalSeconds).clamp(0.0, 1.0);
  }

  String get startButtonLabel {
    if (isRunning) return 'Pause';
    if (remainingSeconds > 0 && remainingSeconds < totalSeconds) {
      return 'Resume';
    }
    return mode == PomodoroMode.focus ? 'Start Focus' : 'Start Break';
  }

  String get stateText {
    if (hasCompletedSession) return 'Session complete';
    if (isRunning) return 'Focusing...';
    if (remainingSeconds == totalSeconds) {
      return mode == PomodoroMode.focus ? 'Ready to focus' : 'Ready for break';
    }
    return 'Paused';
  }

  PomodoroState copyWith({
    PomodoroMode? mode,
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? remainingSeconds,
    bool? isRunning,
    bool? hasCompletedSession,
    int? sessionIndex,
    int? totalSessions,
    bool? dndEnabled,
    bool? chimeEnabled,
    String? linkedTaskId,
    bool clearLinkedTaskId = false,
    String? linkedTaskTitle,
    String? linkedTaskSubtitle,
    String? linkedTaskBadge,
    PomodoroFocusTargetType? linkedTaskType,
    DateTime? targetEndTime,
    bool clearTargetEndTime = false,
  }) {
    return PomodoroState(
      mode: mode ?? this.mode,
      focusMinutes: focusMinutes ?? this.focusMinutes,
      shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
      longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isRunning: isRunning ?? this.isRunning,
      hasCompletedSession: hasCompletedSession ?? this.hasCompletedSession,
      sessionIndex: sessionIndex ?? this.sessionIndex,
      totalSessions: totalSessions ?? this.totalSessions,
      dndEnabled: dndEnabled ?? this.dndEnabled,
      chimeEnabled: chimeEnabled ?? this.chimeEnabled,
      linkedTaskId: clearLinkedTaskId
          ? null
          : (linkedTaskId ?? this.linkedTaskId),
      linkedTaskTitle: linkedTaskTitle ?? this.linkedTaskTitle,
      linkedTaskSubtitle: linkedTaskSubtitle ?? this.linkedTaskSubtitle,
      linkedTaskBadge: linkedTaskBadge ?? this.linkedTaskBadge,
      linkedTaskType: linkedTaskType ?? this.linkedTaskType,
      targetEndTime: clearTargetEndTime
          ? null
          : (targetEndTime ?? this.targetEndTime),
    );
  }
}

@immutable
class PomodoroSessionLog {
  const PomodoroSessionLog({
    required this.id,
    required this.mode,
    required this.durationSeconds,
    required this.completedAt,
    required this.linkedTaskTitle,
    required this.linkedTaskType,
  });

  final String id;
  final PomodoroMode mode;
  final int durationSeconds;
  final DateTime completedAt;
  final String linkedTaskTitle;
  final PomodoroFocusTargetType linkedTaskType;
}
