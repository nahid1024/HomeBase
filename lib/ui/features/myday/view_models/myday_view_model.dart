import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/database/app_database.dart' show AppDatabase;
import '../../../../data/repositories/myday_repository.dart';
import '../../../../data/services/platform_services.dart';
import '../../../../domain/models/routine_models.dart';

class MyDayViewModel extends ChangeNotifier {
  MyDayViewModel({
    this._repository,
    NotificationService? notificationService,
    CalendarService? calendarService,
    DateTime Function()? nowProvider,
  }) : _notifications = notificationService ?? NoopNotificationService(),
       _calendar = calendarService ?? const NoopCalendarService(),
       _now = nowProvider ?? clock.now,
       _profiles = [
         const RoutineProfile(
           id: AppDatabase.defaultProfileId,
           name: AppDatabase.defaultProfileName,
           blocks: [],
         ),
       ],
       _events = const [],
       _todos = const [] {
    _lastRolloverDay = MyDayRepository.formatDayKey(_now());
  }

  final MyDayRepository? _repository;
  final NotificationService _notifications;
  final CalendarService _calendar;
  final DateTime Function() _now;
  Future<void> _pendingWrite = Future<void>.value();

  List<RoutineProfile> _profiles;
  int _activeProfileIndex = 0;
  bool _isPaused = false;
  List<CalendarEvent> _events;
  List<TodoItem> _todos;
  late String _lastRolloverDay;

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

  Future<void> init({String? defaultProfileName}) async {
    await reload(defaultProfileName: defaultProfileName);
  }

  Future<void> reload({String? defaultProfileName}) async {
    final repo = _repository;
    if (repo == null) return;
    final snapshot = await repo.loadSnapshot(now: _now());
    _profiles = snapshot.profiles.isNotEmpty
        ? _withDynamicUpNext(snapshot.profiles)
        : [
            const RoutineProfile(
              id: AppDatabase.defaultProfileId,
              name: AppDatabase.defaultProfileName,
              blocks: [],
            ),
          ];
    _todos = snapshot.todos;
    _isPaused = snapshot.isPaused;
    _lastRolloverDay = MyDayRepository.formatDayKey(_now());

    int resolvedIdx = 0;
    if (snapshot.activeProfileId != null) {
      final idx = _profiles.indexWhere((p) => p.id == snapshot.activeProfileId);
      if (idx != -1) resolvedIdx = idx;
    } else if (defaultProfileName != null) {
      final idx = _profiles.indexWhere((p) => p.name == defaultProfileName);
      if (idx != -1) resolvedIdx = idx;
    }
    _activeProfileIndex = resolvedIdx;
    for (final todo in _todos) {
      _enqueue(() => _syncTodoReminder(todo));
    }
    notifyListeners();
  }

  Future<void> syncCalendarEvents({
    required bool connected,
    List<String>? selectedCalendarIds,
    required bool use24HourClock,
  }) async {
    if (!connected) {
      if (_events.isNotEmpty) {
        _events = const [];
        notifyListeners();
      }
      return;
    }
    final granted = await _calendar.hasPermission();
    if (!granted) {
      if (_events.isNotEmpty) {
        _events = const [];
        notifyListeners();
      }
      return;
    }
    final fetched = await _calendar.fetchTodayEvents(
      calendarIds: selectedCalendarIds,
      use24HourClock: use24HourClock,
    );
    _events = fetched;
    notifyListeners();
  }

  Future<void> checkDayRollover() async {
    final now = _now();
    final todayKey = MyDayRepository.formatDayKey(now);
    final repo = _repository;
    bool rolledOver = false;

    if (repo != null) {
      rolledOver = await repo.applyDailyRolloverIfNeeded(now);
    } else if (_lastRolloverDay != todayKey) {
      rolledOver = true;
    }
    _lastRolloverDay = todayKey;

    if (rolledOver) {
      _profiles = [
        for (final profile in _profiles)
          profile.copyWith(
            blocks: [
              for (final block in profile.blocks)
                block.copyWith(
                  isCompleted: false,
                  subtitle: '${block.durationMinutes}m · Scheduled',
                ),
            ],
          ),
      ];
    }
    _profiles = _withDynamicUpNext(_profiles);
    notifyListeners();
  }

  Future<void> flush() => _pendingWrite;

  void _enqueue(Future<void> Function() task) {
    _pendingWrite = _pendingWrite.then((_) => task()).catchError((_) {});
  }

  Future<void> _syncTodoReminder(TodoItem item) async {
    final reminder = item.reminder;
    if (!item.isCompleted && reminder != null && reminder.isAfter(_now())) {
      if (!await _notifications.hasPermission()) {
        await _notifications.requestPermission();
      }
      await _notifications.scheduleTodoReminder(
        id: item.id,
        title: item.title,
        triggerAt: reminder,
      );
    } else {
      await _notifications.cancelTodoReminder(item.id);
    }
  }

