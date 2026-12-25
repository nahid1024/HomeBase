import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../domain/models/pomodoro_models.dart';

class PomodoroViewModel extends ChangeNotifier {
  PomodoroState _state = const PomodoroState();
  Timer? _timer;

  PomodoroState get state => _state;

  void selectMode(PomodoroMode mode) {
    _stopTicker();
    _state = _state.copyWith(
      mode: mode,
      remainingSeconds: _state.minutesForMode(mode) * 60,
      isRunning: false,
      hasCompletedSession: false,
    );
    notifyListeners();
  }

  void startTimer() {
    if (_state.isRunning) return;
    if (_state.remainingSeconds == 0) {
      _state = _state.copyWith(
        remainingSeconds: _state.totalSeconds,
        hasCompletedSession: false,
      );
    }

    _state = _state.copyWith(isRunning: true, hasCompletedSession: false);
    notifyListeners();
    _startTicker();
  }

  void pauseTimer() {
    if (!_state.isRunning) return;
    _stopTicker();
    _state = _state.copyWith(isRunning: false);
    notifyListeners();
  }

  void toggleStartPause() {
    if (_state.isRunning) {
      pauseTimer();
    } else {
      startTimer();
    }
  }

  void resetTimer() {
    _stopTicker();
    _state = _state.copyWith(
      remainingSeconds: _state.totalSeconds,
      isRunning: false,
      hasCompletedSession: false,
    );
    notifyListeners();
  }

  void restartCurrentSession() {
    final wasRunning = _state.isRunning;
    _stopTicker();
    _state = _state.copyWith(
      remainingSeconds: _state.totalSeconds,
      isRunning: wasRunning,
      hasCompletedSession: false,
    );
    notifyListeners();
    if (wasRunning) {
      _startTicker();
    }
  }

  void restartCycle({bool autoStart = false}) {
    _stopTicker();
    _state = _state.copyWith(
      mode: PomodoroMode.focus,
      sessionIndex: 1,
      remainingSeconds: _state.focusMinutes * 60,
      isRunning: false,
      hasCompletedSession: false,
    );
    notifyListeners();
    if (autoStart) {
      startTimer();
    }
  }

  void skipSession() {
    _stopTicker();
    final nextMode = switch (_state.mode) {
      PomodoroMode.focus =>
        _state.sessionIndex >= _state.totalSessions
            ? PomodoroMode.longBreak
            : PomodoroMode.shortBreak,
      PomodoroMode.shortBreak => PomodoroMode.focus,
      PomodoroMode.longBreak => PomodoroMode.focus,
    };
    final nextSessionIndex = _state.mode == PomodoroMode.focus
        ? _state.sessionIndex
        : (_state.sessionIndex % _state.totalSessions) + 1;

    _state = _state.copyWith(
      mode: nextMode,
      remainingSeconds: _state.minutesForMode(nextMode) * 60,
      isRunning: false,
      hasCompletedSession: false,
      sessionIndex: nextSessionIndex,
    );
    notifyListeners();
  }

  void updateTimerDurations({
    required int focusMinutes,
    required int shortBreakMinutes,
    required int longBreakMinutes,
  }) {
    _stopTicker();
    final fMins = focusMinutes.clamp(1, 120);
    final sMins = shortBreakMinutes.clamp(1, 60);
    final lMins = longBreakMinutes.clamp(1, 90);
    final nextRemaining = switch (_state.mode) {
      PomodoroMode.focus => fMins * 60,
      PomodoroMode.shortBreak => sMins * 60,
      PomodoroMode.longBreak => lMins * 60,
    };

    _state = _state.copyWith(
      focusMinutes: fMins,
      shortBreakMinutes: sMins,
      longBreakMinutes: lMins,
      remainingSeconds: nextRemaining,
      isRunning: false,
      hasCompletedSession: false,
    );
    notifyListeners();
  }

