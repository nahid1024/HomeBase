import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import '../../../../data/repositories/workout_repository.dart';
import '../../../../data/services/platform_services.dart';
import '../../../../domain/models/workout_models.dart';

class WorkoutViewModel extends ChangeNotifier {
  WorkoutViewModel({
    this._repository,
    ChimeService? chimeService,
    this._chimeSoundUriProvider,
    DateTime Function()? nowProvider,
  }) : _chime = chimeService ?? const NoopChimeService(),
       _now = nowProvider ?? clock.now {
    _lastRolloverDay = _dayKey(_now());
  }

  final WorkoutRepository? _repository;
  final ChimeService _chime;
  final String? Function()? _chimeSoundUriProvider;
  final DateTime Function() _now;
  Future<void> _pendingWrite = Future<void>.value();
  bool _chimeEnabled = true;

  List<WorkoutRoutine> _workouts = const [];
  List<CompletedWorkoutLog> _allLogs = const [];
  List<CompletedWorkoutLog> _completedToday = const [];
  int _completedThisWeek = 0;
  int _streakDays = 0;
  late String _lastRolloverDay;

  WorkoutRoutine? _activeSplit;
  WorkoutExercise? _activeExercise;
  int _timerSeconds = 0;
  bool _isCountdown = false;
  int _countdownStartSeconds = 0;
  bool _isTimerRunning = false;
  DateTime? _countdownEndTime;
  Timer? _timer;

  List<WorkoutRoutine> get workouts => List.unmodifiable(_workouts);
  List<CompletedWorkoutLog> get completedToday =>
      List.unmodifiable(_completedToday);
  int get completedThisWeek => _completedThisWeek;
  int get weeklyTotalWorkouts {
    final scheduled = _workouts.fold<int>(
      0,
      (sum, split) =>
          sum + (split.scheduledWeekdays.length * split.exercises.length),
    );
    if (scheduled > 0) return scheduled;
    return _workouts.fold<int>(0, (sum, split) => sum + split.exercises.length);
  }

  int get streakDays => _streakDays;

  WorkoutRoutine? get todayWorkout {
    for (final w in _workouts) {
      if (w.isToday) return w;
    }
    return _workouts.isNotEmpty ? _workouts.first : null;
  }

  WorkoutRoutine? get activeSplit => _activeSplit;
  WorkoutExercise? get activeExercise => _activeExercise;
  int get timerSeconds => _timerSeconds;
  int get countdownStartSeconds => _countdownStartSeconds;
  bool get isCountdown => _isCountdown;
  bool get isTimerRunning => _isTimerRunning;
  bool get isCountdownFinished => _isCountdown && _timerSeconds == 0;
  bool get chimeEnabled => _chimeEnabled;

  void setChimeEnabled(bool enabled) {
    if (_chimeEnabled == enabled) return;
    _chimeEnabled = enabled;
    notifyListeners();
  }

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  Future<void> init() async {
    await reload();
  }

  Future<void> reload() async {
    final repo = _repository;
    if (repo == null) return;
    final now = _now();
    final snapshot = await repo.loadSnapshot(now: now);
    _workouts = snapshot.splits;
    _completedToday = snapshot.completedToday;
    _completedThisWeek = snapshot.completedThisWeek;
    _streakDays = snapshot.streakDays;
    _lastRolloverDay = _dayKey(now);
    notifyListeners();
  }

  Future<void> checkDayRollover() async {
    final now = _now();
    final todayKey = _dayKey(now);
    if (_lastRolloverDay == todayKey) return;
    _lastRolloverDay = todayKey;

    if (_repository != null) {
      await reload();
    } else {
      _recomputeInMemoryStats();
      notifyListeners();
    }
  }

  void syncFromClock() {
    if (!_isCountdown || !_isTimerRunning || _countdownEndTime == null) return;
    final remaining = _countdownEndTime!.difference(_now()).inSeconds;
    if (remaining <= 0) {
      _timerSeconds = 0;
      _isTimerRunning = false;
      _countdownEndTime = null;
      _stopTicker();
      if (_chimeEnabled) {
        unawaited(_chime.playChime(soundUri: _chimeSoundUriProvider?.call()));
      }
      notifyListeners();
      return;
    }
    if (remaining != _timerSeconds) {
      _timerSeconds = remaining;
      notifyListeners();
    }
  }

  Future<void> flush() => _pendingWrite;

  void _enqueue(Future<void> Function() task) {
    if (_repository == null) return;
    _pendingWrite = _pendingWrite.then((_) => task()).catchError((_) {});
  }

  void _recomputeInMemoryStats() {
    final stats = WorkoutRepository.computeStats(_allLogs, _now());
    _completedToday = stats.completedToday;
    _completedThisWeek = stats.completedThisWeek;
    _streakDays = stats.streakDays;
  }

