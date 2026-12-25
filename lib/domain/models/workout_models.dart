import 'package:flutter/foundation.dart';

enum WorkoutTargetType { reps, duration }

@immutable
class WorkoutRoutine {
  const WorkoutRoutine({
    required this.id,
    required this.name,
    required this.exerciseCount,
    required this.durationMinutes,
    required this.targetLabel,
    required this.targetType,
    required this.exercises,
    this.isToday = false,
  });

  final String id;
  final String name;
  final int exerciseCount;
  final int durationMinutes;
  final String targetLabel;
  final WorkoutTargetType targetType;
  final List<String> exercises;
  final bool isToday;
}
