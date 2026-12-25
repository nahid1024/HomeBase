import 'package:material_ui/material_ui.dart';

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
          time: const TimeOfDay(hour: 9, minute: 0),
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

  bool renameProfile({required String id, required String name}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final idx = _profiles.indexWhere((p) => p.id == id);
    if (idx == -1) return false;
    final duplicate = _profiles.any(
      (p) => p.id != id && p.name.toLowerCase() == trimmed.toLowerCase(),
    );
    if (duplicate) return false;

    final next = [..._profiles];
    next[idx] = next[idx].copyWith(name: trimmed);
    _profiles = next;
    notifyListeners();
    return true;
  }

  bool deleteProfile(String id) {
    if (_profiles.length <= 1) return false;
    final idx = _profiles.indexWhere((p) => p.id == id);
    if (idx == -1) return false;

    final next = [..._profiles]..removeAt(idx);
    _profiles = next;
    if (idx == _activeProfileIndex) {
      _activeProfileIndex = idx.clamp(0, _profiles.length - 1);
      _isPaused = false;
    } else if (idx < _activeProfileIndex) {
      _activeProfileIndex -= 1;
    }
    notifyListeners();
    return true;
  }

  void togglePause() {
    _isPaused = !_isPaused;
    notifyListeners();
  }

  void addRoutineBlock({required TimeOfDay time, required String title}) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final block = RoutineBlock(
      id: 'blk-${DateTime.now().microsecondsSinceEpoch}',
      time: time,
      title: cleanTitle,
      subtitle: '30m · Daily recurring',
      durationMinutes: 30,
    );
    final blocks = [...activeProfile.blocks, block]
      ..sort(
        (a, b) => a.minutesSinceMidnight.compareTo(b.minutesSinceMidnight),
      );
    final updated = activeProfile.copyWith(blocks: blocks);
    _replaceActiveProfile(updated);
  }

  void updateRoutineBlock({
    required String id,
    required TimeOfDay time,
    required String title,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final blocks = activeProfile.blocks.map((b) {
      if (b.id != id) return b;
      return b.copyWith(
        time: time,
        title: cleanTitle,
      );
    }).toList()
      ..sort(
        (a, b) => a.minutesSinceMidnight.compareTo(b.minutesSinceMidnight),
      );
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

  void insertRoutineBlockAt(int index, RoutineBlock block) {
    final blocks = [...activeProfile.blocks];
    final safeIndex = index.clamp(0, blocks.length);
    blocks.insert(safeIndex, block);
    _replaceActiveProfile(activeProfile.copyWith(blocks: blocks));
  }

  void addTodo(String title, {DateTime? reminder}) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final item = TodoItem(
      id: 'todo-${DateTime.now().microsecondsSinceEpoch}',
      title: trimmed,
      reminder: reminder,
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

  void updateTodo({required String id, required String title}) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    _todos = _todos
        .map((t) => t.id == id ? t.copyWith(title: cleanTitle) : t)
        .toList();
    notifyListeners();
  }

  void setTodoReminder(String id, DateTime? reminder) {
    bool changed = false;
    _todos = _todos.map((t) {
      if (t.id != id || t.reminder == reminder) return t;
      changed = true;
      return reminder == null
          ? t.copyWith(clearReminder: true)
          : t.copyWith(reminder: reminder);
    }).toList();
    if (changed) notifyListeners();
  }

  void deleteTodo(String id) {
    _todos = _todos.where((t) => t.id != id).toList();
    notifyListeners();
  }

  void insertTodoAt(int index, TodoItem item) {
    final next = [..._todos];
    final safeIndex = index.clamp(0, next.length);
    next.insert(safeIndex, item);
    _todos = next;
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
