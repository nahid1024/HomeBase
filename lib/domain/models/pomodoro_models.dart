import 'package:flutter/foundation.dart';

enum PomodoroMode {
  focus(label: 'Focus 25m', minutes: 25),
  shortBreak(label: 'Short 5m', minutes: 5),
  longBreak(label: 'Long 15m', minutes: 15);

  const PomodoroMode({required this.label, required this.minutes});

  final String label;
  final int minutes;

  int get totalSeconds => minutes * 60;
}

@immutable
class PomodoroState {
  const PomodoroState({
    this.mode = PomodoroMode.focus,
    this.remainingSeconds = 25 * 60,
    this.isRunning = false,
    this.hasCompletedSession = false,
    this.sessionIndex = 1,
    this.totalSessions = 4,
    this.dndEnabled = true,
    this.chimeEnabled = true,
    this.linkedTaskTitle = 'Finalize Flutter Drift schema',
    this.completedSessionsLabel = '2/4',
  });

  final PomodoroMode mode;
  final int remainingSeconds;
  final bool isRunning;
  final bool hasCompletedSession;
  final int sessionIndex;
  final int totalSessions;
  final bool dndEnabled;
  final bool chimeEnabled;
  final String linkedTaskTitle;
  final String completedSessionsLabel;

  int get totalSeconds => mode.totalSeconds;

  double get progress {
    if (totalSeconds <= 0) return 0;
    return (1 - remainingSeconds / totalSeconds).clamp(0.0, 1.0);
  }

  String get stateText {
    if (hasCompletedSession) return 'Session complete';
    if (isRunning) return 'Focusing...';
    if (remainingSeconds == totalSeconds) return 'Ready to focus';
    return 'Paused';
  }

  PomodoroState copyWith({
    PomodoroMode? mode,
    int? remainingSeconds,
    bool? isRunning,
    bool? hasCompletedSession,
    int? sessionIndex,
    int? totalSessions,
    bool? dndEnabled,
    bool? chimeEnabled,
    String? linkedTaskTitle,
    String? completedSessionsLabel,
  }) {
    return PomodoroState(
      mode: mode ?? this.mode,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isRunning: isRunning ?? this.isRunning,
      hasCompletedSession: hasCompletedSession ?? this.hasCompletedSession,
      sessionIndex: sessionIndex ?? this.sessionIndex,
      totalSessions: totalSessions ?? this.totalSessions,
      dndEnabled: dndEnabled ?? this.dndEnabled,
      chimeEnabled: chimeEnabled ?? this.chimeEnabled,
      linkedTaskTitle: linkedTaskTitle ?? this.linkedTaskTitle,
      completedSessionsLabel:
          completedSessionsLabel ?? this.completedSessionsLabel,
    );
  }
}
