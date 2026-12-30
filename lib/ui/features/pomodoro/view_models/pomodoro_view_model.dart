import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import '../../../../data/repositories/pomodoro_repository.dart';
import '../../../../data/services/platform_services.dart';
import '../../../../domain/models/pomodoro_models.dart';

class PomodoroViewModel extends ChangeNotifier {
  PomodoroViewModel({
    this._repository,
    NotificationService? notificationService,
    DndService? dndService,
    ChimeService? chimeService,
    this._chimeSoundUriProvider,
    DateTime Function()? nowProvider,
  }) : _notifications = notificationService ?? NoopNotificationService(),
       _dnd = dndService ?? const NoopDndService(),
       _chime = chimeService ?? const NoopChimeService(),
       _now = nowProvider ?? clock.now;

  final PomodoroRepository? _repository;
  final NotificationService _notifications;
  final DndService _dnd;
  final ChimeService _chime;
  final String? Function()? _chimeSoundUriProvider;
  final DateTime Function() _now;
  Future<void> _pendingWrite = Future<void>.value();

  PomodoroState _state = const PomodoroState();
  int _sessionsCompletedToday = 0;
  Timer? _timer;
  bool _focusDndApplied = false;

  PomodoroState get state => _state;
  int get sessionsCompletedToday => _sessionsCompletedToday;

  Future<void> init({bool? initialAutoDnd}) async {
    final repo = _repository;
    if (repo == null) return;

    final loaded = repo.loadState(fallbackDnd: initialAutoDnd);
    _sessionsCompletedToday = await repo.countFocusSessionsToday(_now());
    _stopTicker();

    if (loaded.isRunning) {
      final rawRemaining = loaded.targetEndTime != null
          ? loaded.targetEndTime!.difference(_now()).inSeconds
          : loaded.remainingSeconds;
      final fallbackRemaining = loaded.remainingSeconds > 0
          ? loaded.remainingSeconds
          : loaded.totalSeconds;
      final pausedRemaining = rawRemaining > 0
          ? rawRemaining.clamp(1, loaded.totalSeconds)
          : fallbackRemaining.clamp(1, loaded.totalSeconds);
      _state = loaded.copyWith(
        remainingSeconds: pausedRemaining,
        isRunning: false,
        clearTargetEndTime: true,
      );
      _focusDndApplied = false;
      await repo.saveState(_state, markSynced: true);
      await _notifications.cancelPomodoroNotifications();
      await _dnd.restorePreviousDnd();
      notifyListeners();
      return;
    }

    _state = loaded;
    notifyListeners();
  }

  Future<void> reload({bool? initialAutoDnd}) async {
    final repo = _repository;
    if (repo == null) return;

    final prev = _state;
    final wasRunning = prev.isRunning;
    final loaded = repo.loadState(fallbackDnd: initialAutoDnd);
    _sessionsCompletedToday = await repo.countFocusSessionsToday(_now());

    if (loaded.isRunning && loaded.targetEndTime != null) {
      final remaining = loaded.targetEndTime!.difference(_now()).inSeconds;
      if (remaining <= 0) {
        _stopTicker();
        _state = loaded;
        await _completeActiveSession(persistImmediately: true);
        return;
      }

      final runningSessionChanged =
          !wasRunning ||
          prev.targetEndTime?.millisecondsSinceEpoch !=
              loaded.targetEndTime?.millisecondsSinceEpoch ||
          prev.mode != loaded.mode ||
          prev.linkedTaskTitle != loaded.linkedTaskTitle ||
          prev.sessionIndex != loaded.sessionIndex ||
          prev.chimeEnabled != loaded.chimeEnabled;

      _state = loaded.copyWith(remainingSeconds: remaining);
      _persistState(markSynced: false);
      if (_timer == null || runningSessionChanged) {
        _startTicker();
      }
      if (runningSessionChanged) {
        _syncRunningNotificationsAndDnd();
      }
      notifyListeners();
      return;
    }

    _stopTicker();
    _state = loaded;
    if (wasRunning) {
      _stopNotificationsAndDnd();
    }
    notifyListeners();
  }

  void syncFromClock() {
    if (!_state.isRunning || _state.targetEndTime == null) return;
    final remaining = _state.targetEndTime!.difference(_now()).inSeconds;
    if (remaining <= 0) {
      unawaited(_completeActiveSession());
      return;
    }
    if (remaining != _state.remainingSeconds) {
      _state = _state.copyWith(remainingSeconds: remaining);
      notifyListeners();
    }
    if (_shouldApplyDnd(_state) && !_focusDndApplied) {
      _enqueue(() async {
        if (!_state.isRunning || !_shouldApplyDnd(_state) || _focusDndApplied) {
          return;
        }
        final enabled = await _dnd.enableFocusDnd();
        if (enabled) {
          _focusDndApplied = true;
        }
      });
    }
  }

