import 'package:flutter/foundation.dart';

import '../../../../data/repositories/homebase_seed_data.dart';
import '../../../../domain/models/routine_models.dart';

class MyDayViewModel extends ChangeNotifier {
  MyDayViewModel()
    : _profiles = HomeBaseSeedData.routineProfiles(),
      _events = HomeBaseSeedData.calendarEvents(),
      _todos = HomeBaseSeedData.todos();

  List<RoutineProfile> _profiles;
  int _activeProfileIndex = 0;
  bool _isPaused = false;
  List<CalendarEvent> _events;
  List<TodoItem> _todos;

  List<RoutineProfile> get profiles => List.unmodifiable(_profiles);
  int get activeProfileIndex => _activeProfileIndex;
  RoutineProfile get activeProfile => _profiles[_activeProfileIndex];
  bool get isPaused => _isPaused;
  List<CalendarEvent> get events => List.unmodifiable(_events);
  List<TodoItem> get todos => List.unmodifiable(_todos);

  RoutineBlock? get nextRoutineBlock {
    final blocks = activeProfile.blocks;
    for (final b in blocks) {
      if (b.isUpNext && !b.isCompleted) return b;
    }
    for (final b in blocks) {
      if (!b.isCompleted) return b;
    }
    return blocks.isNotEmpty ? blocks.first : null;
  }

  CalendarEvent? get nextCalendarEvent =>
      _events.isNotEmpty ? _events.first : null;

  String get routineStatusLine {
    final count = activeProfile.blocks.length;
    if (_isPaused) {
      return '${activeProfile.name} paused · $count blocks today';
    }
    return 'Routine running · $count blocks today';
  }

  int get remainingTodosCount => _todos.where((t) => !t.isCompleted).length;
  int get completedTodosCount => _todos.where((t) => t.isCompleted).length;
  int get totalTodosCount => _todos.length;

  double get todoProgress =>
      _todos.isEmpty ? 0 : completedTodosCount / _todos.length;

  void cycleProfile() {
    _activeProfileIndex = (_activeProfileIndex + 1) % _profiles.length;
    _isPaused = _profiles[_activeProfileIndex].name == 'Travel Mode';
    notifyListeners();
  }

  void selectProfile(String name) {
    final idx = _profiles.indexWhere((p) => p.name == name);
    if (idx == -1) return;
    _activeProfileIndex = idx;
    _isPaused = false;
    notifyListeners();
  }

  void addProfile(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final existingIdx = _profiles.indexWhere(
      (p) => p.name.toLowerCase() == trimmed.toLowerCase(),
    );
    if (existingIdx != -1) {
      _activeProfileIndex = existingIdx;
      _isPaused = false;
      notifyListeners();
      return;
    }
    final created = RoutineProfile(
      id: 'prof-${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      blocks: [
        RoutineBlock(
          id: 'blk-${DateTime.now().microsecondsSinceEpoch}',
          time: '09:00 AM',
          title: 'Morning Kickoff',
          subtitle: '30m · Up Next',
          durationMinutes: 30,
          isUpNext: true,
        ),
      ],
    );
    _profiles = [..._profiles, created];
    _activeProfileIndex = _profiles.length - 1;
    _isPaused = false;
    notifyListeners();
  }

  void togglePause() {
    _isPaused = !_isPaused;
    notifyListeners();
  }

  void addRoutineBlock({required String time, required String title}) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final cleanTime = time.trim().isEmpty ? '07:00 PM' : time.trim();
    final block = RoutineBlock(
      id: 'blk-${DateTime.now().microsecondsSinceEpoch}',
      time: cleanTime,
      title: cleanTitle,
      subtitle: '30m · Daily recurring',
      durationMinutes: 30,
    );
    final updated = activeProfile.copyWith(
      blocks: [...activeProfile.blocks, block],
    );
    _replaceActiveProfile(updated);
  }

  void updateRoutineBlock({
    required String id,
    required String time,
    required String title,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final cleanTime = time.trim();
    final blocks = activeProfile.blocks.map((b) {
      if (b.id != id) return b;
      return b.copyWith(
        time: cleanTime.isEmpty ? b.time : cleanTime,
        title: cleanTitle,
      );
    }).toList();
    _replaceActiveProfile(activeProfile.copyWith(blocks: blocks));
  }

  void toggleRoutineBlockCompleted(String id) {
    final block = activeProfile.blocks.where((b) => b.id == id).firstOrNull;
    if (block == null) return;
    setRoutineBlockCompleted(id, !block.isCompleted);
  }

  void setRoutineBlockCompleted(String id, bool completed) {
    bool changed = false;
    final blocks = activeProfile.blocks.map((b) {
      if (b.id != id || b.isCompleted == completed) return b;
      changed = true;
      return b.copyWith(
        isCompleted: completed,
        subtitle: completed
            ? '${b.durationMinutes}m · Completed'
            : '${b.durationMinutes}m · ${b.isUpNext ? "Up Next" : "Scheduled"}',
      );
    }).toList();
    if (!changed) return;
    _replaceActiveProfile(activeProfile.copyWith(blocks: blocks));
  }

  void deleteRoutineBlock(String id) {
    final blocks = activeProfile.blocks.where((b) => b.id != id).toList();
    _replaceActiveProfile(activeProfile.copyWith(blocks: blocks));
  }

  void addTodo(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final item = TodoItem(
      id: 'todo-${DateTime.now().microsecondsSinceEpoch}',
      title: trimmed,
    );
    _todos = [item, ..._todos];
    notifyListeners();
  }

  void toggleTodo(String id) {
    final todo = _todos.where((t) => t.id == id).firstOrNull;
    if (todo == null) return;
    setTodoCompleted(id, !todo.isCompleted);
  }

  void setTodoCompleted(String id, bool completed) {
    bool changed = false;
    _todos = _todos.map((t) {
      if (t.id != id || t.isCompleted == completed) return t;
      changed = true;
      return t.copyWith(isCompleted: completed);
    }).toList();
    if (changed) notifyListeners();
  }

  void deleteTodo(String id) {
    _todos = _todos.where((t) => t.id != id).toList();
    notifyListeners();
  }

  void reset() {
    _profiles = HomeBaseSeedData.routineProfiles();
    _activeProfileIndex = 0;
    _isPaused = false;
    _events = HomeBaseSeedData.calendarEvents();
    _todos = HomeBaseSeedData.todos();
    notifyListeners();
  }

  void _replaceActiveProfile(RoutineProfile updated) {
    final next = [..._profiles];
    next[_activeProfileIndex] = updated;
    _profiles = next;
    notifyListeners();
  }
}
