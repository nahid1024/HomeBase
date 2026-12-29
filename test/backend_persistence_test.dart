import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:homebase/data/database/app_database.dart' show AppDatabase;
import 'package:homebase/data/homebase_dependencies.dart';
import 'package:homebase/data/repositories/expense_repository.dart';
import 'package:homebase/domain/models/pomodoro_models.dart';
import 'package:homebase/domain/models/workout_models.dart';
import 'package:homebase/ui/core/theme/app_themes.dart';
import 'package:homebase/ui/features/expenses/view_models/expense_view_model.dart';
import 'package:homebase/ui/features/pomodoro/view_models/pomodoro_view_model.dart';
import 'package:homebase/ui/features/workouts/view_models/workout_view_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Fresh startup initializes clean blank-slate defaults', () async {
    final deps = await HomeBaseDependencies.inMemory();
    addTearDown(deps.dispose);

    final vms = await deps.createHydratedViewModels();
    addTearDown(vms.dispose);

    expect(vms.settings.settings.defaultRoutineProfile, 'My Routine');
    expect(vms.settings.settings.calendarSyncConnected, isFalse);
    expect(vms.settings.settings.autoDnd, isFalse);
    expect(vms.settings.settings.chimeSoundTitle, 'Default device chime');
    expect(vms.settings.settings.chimeSoundUri, isNull);

    expect(vms.myDay.profiles.length, 1);
    expect(vms.myDay.activeProfile.id, AppDatabase.defaultProfileId);
    expect(vms.myDay.activeProfile.name, 'My Routine');
    expect(vms.myDay.activeProfile.blocks, isEmpty);
    expect(vms.myDay.todos, isEmpty);
    expect(vms.myDay.events, isEmpty);

    expect(vms.pomodoro.state.linkedTaskTitle, 'Free Focus');
    expect(vms.pomodoro.state.focusMinutes, 25);
    expect(vms.pomodoro.state.sessionIndex, 1);
    expect(vms.pomodoro.state.dndEnabled, isFalse);

    expect(vms.expense.accounts, isEmpty);
    expect(vms.expense.budgets, isEmpty);
    expect(vms.expense.filteredTransactions, isEmpty);
    expect(
      vms.expense.expenseCategories,
      AppDatabase.starterExpenseCategories,
    );
    expect(
      vms.expense.incomeCategories,
      AppDatabase.starterIncomeCategories,
    );

    expect(vms.workout.workouts, isEmpty);
    expect(vms.workout.completedToday, isEmpty);
    expect(vms.workout.completedThisWeek, 0);
    expect(vms.workout.streakDays, 0);
  });

  test('Settings and MyDay persist across restart and roll over blocks daily', () async {
    final deps = await HomeBaseDependencies.inMemory();
    addTearDown(deps.dispose);

    var fakeNow = DateTime(2026, 12, 26, 8, 0);
    final vms = await deps.createHydratedViewModels(nowProvider: () => fakeNow);

    vms.settings.selectTheme(HomeBaseThemeId.terracotta);
    vms.settings.setThemeMode(ThemeMode.dark);
    vms.settings.toggle24HourClock(true);
    vms.settings.setCurrency('USD', r'$');

    vms.myDay.addProfile('Deep Focus');
    vms.myDay.addRoutineBlock(
      time: const TimeOfDay(hour: 9, minute: 30),
      title: 'Architecture Review',
    );
    final blockId = vms.myDay.activeProfile.blocks.first.id;
    vms.myDay.setRoutineBlockCompleted(blockId, true);

    vms.myDay.addTodo('Active Todo');
    vms.myDay.addTodo('Done Todo');
    final doneTodoId = vms.myDay.todos
        .firstWhere((t) => t.title == 'Done Todo')
        .id;
    vms.myDay.setTodoCompleted(doneTodoId, true);

    await vms.flushAll();
    vms.dispose();

    // Simulate app restart on same day.
    final vmsRestarted = await deps.createHydratedViewModels(
      nowProvider: () => fakeNow,
    );
    expect(vmsRestarted.settings.settings.themeId, HomeBaseThemeId.terracotta);
    expect(vmsRestarted.settings.settings.themeMode, ThemeMode.dark);
    expect(vmsRestarted.settings.settings.use24HourClock, isTrue);
    expect(vmsRestarted.settings.settings.currencyCode, 'USD');

    expect(vmsRestarted.myDay.activeProfile.name, 'Deep Focus');
    expect(vmsRestarted.myDay.activeProfile.blocks.length, 1);
    expect(vmsRestarted.myDay.activeProfile.blocks.first.isCompleted, isTrue);
    expect(vmsRestarted.myDay.todos.length, 2);
    expect(
      vmsRestarted.myDay.todos.firstWhere((t) => t.title == 'Done Todo').isCompleted,
      isTrue,
    );

    // Advance clock to next day -> blocks reset, completed & active todos stay.
    fakeNow = DateTime(2026, 12, 27, 7, 0);
    await vmsRestarted.myDay.checkDayRollover();

    expect(vmsRestarted.myDay.activeProfile.blocks.first.isCompleted, isFalse);
    expect(vmsRestarted.myDay.todos.length, 2);
    expect(
      vmsRestarted.myDay.todos.firstWhere((t) => t.title == 'Done Todo').isCompleted,
      isTrue,
    );
    vmsRestarted.dispose();
  });

  test('Pomodoro pauses on relaunch while recovering wall-clock time on background resume and logging completed sessions', () async {
    final deps = await HomeBaseDependencies.inMemory();
    addTearDown(deps.dispose);

    var fakeNow = DateTime(2026, 12, 26, 10, 0, 0);
    final pomoVm1 = PomodoroViewModel(
      repository: deps.pomodoroRepository,
      nowProvider: () => fakeNow,
    );
    await pomoVm1.init();

    pomoVm1.updateTimerDurations(
      focusMinutes: 10,
      shortBreakMinutes: 5,
      longBreakMinutes: 15,
    );
    pomoVm1.setFocusTarget(
      title: 'Write tests',
      subtitle: 'MyDay To-Do',
      badge: 'Task',
      type: PomodoroFocusTargetType.todo,
    );
    pomoVm1.startTimer();
    await pomoVm1.flush();

    // While app stays alive in background, 4 minutes elapse -> syncFromClock recovers 6m (360s).
    fakeNow = fakeNow.add(const Duration(minutes: 4));
    pomoVm1.syncFromClock();
    expect(pomoVm1.state.isRunning, isTrue);
    expect(pomoVm1.state.remainingSeconds, 360);
    pomoVm1.dispose();

    // Quitting while running and relaunching pauses the timer instead of continuing to run.
    final pomoVm2 = PomodoroViewModel(
      repository: deps.pomodoroRepository,
      nowProvider: () => fakeNow,
    );
    await pomoVm2.init();
    expect(pomoVm2.state.isRunning, isFalse);
    expect(pomoVm2.state.targetEndTime, isNull);
    expect(pomoVm2.state.remainingSeconds, 360);
    expect(pomoVm2.state.linkedTaskTitle, 'Write tests');

    // Resume and jump past end time in background -> syncFromClock completes & logs session.
    pomoVm2.startTimer();
    await pomoVm2.flush();
    fakeNow = fakeNow.add(const Duration(minutes: 7));
    pomoVm2.syncFromClock();
    await pomoVm2.flush();
    expect(pomoVm2.state.isRunning, isFalse);
    expect(pomoVm2.state.hasCompletedSession, isTrue);
    expect(pomoVm2.state.remainingSeconds, 0);
    expect(pomoVm2.sessionsCompletedToday, 1);

    final sessions = await deps.pomodoroRepository.loadSessions();
    expect(sessions.length, 1);
    expect(sessions.first.durationSeconds, 600);
    expect(sessions.first.linkedTaskTitle, 'Write tests');
    pomoVm2.dispose();
  });

  test('Pomodoro relaunch after force-quit past target end time stays paused without logging fake completion', () async {
    final deps = await HomeBaseDependencies.inMemory();
    addTearDown(deps.dispose);

    var fakeNow = DateTime(2026, 12, 26, 10, 0, 0);
    final pomoVm1 = PomodoroViewModel(
      repository: deps.pomodoroRepository,
      nowProvider: () => fakeNow,
    );
    await pomoVm1.init();
    pomoVm1.updateTimerDurations(
      focusMinutes: 10,
      shortBreakMinutes: 5,
      longBreakMinutes: 15,
    );
    pomoVm1.startTimer();
    await pomoVm1.flush();
    pomoVm1.dispose();

    // App killed and relaunched 2 hours later -> paused at last known remaining time, not completed.
    fakeNow = fakeNow.add(const Duration(hours: 2));
    final pomoVm2 = PomodoroViewModel(
      repository: deps.pomodoroRepository,
      nowProvider: () => fakeNow,
    );
    await pomoVm2.init();
    expect(pomoVm2.state.isRunning, isFalse);
    expect(pomoVm2.state.targetEndTime, isNull);
    expect(pomoVm2.state.hasCompletedSession, isFalse);
    expect(pomoVm2.state.remainingSeconds, 600);
    expect(await deps.pomodoroRepository.loadSessions(), isEmpty);
    pomoVm2.dispose();
  });

  test('Expense Tracker reconciles transfers, dynamic budgets, account deletes, and month rollover', () async {
    final deps = await HomeBaseDependencies.inMemory();
    addTearDown(deps.dispose);

    var fakeNow = DateTime(2026, 12, 15, 12, 0);
    final vm = ExpenseViewModel(
      repository: deps.expenseRepository,
      nowProvider: () => fakeNow,
    );
    await vm.init();

    vm.addAccount(name: 'Checking', initialBalance: 10000);
    vm.addAccount(name: 'Cash', initialBalance: 2000);
    vm.addBudget(name: 'Monthly All', limit: 5000);
    vm.addBudget(
      name: 'Food',
      limit: 2000,
      categories: ['Dining'],
    );
    vm.addBudget(
      name: 'Food & Groceries',
      limit: 3000,
      categories: ['Dining', 'Groceries'],
    );

    vm.addTransaction(
      title: 'Coffee',
      amount: 300,
      category: 'Dining',
      accountName: 'Cash',
    );
    vm.addTransaction(
      title: 'Groceries Run',
      amount: 1200,
      category: 'Groceries',
      accountName: 'Checking',
    );
    vm.addTransaction(
      title: 'Cab Ride',
      amount: 200,
      category: 'Transport',
      accountName: 'Cash',
    );

    expect(vm.netBalance, 10300);
    expect(vm.budgets[0].spent, 1700);
    expect(vm.budgets[1].spent, 300);
    expect(vm.budgets[2].spent, 1500);
    expect(vm.budgets[2].subtitle, endsWith('Categories · Dining, Groceries'));

    // Edit Food budget categories to Groceries -> immediately recalculates spent.
    vm.updateBudget(
      budgetId: vm.budgets[1].id,
      name: 'Groceries Budget',
      limit: 2500,
      categories: ['Groceries'],
    );
    expect(vm.budgets[1].spent, 1200);

    // Atomic transfer Checking -> Cash.
    final checkingId = vm.accounts.firstWhere((a) => a.name == 'Checking').id;
    final cashId = vm.accounts.firstWhere((a) => a.name == 'Cash').id;
    final err = vm.transferFunds(
      fromAccountId: checkingId,
      toAccountId: cashId,
      amount: 1000,
    );
    expect(err, isNull);
    expect(vm.netBalance, 10300);
    expect(
      vm.accounts.firstWhere((a) => a.name == 'Checking').balance,
      7800,
    );
    expect(vm.accounts.firstWhere((a) => a.name == 'Cash').balance, 2500);

    // Delete Cash account -> preserves Coffee transaction & monthly budget spend.
    vm.deleteAccount(cashId);
    expect(vm.accounts.length, 1);
    expect(vm.filteredTransactions.any((t) => t.title == 'Coffee'), isTrue);
    expect(vm.budgets[0].spent, 1700);

    // Re-create account named 'Cash' and delete old orphaned 'Coffee' tx -> new Cash stays 500!
    vm.addAccount(name: 'Cash', initialBalance: 500);
    final coffeeTx = vm.filteredTransactions.firstWhere(
      (t) => t.title == 'Coffee',
    );
    expect(coffeeTx.accountId, isNull);
    vm.deleteTransaction(coffeeTx.id);
    expect(vm.accounts.firstWhere((a) => a.name == 'Cash').balance, 500);
    expect(vm.budgets[0].spent, 1400);
    expect(vm.budgets[2].spent, 1200);

    await vm.flush();
    vm.dispose();

    // Reload from DB in next month -> monthly budgets roll over to 0 spent & categories persist.
    fakeNow = DateTime(2027, 1, 1, 9, 0);
    final vmNextMonth = ExpenseViewModel(
      repository: deps.expenseRepository,
      nowProvider: () => fakeNow,
    );
    await vmNextMonth.init();
    expect(vmNextMonth.budgets[0].spent, 0);
    expect(vmNextMonth.budgets[1].spent, 0);
    expect(vmNextMonth.budgets[2].spent, 0);
    expect(vmNextMonth.budgets[2].categories, ['Dining', 'Groceries']);
    expect(vmNextMonth.filteredTransactions.length, 3);
    vmNextMonth.dispose();
  });

  test('ExpenseRepository decodes legacy single-category and JSON multi-category filters', () {
    expect(ExpenseRepository.decodeCategoryFilter(null), isEmpty);
    expect(ExpenseRepository.decodeCategoryFilter('  '), isEmpty);
    expect(ExpenseRepository.decodeCategoryFilter('Dining'), ['Dining']);
    expect(
      ExpenseRepository.decodeCategoryFilter('["Groceries","Dining","Groceries"]'),
      ['Groceries', 'Dining'],
    );
    expect(
      ExpenseRepository.encodeCategoryFilter(['Groceries', 'Dining']),
      '["Groceries","Dining"]',
    );
    expect(ExpenseRepository.encodeCategoryFilter(const []), isNull);
  });

  test('Workout Tracker computes completedToday, completedThisWeek, and streakDays dynamically', () async {
    final deps = await HomeBaseDependencies.inMemory();
    addTearDown(deps.dispose);

    // Seed historical logs on Dec 24 and Dec 25; test on Dec 26 (Saturday) before logging today.
    await deps.workoutRepository.insertCompletedLog(
      CompletedWorkoutLog(
        id: 'log-dec24',
        splitName: 'Push',
        exerciseName: 'Bench Press',
        target: '3 × 10 reps',
        elapsedSeconds: 0,
        completedAt: DateTime(2026, 12, 24, 18, 0),
      ),
    );
    await deps.workoutRepository.insertCompletedLog(
      CompletedWorkoutLog(
        id: 'log-dec25',
        splitName: 'Pull',
        exerciseName: 'Pull-Ups',
        target: '3 × 8 reps',
        elapsedSeconds: 0,
        completedAt: DateTime(2026, 12, 25, 18, 0),
      ),
    );

    final dec26 = DateTime(2026, 12, 26, 10, 0);
    final vm = WorkoutViewModel(
      repository: deps.workoutRepository,
      nowProvider: () => dec26,
    );
    await vm.init();

    // Yesterday's 2-day streak stays alive until end of today!
    expect(vm.completedToday, isEmpty);
    expect(vm.completedThisWeek, 2);
    expect(vm.streakDays, 2);

    // Add a split and complete a workout today -> streak becomes 3, week becomes 3.
    vm.addExerciseToSplit(
      splitId: null,
      newSplitName: 'Core',
      scheduledWeekdays: [DateTime.saturday],
      exerciseName: 'Plank Hold',
      targetType: WorkoutTargetType.duration,
      targetLabel: '45s holds',
    );
    vm.startExercise(
      split: vm.workouts.first,
      exercise: vm.workouts.first.exercises.first,
    );
    vm.finishWorkout();
    await vm.flush();

    expect(vm.completedToday.length, 1);
    expect(vm.completedThisWeek, 3);
    expect(vm.streakDays, 3);
    vm.dispose();
  });

  test('BackupService exports full JSON, rejects invalid JSON, restores cleanly, and resetAll wipes to blank slate', () async {
    final deps = await HomeBaseDependencies.inMemory();
    addTearDown(deps.dispose);

    final vms = await deps.createHydratedViewModels();

    vms.settings.selectTheme(HomeBaseThemeId.crispCobalt);
    vms.myDay.addProfile('Weekend');
    vms.myDay.addTodo('Pack bag');
    vms.expense.addAccount(name: 'Wallet', initialBalance: 1500);
    vms.expense.addBudget(
      name: 'Weekly',
      limit: 1000,
      categories: ['Dining', 'Groceries'],
    );
    vms.expense.addTransaction(
      title: 'Lunch',
      amount: 250,
      category: 'Dining',
      accountName: 'Wallet',
    );
    vms.workout.addExerciseToSplit(
      splitId: null,
      newSplitName: 'Upper',
      scheduledWeekdays: [DateTime.monday],
      exerciseName: 'Push-Ups',
      targetType: WorkoutTargetType.reps,
      targetLabel: '3 × 15 reps',
    );
    await vms.flushAll();

    final exportedJson = await deps.backupService.exportBackupJson();
    final decoded = jsonDecode(exportedJson) as Map<String, dynamic>;
    expect(decoded['app'], 'HomeBase');
    expect(decoded['schemaVersion'], 1);

    // Invalid JSON throws FormatException without corrupting existing data.
    await expectLater(
      deps.backupService.importBackupJson('{"app":"Other"}'),
      throwsA(isA<FormatException>()),
    );
    await vms.reloadAll();
    expect(vms.expense.accounts.length, 1);

    // Wipe to blank slate.
    await deps.resetAll();
    await vms.reloadAll();
    expect(vms.settings.settings.themeId, HomeBaseThemeId.forestSage);
    expect(vms.myDay.profiles.length, 1);
    expect(vms.myDay.activeProfile.name, 'My Routine');
    expect(vms.myDay.todos, isEmpty);
    expect(vms.expense.accounts, isEmpty);
    expect(vms.expense.budgets, isEmpty);
    expect(vms.expense.filteredTransactions, isEmpty);
    expect(vms.workout.workouts, isEmpty);

    // Restore from exported JSON -> everything comes back intact.
    await deps.backupService.importBackupJson(exportedJson);
    await vms.reloadAll();

    expect(vms.settings.settings.themeId, HomeBaseThemeId.crispCobalt);
    expect(vms.myDay.activeProfile.name, 'Weekend');
    expect(vms.myDay.todos.map((t) => t.title), ['Pack bag']);
    expect(vms.expense.accounts.first.name, 'Wallet');
    expect(vms.expense.accounts.first.balance, 1250);
    expect(vms.expense.budgets.first.spent, 250);
    expect(vms.expense.budgets.first.categories, ['Dining', 'Groceries']);
    expect(vms.workout.workouts.first.name, 'Upper');

    vms.dispose();
  });

  test('BackupService preserves custom budget categories with BOM and restores legacy single-category budgets', () async {
    final deps = await HomeBaseDependencies.inMemory();
    addTearDown(deps.dispose);

    final fakeNow = DateTime(2026, 12, 15, 12, 0);
    final vms = await deps.createHydratedViewModels(nowProvider: () => fakeNow);

    vms.expense.addAccount(name: 'Checking', initialBalance: 5000);
    vms.expense.addCategory(isIncome: false, name: 'Utilities');
    vms.expense.addBudget(
      name: 'Bills & Food',
      limit: 3000,
      categories: ['Groceries', 'Utilities'],
    );
    vms.expense.addTransaction(
      title: 'Market',
      amount: 600,
      category: 'Groceries',
      accountName: 'Checking',
    );
    vms.expense.addTransaction(
      title: 'Electric Bill',
      amount: 900,
      category: 'Utilities',
      accountName: 'Checking',
    );
    vms.expense.addTransaction(
      title: 'Bus',
      amount: 100,
      category: 'Transport',
      accountName: 'Checking',
    );
    await vms.flushAll();

    final exportedJson = await deps.backupService.exportBackupJson();
    await deps.resetAll();
    await vms.reloadAll();
    expect(vms.expense.expenseCategories.contains('Utilities'), isFalse);
    expect(vms.expense.budgets, isEmpty);

    // Import with a leading UTF-8 BOM.
    await deps.backupService.importBackupJson('\uFEFF$exportedJson');
    await vms.reloadAll();

    expect(vms.expense.expenseCategories, contains('Utilities'));
    expect(vms.expense.budgets.length, 1);
    expect(vms.expense.budgets.first.categories, ['Groceries', 'Utilities']);
    expect(vms.expense.budgets.first.spent, 1500);

    // Restore a legacy schema v1 backup where categoryFilter is a single string or null.
    final legacyPayload = jsonDecode(exportedJson) as Map<String, dynamic>;
    final legacyData = legacyPayload['data'] as Map<String, dynamic>;
    legacyData['budgets'] = [
      {
        'id': 'bud-legacy-dining',
        'name': 'Dining Legacy',
        'limitAmount': 1000,
        'categoryFilter': 'Dining',
        'sortOrder': 0,
      },
      {
        'id': 'bud-legacy-all',
        'name': 'All Legacy',
        'limitAmount': 4000,
        'categoryFilter': null,
        'sortOrder': 1,
      },
    ];
    legacyData['expenseTransactions'] = [
      {
        'id': 'tx-legacy-1',
        'title': 'Cafe',
        'category': 'Dining',
        'accountId': vms.expense.accounts.first.id,
        'accountName': 'Checking',
        'toAccountId': null,
        'toAccountName': null,
        'amount': 250,
        'type': 'expense',
        'iconKey': 'local_cafe',
        'createdAt': fakeNow.toIso8601String(),
      },
      {
        'id': 'tx-legacy-2',
        'title': 'Mart',
        'category': 'Groceries',
        'accountId': vms.expense.accounts.first.id,
        'accountName': 'Checking',
        'toAccountId': null,
        'toAccountName': null,
        'amount': 500,
        'type': 'expense',
        'iconKey': 'shopping_bag',
        'createdAt': fakeNow.toIso8601String(),
      },
    ];

    await deps.backupService.importBackupJson(jsonEncode(legacyPayload));
    await vms.reloadAll();

    expect(vms.expense.budgets.length, 2);
    expect(vms.expense.budgets[0].categories, ['Dining']);
    expect(vms.expense.budgets[0].spent, 250);
    expect(vms.expense.budgets[1].categories, isEmpty);
    expect(vms.expense.budgets[1].spent, 750);

    vms.dispose();
  });
}