  bool _shouldApplyDnd(PomodoroState s) {
    if (!s.dndEnabled) return false;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      return true;
    }
    return s.mode == PomodoroMode.focus;
  }

  Future<void> flush() => _pendingWrite;

  void _enqueue(Future<void> Function() task) {
    _pendingWrite = _pendingWrite.then((_) => task()).catchError((_) {});
  }

  void _persistState({bool markSynced = true}) {
    final repo = _repository;
    if (repo == null) return;
    final snapshot = _state;
    _enqueue(() => repo.saveState(snapshot, markSynced: markSynced));
  }

  void _syncRunningNotificationsAndDnd() {
    final stateSnapshot = _state;
    final targetEnd = stateSnapshot.targetEndTime;
    if (!stateSnapshot.isRunning || targetEnd == null) return;

    final suggestion = buildFinishSuggestion();
    final ongoingTitle = switch (stateSnapshot.mode) {
      PomodoroMode.focus => 'Focusing · ${stateSnapshot.linkedTaskTitle}',
      PomodoroMode.shortBreak => 'Short Break',
      PomodoroMode.longBreak => 'Long Break',
    };
    final ongoingSubtitle =
        'Session ${stateSnapshot.sessionIndex} of ${stateSnapshot.totalSessions}';
    final shouldDnd = _shouldApplyDnd(stateSnapshot);

    _enqueue(() async {
      if (!await _notifications.hasPermission()) {
        await _notifications.requestPermission();
      }
      await _notifications.startPomodoroNotifications(
        ongoingTitle: ongoingTitle,
        ongoingSubtitle: ongoingSubtitle,
        completeTitle: suggestion.title,
        completeBody: suggestion.body,
        targetEndTime: targetEnd,
        chimeEnabled: stateSnapshot.chimeEnabled,
        chimeSoundUri: _chimeSoundUriProvider?.call(),
        restoreDnd: shouldDnd,
      );
      if (shouldDnd) {
        final enabled = await _dnd.enableFocusDnd();
        if (enabled) {
          _focusDndApplied = true;
        }
      } else {
        _focusDndApplied = false;
        await _dnd.restorePreviousDnd();
      }
    });
  }

  void _stopNotificationsAndDnd() {
    _enqueue(() async {
      _focusDndApplied = false;
      await _notifications.cancelPomodoroNotifications();
      await _dnd.restorePreviousDnd();
    });
  }

  void selectMode(PomodoroMode mode) {
    _stopTicker();
    _state = _state.copyWith(
      mode: mode,
      remainingSeconds: _state.minutesForMode(mode) * 60,
      isRunning: false,
      hasCompletedSession: false,
      clearTargetEndTime: true,
    );
    _persistState();
    _stopNotificationsAndDnd();
    notifyListeners();
  }

  void startTimer() {
    if (_state.isRunning) return;
    var nextRemaining = _state.remainingSeconds;
    if (nextRemaining <= 0) {
      nextRemaining = _state.totalSeconds;
    }

    _state = _state.copyWith(
      remainingSeconds: nextRemaining,
      isRunning: true,
      hasCompletedSession: false,
      targetEndTime: _now().add(Duration(seconds: nextRemaining)),
    );
    _persistState();
    _syncRunningNotificationsAndDnd();
    notifyListeners();
    _startTicker();
  }

  void pauseTimer() {
    if (!_state.isRunning) return;
    _stopTicker();
    final remaining = _state.targetEndTime != null
        ? _state.targetEndTime!.difference(_now()).inSeconds.clamp(
            0,
            _state.totalSeconds,
          )
        : _state.remainingSeconds;
    _state = _state.copyWith(
      remainingSeconds: remaining,
      isRunning: false,
      clearTargetEndTime: true,
    );
    _persistState();
    _stopNotificationsAndDnd();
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
      clearTargetEndTime: true,
    );
    _persistState();
    _stopNotificationsAndDnd();
    notifyListeners();
  }

  void restartCurrentSession() {
    final wasRunning = _state.isRunning;
    _stopTicker();
    final total = _state.totalSeconds;
    _state = _state.copyWith(
      remainingSeconds: total,
      isRunning: wasRunning,
      hasCompletedSession: false,
      targetEndTime: wasRunning ? _now().add(Duration(seconds: total)) : null,
      clearTargetEndTime: !wasRunning,
    );
    _persistState();
    if (wasRunning) {
      _syncRunningNotificationsAndDnd();
    } else {
      _stopNotificationsAndDnd();
    }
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
      clearTargetEndTime: true,
    );
    _persistState();
    if (!autoStart) {
      _stopNotificationsAndDnd();
    }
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
      clearTargetEndTime: true,
    );
    _persistState();
    _stopNotificationsAndDnd();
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
      clearTargetEndTime: true,
    );
    _persistState();
    _stopNotificationsAndDnd();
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
      clearTargetEndTime: true,
    );
    _persistState();
    if (!autoStart) {
      _stopNotificationsAndDnd();
    }
    notifyListeners();
    if (autoStart) {
      startTimer();
    }
  }

  void setDnd(bool enabled) {
    if (_state.dndEnabled == enabled) return;
    _state = _state.copyWith(dndEnabled: enabled);
    _persistState();
    if (_state.isRunning) {
      _syncRunningNotificationsAndDnd();
    }
    notifyListeners();
  }

  void setChime(bool enabled) {
    if (_state.chimeEnabled == enabled) return;
    _state = _state.copyWith(chimeEnabled: enabled);
    _persistState();
    if (_state.isRunning) {
      _syncRunningNotificationsAndDnd();
    }
    notifyListeners();
  }

  void setFocusTarget({
    String? id,
    required String title,
    required String subtitle,
    required String badge,
    required PomodoroFocusTargetType type,
  }) {
    _state = _state.copyWith(
      linkedTaskId: id,
      clearLinkedTaskId: id == null,
      linkedTaskTitle: title,
      linkedTaskSubtitle: subtitle,
      linkedTaskBadge: badge,
      linkedTaskType: type,
    );
    _persistState();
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

  Future<void> reset() async {
    _stopTicker();
    _state = const PomodoroState();
    _sessionsCompletedToday = 0;
    _focusDndApplied = false;
    await _notifications.cancelPomodoroNotifications();
    await _dnd.restorePreviousDnd();
    if (_repository != null) {
      await flush();
      await _repository.clearPrefs();
      await reload();
    } else {
      notifyListeners();
    }
  }

  Future<void> _completeActiveSession({bool persistImmediately = false}) async {
    _stopTicker();
    final completedMode = _state.mode;
    final duration = _state.totalSeconds;
    final now = _now();
    final logId = _state.targetEndTime != null
        ? 'pomo-end-${_state.targetEndTime!.toUtc().millisecondsSinceEpoch}-${completedMode.name}'
        : 'pomo-${now.microsecondsSinceEpoch}';
    final log = PomodoroSessionLog(
      id: logId,
      mode: completedMode,
      durationSeconds: duration,
      completedAt: now,
      linkedTaskTitle: _state.linkedTaskTitle,
      linkedTaskType: _state.linkedTaskType,
    );

    if (completedMode == PomodoroMode.focus) {
      _sessionsCompletedToday += 1;
    }

    final shouldPlayChime = !persistImmediately && _state.chimeEnabled;

    _state = _state.copyWith(
      remainingSeconds: 0,
      isRunning: false,
      hasCompletedSession: true,
      clearTargetEndTime: true,
    );

    if (persistImmediately) {
      _focusDndApplied = false;
      await _notifications.cancelPomodoroNotifications();
      await _dnd.restorePreviousDnd();
      if (_repository != null) {
        await _repository.recordSession(log);
        await _repository.saveState(_state);
      }
    } else {
      final stateSnapshot = _state;
      _enqueue(() async {
        _focusDndApplied = false;
        await _notifications.cancelPomodoroNotifications();
        await _dnd.restorePreviousDnd();
        if (shouldPlayChime) {
          await _chime.playChime(soundUri: _chimeSoundUriProvider?.call());
        }
        if (_repository != null) {
          await _repository.recordSession(log);
          await _repository.saveState(stateSnapshot);
        }
      });
    }
    notifyListeners();
  }

  void _startTicker() {
    _stopTicker();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final endTime = _state.targetEndTime;
      final remaining = endTime != null
          ? endTime.difference(_now()).inSeconds
          : (_state.remainingSeconds - 1);
      if (remaining > 0) {
        _state = _state.copyWith(remainingSeconds: remaining);
        notifyListeners();
      } else {
        unawaited(_completeActiveSession());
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
