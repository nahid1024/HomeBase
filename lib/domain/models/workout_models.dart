import 'package:flutter/foundation.dart';

enum WorkoutTargetType { reps, duration }

@immutable
class WorkoutExercise {
  const WorkoutExercise({
    this.id,
    required this.name,
    required this.target,
    this.targetType = WorkoutTargetType.reps,
  });

  final String? id;
  final String name;
  final String target;
  final WorkoutTargetType targetType;

  WorkoutExercise copyWith({
    String? id,
    String? name,
    String? target,
    WorkoutTargetType? targetType,
  }) {
    return WorkoutExercise(
      id: id ?? this.id,
      name: name ?? this.name,
      target: target ?? this.target,
      targetType: targetType ?? this.targetType,
    );
  }
}

@immutable
class WorkoutRoutine {
  const WorkoutRoutine({
    required this.id,
    required this.name,
    required this.durationMinutes,
    required this.exercises,
    this.scheduledWeekdays = const <int>[],
  });

  final String id;
  final String name;
  final int durationMinutes;
  final List<WorkoutExercise> exercises;
  final List<int> scheduledWeekdays;

  int get exerciseCount => exercises.length;

  String get primaryTargetLabel =>
      exercises.isNotEmpty ? exercises.first.target : '';

  bool isScheduledFor(int weekday) => scheduledWeekdays.contains(weekday);

  bool get isToday => scheduledWeekdays.contains(DateTime.now().weekday);

  WorkoutRoutine copyWith({
    String? id,
    String? name,
    int? durationMinutes,
    List<WorkoutExercise>? exercises,
    List<int>? scheduledWeekdays,
  }) {
    return WorkoutRoutine(
      id: id ?? this.id,
      name: name ?? this.name,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      exercises: exercises ?? this.exercises,
      scheduledWeekdays: scheduledWeekdays ?? this.scheduledWeekdays,
    );
  }
}

@immutable
class CompletedWorkoutLog {
  const CompletedWorkoutLog({
    required this.id,
    this.splitId,
    required this.splitName,
    required this.exerciseName,
    required this.target,
    required this.elapsedSeconds,
    required this.completedAt,
    this.completedSets,
    this.totalSets,
    this.totalReps,
    this.setLogs,
  });

  final String id;
  final String? splitId;
  final String splitName;
  final String exerciseName;
  final String target;
  final int elapsedSeconds;
  final DateTime completedAt;
  final int? completedSets;
  final int? totalSets;
  final int? totalReps;
  final List<({int reps, bool done})>? setLogs;

  CompletedWorkoutLog copyWith({
    String? id,
    String? splitId,
    String? splitName,
    String? exerciseName,
    String? target,
    int? elapsedSeconds,
    DateTime? completedAt,
    int? completedSets,
    int? totalSets,
    int? totalReps,
    List<({int reps, bool done})>? setLogs,
  }) {
    return CompletedWorkoutLog(
      id: id ?? this.id,
      splitId: splitId ?? this.splitId,
      splitName: splitName ?? this.splitName,
      exerciseName: exerciseName ?? this.exerciseName,
      target: target ?? this.target,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      completedAt: completedAt ?? this.completedAt,
      completedSets: completedSets ?? this.completedSets,
      totalSets: totalSets ?? this.totalSets,
      totalReps: totalReps ?? this.totalReps,
      setLogs: setLogs ?? this.setLogs,
    );
  }
}