  List<RoutineProfile> _withDynamicUpNext(List<RoutineProfile> source) {
    final now = _now();
    final nowMinutes = now.hour * 60 + now.minute;
    return [
      for (final profile in source)
        profile.copyWith(blocks: _recomputeUpNext(profile.blocks, nowMinutes)),
    ];
  }

  List<RoutineBlock> _recomputeUpNext(
    List<RoutineBlock> blocks,
    int nowMinutes,
  ) {
    if (blocks.isEmpty) return blocks;
    int? upNextIndex;
    for (int i = 0; i < blocks.length; i++) {
      if (!blocks[i].isCompleted && blocks[i].minutesSinceMidnight >= nowMinutes) {
        upNextIndex = i;
        break;
      }
    }
    if (upNextIndex == null) {
      for (int i = 0; i < blocks.length; i++) {
        if (!blocks[i].isCompleted) {
          upNextIndex = i;
          break;
        }
      }
    }

    return [
      for (int i = 0; i < blocks.length; i++)
        blocks[i].copyWith(
          isUpNext: i == upNextIndex,
          subtitle: blocks[i].isCompleted
              ? '${blocks[i].durationMinutes}m · Completed'
              : (i == upNextIndex
                    ? '${blocks[i].durationMinutes}m · Up Next'
                    : '${blocks[i].durationMinutes}m · Scheduled'),
        ),
    ];
  }

  void cycleProfile() {
    if (_profiles.isEmpty) return;
    _activeProfileIndex = (_activeProfileIndex + 1) % _profiles.length;
    _isPaused = false;
    final activeId = activeProfile.id;
    _enqueue(
      () => _repository!.saveActiveProfileState(
        profileId: activeId,
        isPaused: _isPaused,
      ),
    );
    notifyListeners();
  }