  ({
    PomodoroMode nextMode,
    int nextSessionIndex,
    String title,
    String body,
    String nextButtonLabel,
    String iconKey,
    bool isCycleComplete,
  })
  buildFinishSuggestion() {
    final fMins = _state.focusMinutes;
    final sMins = _state.shortBreakMinutes;
    final lMins = _state.longBreakMinutes;

    if (_state.mode == PomodoroMode.focus) {
      if (_state.sessionIndex >= _state.totalSessions) {
        return (
          nextMode: PomodoroMode.longBreak,
          nextSessionIndex: _state.totalSessions,
          title: '4 Sessions Complete!',
          body:
              'You finished session ${_state.sessionIndex} of ${_state.totalSessions}. Move on to a $lMins-minute long break?',
          nextButtonLabel: 'Long Break (${lMins}m)',
          iconKey: 'celebration',
          isCycleComplete: true,
        );
      }
      return (
        nextMode: PomodoroMode.shortBreak,
        nextSessionIndex: _state.sessionIndex,
        title: 'Focus Session Complete',
        body:
            'Session ${_state.sessionIndex} of ${_state.totalSessions} complete. Move on to a $sMins-minute break?',
        nextButtonLabel: 'Short Break (${sMins}m)',
        iconKey: 'coffee',
        isCycleComplete: false,
      );
    }

    if (_state.mode == PomodoroMode.longBreak) {
      return (
        nextMode: PomodoroMode.focus,
        nextSessionIndex: 1,
        title: 'Long Break Complete',
        body:
            'Recharged and ready. Start a fresh $fMins-minute focus cycle (Session 1 of ${_state.totalSessions})?',
        nextButtonLabel: 'Focus (${fMins}m)',
        iconKey: 'timer',
        isCycleComplete: true,
      );
    }

    final nextSession = _state.sessionIndex < _state.totalSessions
        ? _state.sessionIndex + 1
        : 1;
    return (
      nextMode: PomodoroMode.focus,
      nextSessionIndex: nextSession,
      title: 'Break Complete',
      body:
          'Ready to start Session $nextSession of ${_state.totalSessions} ($fMins-minute focus)?',
      nextButtonLabel: 'Focus (${fMins}m)',
      iconKey: 'timer',
      isCycleComplete: false,
    );
  }

  void applySessionTransition({
    required PomodoroMode mode,
    required int sessionIndex,
    required bool autoStart,
  }) {
    _stopTicker();
    _state = _state.copyWith(
      mode: mode,
      sessionIndex: sessionIndex,
      remainingSeconds: _state.minutesForMode(mode) * 60,
      isRunning: false,
      hasCompletedSession: false,
    );
    notifyListeners();
    if (autoStart) {
      startTimer();
    }
  }

  void setDnd(bool enabled) {
    if (_state.dndEnabled == enabled) return;
    _state = _state.copyWith(dndEnabled: enabled);
    notifyListeners();
  }

  void setChime(bool enabled) {
    if (_state.chimeEnabled == enabled) return;
    _state = _state.copyWith(chimeEnabled: enabled);
    notifyListeners();
  }

  void setFocusTarget({
    required String title,
    required String subtitle,
    required String badge,
    required PomodoroFocusTargetType type,
  }) {
    _state = _state.copyWith(
      linkedTaskTitle: title,
      linkedTaskSubtitle: subtitle,
      linkedTaskBadge: badge,
      linkedTaskType: type,
    );
    notifyListeners();
  }

  void setLinkedTask(String title) {
    setFocusTarget(
      title: title,
      subtitle: 'MyDay To-Do',
      badge: '0/1',
      type: PomodoroFocusTargetType.todo,
    );
  }

  void reset() {
    _stopTicker();
    _state = const PomodoroState();
    notifyListeners();
  }

  void _startTicker() {
    _stopTicker();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_state.remainingSeconds > 1) {
        _state = _state.copyWith(remainingSeconds: _state.remainingSeconds - 1);
        notifyListeners();
      } else {
        _stopTicker();
        _state = _state.copyWith(
          remainingSeconds: 0,
          isRunning: false,
          hasCompletedSession: true,
        );
        notifyListeners();
      }
    });
  }

  void _stopTicker() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stopTicker();
    super.dispose();
  }
}
