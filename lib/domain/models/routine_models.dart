import 'package:flutter/foundation.dart';

@immutable
class RoutineBlock {
  const RoutineBlock({
    required this.id,
    required this.time,
    required this.title,
    required this.subtitle,
    required this.durationMinutes,
    this.isCompleted = false,
    this.isUpNext = false,
  });

  final String id;
  final String time;
  final String title;
  final String subtitle;
  final int durationMinutes;
  final bool isCompleted;
  final bool isUpNext;

  RoutineBlock copyWith({
    String? id,
    String? time,
    String? title,
    String? subtitle,
    int? durationMinutes,
    bool? isCompleted,
    bool? isUpNext,
  }) {
    return RoutineBlock(
      id: id ?? this.id,
      time: time ?? this.time,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      isCompleted: isCompleted ?? this.isCompleted,
      isUpNext: isUpNext ?? this.isUpNext,
    );
  }
}

@immutable
class RoutineProfile {
  const RoutineProfile({
    required this.id,
    required this.name,
    required this.blocks,
  });

  final String id;
  final String name;
  final List<RoutineBlock> blocks;

  RoutineProfile copyWith({
    String? id,
    String? name,
    List<RoutineBlock>? blocks,
  }) {
    return RoutineProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      blocks: blocks ?? this.blocks,
    );
  }
}

@immutable
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.time,
    this.isVideoCall = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final String time;
  final bool isVideoCall;
}

@immutable
class TodoItem {
  const TodoItem({
    required this.id,
    required this.title,
    this.isCompleted = false,
  });

  final String id;
  final String title;
  final bool isCompleted;

  TodoItem copyWith({String? id, String? title, bool? isCompleted}) {
    return TodoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }
}