  void selectProfile(String name) {
    final idx = _profiles.indexWhere((p) => p.name == name);
    if (idx == -1) return;
    _activeProfileIndex = idx;
    _isPaused = false;
    final activeId = activeProfile.id;
    _enqueue(
      () => _repository!.saveActiveProfileState(
        profileId: activeId,
        isPaused: _isPaused,
      ),
    );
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
      final activeId = activeProfile.id;
      _enqueue(
        () => _repository!.saveActiveProfileState(
          profileId: activeId,
          isPaused: _isPaused,
        ),
      );
      notifyListeners();
      return;
    }
    final created = RoutineProfile(
      id: 'prof-${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      blocks: const [],
    );
    final sortOrder = _profiles.length;
    _profiles = [..._profiles, created];
    _activeProfileIndex = _profiles.length - 1;
    _isPaused = false;
    _enqueue(() async {
      await _repository!.insertProfile(created, sortOrder);
      await _repository.saveActiveProfileState(
        profileId: created.id,
        isPaused: false,
      );
    });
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
    _enqueue(() => _repository!.renameProfile(id: id, name: trimmed));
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
    final activeId = activeProfile.id;
    final paused = _isPaused;
    _enqueue(() async {
      await _repository!.deleteProfile(id);
      await _repository.saveActiveProfileState(
        profileId: activeId,
        isPaused: paused,
      );
    });
    notifyListeners();
    return true;
  }

  void togglePause() {
    _isPaused = !_isPaused;
    final activeId = activeProfile.id;
    final paused = _isPaused;
    _enqueue(
      () => _repository!.saveActiveProfileState(
        profileId: activeId,
        isPaused: paused,
      ),
    );
    notifyListeners();
  }

  void addRoutineBlock({required TimeOfDay time, required String title}) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final block = RoutineBlock(
      id: 'blk-${DateTime.now().microsecondsSinceEpoch}',
      time: time,
      title: cleanTitle,
      subtitle: '30m · Scheduled',
      durationMinutes: 30,
    );
    final now = _now();
    final blocks = [...activeProfile.blocks, block]
      ..sort(
        (a, b) => a.minutesSinceMidnight.compareTo(b.minutesSinceMidnight),
      );
    final recomputed = _recomputeUpNext(blocks, now.hour * 60 + now.minute);
    _replaceActiveProfile(activeProfile.copyWith(blocks: recomputed));
  }

  void updateRoutineBlock({
    required String id,
    required TimeOfDay time,
    required String title,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final now = _now();
    final blocks = activeProfile.blocks.map((b) {
      if (b.id != id) return b;
      return b.copyWith(time: time, title: cleanTitle);
    }).toList()
      ..sort(
        (a, b) => a.minutesSinceMidnight.compareTo(b.minutesSinceMidnight),
      );
    final recomputed = _recomputeUpNext(blocks, now.hour * 60 + now.minute);
    _replaceActiveProfile(activeProfile.copyWith(blocks: recomputed));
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
      return b.copyWith(isCompleted: completed);
    }).toList();
    if (!changed) return;
    final now = _now();
    final recomputed = _recomputeUpNext(blocks, now.hour * 60 + now.minute);
    _replaceActiveProfile(activeProfile.copyWith(blocks: recomputed));
  }

  void deleteRoutineBlock(String id) {
    final now = _now();
    final blocks = activeProfile.blocks.where((b) => b.id != id).toList();
    final recomputed = _recomputeUpNext(blocks, now.hour * 60 + now.minute);
    _replaceActiveProfile(activeProfile.copyWith(blocks: recomputed));
  }

  void insertRoutineBlockAt(int index, RoutineBlock block) {
    final now = _now();
    final blocks = [...activeProfile.blocks];
    final safeIndex = index.clamp(0, blocks.length);
    blocks.insert(safeIndex, block);
    final recomputed = _recomputeUpNext(blocks, now.hour * 60 + now.minute);
    _replaceActiveProfile(activeProfile.copyWith(blocks: recomputed));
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
    final snapshotTodos = _todos;
    _enqueue(() async {
      if (_repository != null) {
        await _repository.upsertTodo(item, sortOrder: 0, createdAt: _now());
        await _repository.saveTodoOrder(snapshotTodos);
      }
      await _syncTodoReminder(item);
    });
    notifyListeners();
  }

  void toggleTodo(String id) {
    final todo = _todos.where((t) => t.id == id).firstOrNull;
    if (todo == null) return;
    setTodoCompleted(id, !todo.isCompleted);
  }

  void setTodoCompleted(String id, bool completed) {
    int? index;
    for (int i = 0; i < _todos.length; i++) {
      if (_todos[i].id == id && _todos[i].isCompleted != completed) {
        index = i;
        break;
      }
    }
    if (index == null) return;
    final updated = _todos[index].copyWith(isCompleted: completed);
    final next = [..._todos];
    next[index] = updated;
    _todos = next;
    final sortOrder = index;
    _enqueue(() async {
      if (_repository != null) {
        await _repository.upsertTodo(updated, sortOrder: sortOrder);
      }
      await _syncTodoReminder(updated);
    });
    notifyListeners();
  }

  void updateTodo({required String id, required String title}) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final idx = _todos.indexWhere((t) => t.id == id);
    if (idx == -1) return;
    final updated = _todos[idx].copyWith(title: cleanTitle);
    final next = [..._todos];
    next[idx] = updated;
    _todos = next;
    _enqueue(() async {
      if (_repository != null) {
        await _repository.upsertTodo(updated, sortOrder: idx);
      }
      await _syncTodoReminder(updated);
    });
    notifyListeners();
  }

  void setTodoReminder(String id, DateTime? reminder) {
    final idx = _todos.indexWhere((t) => t.id == id);
    if (idx == -1 || _todos[idx].reminder == reminder) return;
    final updated = reminder == null
        ? _todos[idx].copyWith(clearReminder: true)
        : _todos[idx].copyWith(reminder: reminder);
    final next = [..._todos];
    next[idx] = updated;
    _todos = next;
    _enqueue(() async {
      if (_repository != null) {
        await _repository.upsertTodo(updated, sortOrder: idx);
      }
      await _syncTodoReminder(updated);
    });
    notifyListeners();
  }

  void deleteTodo(String id) {
    _todos = _todos.where((t) => t.id != id).toList();
    final snapshotTodos = _todos;
    _enqueue(() async {
      if (_repository != null) {
        await _repository.deleteTodo(id);
        await _repository.saveTodoOrder(snapshotTodos);
      }
      await _notifications.cancelTodoReminder(id);
    });
    notifyListeners();
  }

  void insertTodoAt(int index, TodoItem item) {
    final next = [..._todos];
    final safeIndex = index.clamp(0, next.length);
    next.insert(safeIndex, item);
    _todos = next;
    final snapshotTodos = _todos;
    _enqueue(() async {
      if (_repository != null) {
        await _repository.upsertTodo(
          item,
          sortOrder: safeIndex,
          createdAt: _now(),
        );
        await _repository.saveTodoOrder(snapshotTodos);
      }
      await _syncTodoReminder(item);
    });
    notifyListeners();
  }

  Future<void> reset() async {
    final previousIds = [for (final t in _todos) t.id];
    _profiles = [
      const RoutineProfile(
        id: AppDatabase.defaultProfileId,
        name: AppDatabase.defaultProfileName,
        blocks: [],
      ),
    ];
    _activeProfileIndex = 0;
    _isPaused = false;
    _events = const [];
    _todos = const [];
    _lastRolloverDay = MyDayRepository.formatDayKey(_now());
    for (final id in previousIds) {
      await _notifications.cancelTodoReminder(id);
    }
    if (_repository != null) {
      await flush();
      await reload();
    } else {
      notifyListeners();
    }
  }

  void _replaceActiveProfile(RoutineProfile updated) {
    final next = [..._profiles];
    next[_activeProfileIndex] = updated;
    _profiles = next;
    _enqueue(
      () => _repository!.replaceBlocksForProfile(
        profileId: updated.id,
        blocks: updated.blocks,
      ),
    );
    notifyListeners();
  }
}