  static int? parseDurationSeconds(String target, WorkoutTargetType mode) {
    final text = target.trim().toLowerCase();
    if (text.isEmpty) {
      return mode == WorkoutTargetType.duration ? 45 : null;
    }

    final colonMatch = RegExp(r'(\d+)\s*:\s*(\d{1,2})').firstMatch(text);
    if (colonMatch != null) {
      final mins = int.parse(colonMatch.group(1)!);
      final secs = int.parse(colonMatch.group(2)!);
      return mins * 60 + secs;
    }

    var total = 0;
    var matchedUnit = false;

    final hrMatch = RegExp(
      r'(\d+)\s*(?:h|hr|hrs|hour|hours)\b',
    ).firstMatch(text);
    if (hrMatch != null) {
      total += int.parse(hrMatch.group(1)!) * 3600;
      matchedUnit = true;
    }

    final minMatch = RegExp(
      r'(\d+)\s*(?:m|min|mins|minute|minutes)\b',
    ).firstMatch(text);
    if (minMatch != null) {
      total += int.parse(minMatch.group(1)!) * 60;
      matchedUnit = true;
    }

    final secMatch = RegExp(
      r'(\d+)\s*(?:s|sec|secs|second|seconds)\b',
    ).firstMatch(text);
    if (secMatch != null) {
      total += int.parse(secMatch.group(1)!);
      matchedUnit = true;
    }

    if (matchedUnit && total > 0) return total;

    if (mode == WorkoutTargetType.duration) {
      final numMatch = RegExp(r'(\d+)').firstMatch(text);
      return numMatch != null ? int.parse(numMatch.group(1)!) : 45;
    }
    return null;
  }

  static ({int sets, int? reps}) parseSetsAndReps(String target) {
    final match = RegExp(r'(\d+)\s*[×xX]\s*(\d+)').firstMatch(target);
    if (match != null) {
      final sets = int.parse(match.group(1)!).clamp(1, 12);
      final reps = int.parse(match.group(2)!);
      return (sets: sets, reps: reps);
    }
    return (sets: 3, reps: 10);
  }

  void addExerciseToSplit({
    required String? splitId,
    String? newSplitName,
    List<int> scheduledWeekdays = const <int>[],
    required String exerciseName,
    required WorkoutTargetType targetType,
    required String targetLabel,
  }) {
    final cleanExercise = exerciseName.trim();
    if (cleanExercise.isEmpty) return;

    final resolvedTarget = targetLabel.trim().isEmpty
        ? (targetType == WorkoutTargetType.duration
              ? '45s holds'
              : '3 × 12 reps')
        : targetLabel.trim();

    final exercise = WorkoutExercise(
      id: 'ex-${DateTime.now().microsecondsSinceEpoch}',
      name: cleanExercise,
      target: resolvedTarget,
      targetType: targetType,
    );

    final cleanDays =
        scheduledWeekdays.where((d) => d >= 1 && d <= 7).toSet().toList()
          ..sort();

    if (splitId == null) {
      final cleanSplit = (newSplitName ?? '').trim();
      if (cleanSplit.isEmpty) return;

      final existingIdx = _workouts.indexWhere(
        (w) => w.name.toLowerCase() == cleanSplit.toLowerCase(),
      );
      if (existingIdx != -1) {
        final target = _workouts[existingIdx];
        final updatedSplit = target.copyWith(
          exercises: [...target.exercises, exercise],
          scheduledWeekdays:
              target.scheduledWeekdays.isEmpty && cleanDays.isNotEmpty
              ? cleanDays
              : null,
        );
        final next = [..._workouts];
        next[existingIdx] = updatedSplit;
        _workouts = next;
        _enqueue(
          () => _repository!.upsertSplit(updatedSplit, sortOrder: existingIdx),
        );
        notifyListeners();
        return;
      }

      final slug = cleanSplit
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');
      final resolvedId = slug.isEmpty
          ? 'split-${DateTime.now().microsecondsSinceEpoch}'
          : slug;

      final created = WorkoutRoutine(
        id: resolvedId,
        name: cleanSplit,
        durationMinutes: 0,
        scheduledWeekdays: cleanDays,
        exercises: [exercise],
      );
      _workouts = [created, ..._workouts];
      final snapshotSplits = _workouts;
      _enqueue(() async {
        for (int i = 0; i < snapshotSplits.length; i++) {
          await _repository!.upsertSplit(snapshotSplits[i], sortOrder: i);
        }
      });
      notifyListeners();
      return;
    }

    final idx = _workouts.indexWhere((w) => w.id == splitId);
    if (idx == -1) return;
    final split = _workouts[idx];
    final updatedSplit = split.copyWith(
      exercises: [...split.exercises, exercise],
    );
    final next = [..._workouts];
    next[idx] = updatedSplit;
    _workouts = next;
    _enqueue(() => _repository!.upsertSplit(updatedSplit, sortOrder: idx));
    notifyListeners();
  }

