import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/repositories/homebase_seed_data.dart';
import '../../../../domain/models/workout_models.dart';

class WorkoutViewModel extends ChangeNotifier {
  WorkoutViewModel() : _workouts = HomeBaseSeedData.workouts();

  List<WorkoutRoutine> _workouts;
  int _completedThisWeek = 3;
  final int _weeklyGoal = 4;
  final int _streakDays = 4;

  WorkoutRoutine? _activeWorkout;
  int _elapsedSeconds = 0;
  bool _isTimerRunning = false;
  Timer? _timer;

  List<WorkoutRoutine> get workouts => List.unmodifiable(_workouts);
  int get completedThisWeek => _completedThisWeek;
  int get weeklyGoal => _weeklyGoal;
  int get streakDays => _streakDays;

  WorkoutRoutine? get todayWorkout {
    for (final w in _workouts) {
      if (w.isToday) return w;
    }
    return _workouts.isNotEmpty ? _workouts.first : null;
  }

  WorkoutRoutine? get activeWorkout => _activeWorkout;
  int get elapsedSeconds => _elapsedSeconds;
  bool get isTimerRunning => _isTimerRunning;

  void addWorkout({
    required String name,
    required WorkoutTargetType targetType,
    required String targetLabel,
    required int exerciseCount,
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    final resolvedTarget = targetLabel.trim().isEmpty
        ? (targetType == WorkoutTargetType.duration
              ? '45s holds'
              : '3 x 12 reps')
        : targetLabel.trim();
    final safeExercises = exerciseCount <= 0 ? 5 : exerciseCount;

    final created = WorkoutRoutine(
      id: 'wo-${DateTime.now().microsecondsSinceEpoch}',
      name: cleanName,
      exerciseCount: safeExercises,
      durationMinutes: safeExercises * 7,
      targetLabel: resolvedTarget,
      targetType: targetType,
      exercises: const [],
    );

    _workouts = [created, ..._workouts];
    notifyListeners();
  }

  void startWorkout(WorkoutRoutine routine) {
    _stopTicker();
    _activeWorkout = routine;
    _elapsedSeconds = 0;
    _isTimerRunning = true;
    notifyListeners();
    _startTicker();
  }

  void togglePauseWorkout() {
    if (_activeWorkout == null) return;
    _isTimerRunning = !_isTimerRunning;
    if (_isTimerRunning) {
      _startTicker();
    } else {
      _stopTicker();
    }
    notifyListeners();
  }

  void finishWorkout() {
    _stopTicker();
    if (_activeWorkout != null) {
      _completedThisWeek += 1;
    }
    _activeWorkout = null;
    _elapsedSeconds = 0;
    _isTimerRunning = false;
    notifyListeners();
  }

  void dismissWorkout() {
    _stopTicker();
    _activeWorkout = null;
    _elapsedSeconds = 0;
    _isTimerRunning = false;
    notifyListeners();
  }

  void reset() {
    _stopTicker();
    _workouts = HomeBaseSeedData.workouts();
    _completedThisWeek = 3;
    _activeWorkout = null;
    _elapsedSeconds = 0;
    _isTimerRunning = false;
    notifyListeners();
  }

  void _startTicker() {
    _stopTicker();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isTimerRunning) {
        _elapsedSeconds += 1;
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
