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
      remainingSeconds: mode.totalSeconds,
      isRunning: false,
      hasCompletedSession: false,
    );
    notifyListeners();
  }

  void toggleStartPause() {
    if (_state.isRunning) {
      _stopTicker();
      _state = _state.copyWith(isRunning: false);
      notifyListeners();
      return;
    }

    if (_state.remainingSeconds == 0) {
      _state = _state.copyWith(
        remainingSeconds: _state.totalSeconds,
        hasCompletedSession: false,
      );
    }

    _state = _state.copyWith(isRunning: true, hasCompletedSession: false);
    notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_state.remainingSeconds > 1) {
        _state = _state.copyWith(
          remainingSeconds: _state.remainingSeconds - 1,
        );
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

  void resetTimer() {
    _stopTicker();
    _state = _state.copyWith(
      remainingSeconds: _state.totalSeconds,
      isRunning: false,
      hasCompletedSession: false,
    );
    notifyListeners();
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
      remainingSeconds: nextMode.totalSeconds,
      isRunning: false,
      hasCompletedSession: false,
      sessionIndex: nextSessionIndex,
    );
    notifyListeners();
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

  void setLinkedTask(String title) {
    _state = _state.copyWith(linkedTaskTitle: title);
    notifyListeners();
  }

  void reset() {
    _stopTicker();
    _state = const PomodoroState();
    notifyListeners();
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