  void updateSplit({
    required String splitId,
    required String name,
    required List<int> scheduledWeekdays,
    required List<WorkoutExercise> exercises,
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    final idx = _workouts.indexWhere((w) => w.id == splitId);
    if (idx == -1) return;

    final cleanDays =
        scheduledWeekdays.where((d) => d >= 1 && d <= 7).toSet().toList()
          ..sort();

    final updatedSplit = _workouts[idx].copyWith(
      name: cleanName,
      scheduledWeekdays: cleanDays,
      exercises: List<WorkoutExercise>.from(exercises),
    );
    final next = [..._workouts];
    next[idx] = updatedSplit;
    _workouts = next;
    _enqueue(() => _repository!.upsertSplit(updatedSplit, sortOrder: idx));
    notifyListeners();
  }

  void deleteSplit(String splitId) {
    final next = _workouts.where((w) => w.id != splitId).toList();
    if (next.length == _workouts.length) return;
    _workouts = next;
    _enqueue(() => _repository!.deleteSplit(splitId));
    notifyListeners();
  }

  void updateExercise({
    required String splitId,
    required int exerciseIndex,
    required WorkoutExercise updated,
  }) {
    final cleanName = updated.name.trim();
    if (cleanName.isEmpty) return;
    final idx = _workouts.indexWhere((w) => w.id == splitId);
    if (idx == -1) return;
    final split = _workouts[idx];
    if (exerciseIndex < 0 || exerciseIndex >= split.exercises.length) return;

    final nextExercises = [...split.exercises];
    nextExercises[exerciseIndex] = updated.copyWith(name: cleanName);
    final updatedSplit = split.copyWith(exercises: nextExercises);
    final nextWorkouts = [..._workouts];
    nextWorkouts[idx] = updatedSplit;
    _workouts = nextWorkouts;
    _enqueue(() => _repository!.upsertSplit(updatedSplit, sortOrder: idx));
    notifyListeners();
  }

  void deleteExercise({required String splitId, required int exerciseIndex}) {
    final idx = _workouts.indexWhere((w) => w.id == splitId);
    if (idx == -1) return;
    final split = _workouts[idx];
    if (exerciseIndex < 0 || exerciseIndex >= split.exercises.length) return;

    final nextExercises = [...split.exercises]..removeAt(exerciseIndex);
    final updatedSplit = split.copyWith(exercises: nextExercises);
    final nextWorkouts = [..._workouts];
    nextWorkouts[idx] = updatedSplit;
    _workouts = nextWorkouts;
    _enqueue(() => _repository!.upsertSplit(updatedSplit, sortOrder: idx));
    notifyListeners();
  }

  void startExercise({
    required WorkoutRoutine split,
    required WorkoutExercise exercise,
  }) {
    _stopTicker();
    _activeSplit = split;
    _activeExercise = exercise;

    final durationSec = parseDurationSeconds(
      exercise.target,
      exercise.targetType,
    );
    if (durationSec != null && durationSec > 0) {
      _isCountdown = true;
      _countdownStartSeconds = durationSec;
      _timerSeconds = durationSec;
      _isTimerRunning = true;
      _countdownEndTime = _now().add(Duration(seconds: durationSec));
      notifyListeners();
      _startTicker();
    } else {
      _isCountdown = false;
      _countdownStartSeconds = 0;
      _timerSeconds = 0;
      _isTimerRunning = false;
      _countdownEndTime = null;
      notifyListeners();
    }
  }

  void togglePauseOrRestart() {
    if (_activeExercise == null) return;
    if (isCountdownFinished) {
      _timerSeconds = _countdownStartSeconds;
      _isTimerRunning = true;
      _countdownEndTime = _now().add(Duration(seconds: _countdownStartSeconds));
      notifyListeners();
      _startTicker();
      return;
    }

    _isTimerRunning = !_isTimerRunning;
    if (_isTimerRunning) {
      if (_isCountdown) {
        _countdownEndTime = _now().add(Duration(seconds: _timerSeconds));
      }
      _startTicker();
    } else {
      if (_isCountdown && _countdownEndTime != null) {
        _timerSeconds = _countdownEndTime!
            .difference(_now())
            .inSeconds
            .clamp(0, _countdownStartSeconds);
      }
      _countdownEndTime = null;
      _stopTicker();
    }
    notifyListeners();
  }

  void finishWorkout({
    int? completedSets,
    int? totalSets,
    int? totalReps,
    List<({int reps, bool done})>? setLogs,
  }) {
    _stopTicker();
    final split = _activeSplit;
    final exercise = _activeExercise;
    if (split != null && exercise != null) {
      final durationSpent = _isCountdown
          ? (_countdownStartSeconds - _timerSeconds).clamp(
              0,
              _countdownStartSeconds,
            )
          : 0;
      final now = _now();
      final log = CompletedWorkoutLog(
        id: 'done-${now.microsecondsSinceEpoch}',
        splitId: split.id,
        splitName: split.name,
        exerciseName: exercise.name,
        target: exercise.target,
        elapsedSeconds: durationSpent,
        completedAt: now,
        completedSets: completedSets,
        totalSets: totalSets,
        totalReps: totalReps,
        setLogs: setLogs != null ? List.unmodifiable(setLogs) : null,
      );

      if (_repository != null) {
        _completedToday = [log, ..._completedToday];
        _completedThisWeek += 1;
        if (_streakDays == 0) {
          _streakDays = 1;
        }
        _enqueue(() async {
          await _repository.insertCompletedLog(log);
          final refreshed = await _repository.loadSnapshot(now: _now());
          _completedToday = refreshed.completedToday;
          _completedThisWeek = refreshed.completedThisWeek;
          _streakDays = refreshed.streakDays;
          notifyListeners();
        });
      } else {
        _allLogs = [log, ..._allLogs];
        _recomputeInMemoryStats();
      }
    }
    _clearActiveSession();
    notifyListeners();
  }

  void updateCompletedWorkout({
    required String logId,
    int? elapsedSeconds,
    int? completedSets,
    int? totalSets,
    int? totalReps,
    List<({int reps, bool done})>? setLogs,
  }) {
    final idx = _completedToday.indexWhere((e) => e.id == logId);
    if (idx == -1) return;

    final updated = _completedToday[idx].copyWith(
      elapsedSeconds: elapsedSeconds,
      completedSets: completedSets,
      totalSets: totalSets,
      totalReps: totalReps,
      setLogs: setLogs != null ? List.unmodifiable(setLogs) : null,
    );
    final next = [..._completedToday];
    next[idx] = updated;
    _completedToday = next;

    if (_repository != null) {
      _enqueue(() => _repository.updateCompletedLog(updated));
    } else {
      final allIdx = _allLogs.indexWhere((e) => e.id == logId);
      if (allIdx != -1) {
        final nextAll = [..._allLogs];
        nextAll[allIdx] = updated;
        _allLogs = nextAll;
      }
      _recomputeInMemoryStats();
    }
    notifyListeners();
  }

  void deleteCompletedWorkout(String logId) {
    final next = _completedToday.where((e) => e.id != logId).toList();
    if (next.length == _completedToday.length) return;
    _completedToday = next;
    _completedThisWeek = (_completedThisWeek - 1).clamp(0, 9999);

    if (_repository != null) {
      _enqueue(() async {
        await _repository.deleteCompletedLog(logId);
        final refreshed = await _repository.loadSnapshot(now: _now());
        _completedToday = refreshed.completedToday;
        _completedThisWeek = refreshed.completedThisWeek;
        _streakDays = refreshed.streakDays;
        notifyListeners();
      });
    } else {
      _allLogs = _allLogs.where((e) => e.id != logId).toList();
      _recomputeInMemoryStats();
    }
    notifyListeners();
  }

  void dismissWorkout() {
    _stopTicker();
    _clearActiveSession();
    notifyListeners();
  }

  Future<void> reset() async {
    _stopTicker();
    _workouts = const [];
    _allLogs = const [];
    _completedToday = const [];
    _completedThisWeek = 0;
    _streakDays = 0;
    _lastRolloverDay = _dayKey(_now());
    _clearActiveSession();
    if (_repository != null) {
      await flush();
      await reload();
    } else {
      notifyListeners();
    }
  }

  void _clearActiveSession() {
    _activeSplit = null;
    _activeExercise = null;
    _timerSeconds = 0;
    _isCountdown = false;
    _countdownStartSeconds = 0;
    _isTimerRunning = false;
    _countdownEndTime = null;
  }

  void _startTicker() {
    _stopTicker();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isTimerRunning) return;
      if (_isCountdown) {
        final remaining = _countdownEndTime != null
            ? _countdownEndTime!.difference(_now()).inSeconds
            : (_timerSeconds - 1);
        if (remaining > 0) {
          _timerSeconds = remaining;
          notifyListeners();
        } else {
          _timerSeconds = 0;
          _isTimerRunning = false;
          _countdownEndTime = null;
          _stopTicker();
          if (_chimeEnabled) {
            unawaited(
              _chime.playChime(soundUri: _chimeSoundUriProvider?.call()),
            );
          }
          notifyListeners();
        }
      } else {
        _timerSeconds += 1;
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
