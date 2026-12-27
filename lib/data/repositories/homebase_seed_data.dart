import 'package:material_ui/material_ui.dart';

import '../../domain/models/expense_models.dart';
import '../../domain/models/routine_models.dart';
import '../../domain/models/workout_models.dart';

/// Canonical seed records derived directly from the 6 Stitch screens.
abstract final class HomeBaseSeedData {
  static List<RoutineProfile> routineProfiles() => [
    const RoutineProfile(
      id: 'weekday-focus',
      name: 'Weekday Focus',
      blocks: [
        RoutineBlock(
          id: 'blk-1',
          time: TimeOfDay(hour: 7, minute: 30),
          title: 'Morning Mobility & Coffee',
          subtitle: '30m · Completed',
          durationMinutes: 30,
          isCompleted: true,
        ),
        RoutineBlock(
          id: 'blk-2',
          time: TimeOfDay(hour: 9, minute: 30),
          title: 'Deep Work Sprint',
          subtitle: '90m · Up Next',
          durationMinutes: 90,
          isUpNext: true,
        ),
        RoutineBlock(
          id: 'blk-3',
          time: TimeOfDay(hour: 13, minute: 0),
          title: 'Lunch & Walk',
          subtitle: '45m · Daily recurring',
          durationMinutes: 45,
        ),
        RoutineBlock(
          id: 'blk-4',
          time: TimeOfDay(hour: 17, minute: 30),
          title: 'Push Day Workout',
          subtitle: '45m · Linked to Workouts',
          durationMinutes: 45,
        ),
      ],
    ),
    const RoutineProfile(
      id: 'weekend-reset',
      name: 'Weekend Reset',
      blocks: [
        RoutineBlock(
          id: 'wk-1',
          time: TimeOfDay(hour: 9, minute: 0),
          title: 'Slow Coffee & Journal',
          subtitle: '45m · Up Next',
          durationMinutes: 45,
          isUpNext: true,
        ),
        RoutineBlock(
          id: 'wk-2',
          time: TimeOfDay(hour: 11, minute: 30),
          title: 'Grocery & Meal Prep',
          subtitle: '60m · Weekend recurring',
          durationMinutes: 60,
        ),
        RoutineBlock(
          id: 'wk-3',
          time: TimeOfDay(hour: 16, minute: 0),
          title: 'Core & Mobility',
          subtitle: '20m · Linked to Workouts',
          durationMinutes: 20,
        ),
      ],
    ),
    const RoutineProfile(
      id: 'travel-mode',
      name: 'Travel Mode',
      blocks: [
        RoutineBlock(
          id: 'tr-1',
          time: TimeOfDay(hour: 8, minute: 0),
          title: 'Pack & Flight Check-in',
          subtitle: '30m · Up Next',
          durationMinutes: 30,
          isUpNext: true,
        ),
        RoutineBlock(
          id: 'tr-2',
          time: TimeOfDay(hour: 18, minute: 0),
          title: 'Evening Walk & Stretch',
          subtitle: '30m · Light schedule',
          durationMinutes: 30,
        ),
      ],
    ),
  ];

  static List<CalendarEvent> calendarEvents() => const [
    CalendarEvent(
      id: 'evt-1',
      title: 'Design Review Sync',
      subtitle: '30m · Work Calendar',
      time: '11:00 AM',
      isVideoCall: true,
    ),
    CalendarEvent(
      id: 'evt-2',
      title: 'Dentist Checkup',
      subtitle: '45m · Personal',
      time: '03:30 PM',
      isVideoCall: false,
    ),
  ];

  static List<TodoItem> todos() => const [
    TodoItem(id: 'todo-1', title: 'Finalize Flutter Drift schema'),
    TodoItem(id: 'todo-2', title: 'Log groceries in Expense Tracker'),
    TodoItem(id: 'todo-3', title: 'Pick up dry cleaning before 6 PM'),
    TodoItem(id: 'todo-4', title: 'Pack gym bag for Push Day'),
    TodoItem(
      id: 'todo-5',
      title: 'Reply to Alex on PR feedback',
      isCompleted: true,
    ),
  ];

  static List<Account> accounts() => const [
    Account(id: 'acc-checking', name: 'Checking', balance: 18500),
    Account(id: 'acc-cash', name: 'Cash', balance: 2700),
    Account(id: 'acc-savings', name: 'Savings', balance: 24000),
  ];

  static List<Budget> budgets() => const [
    Budget(
      id: 'bud-dec',
      name: 'December Budget',
      subtitle: '7 days left · All expenses',
      limit: 15000,
      spent: 5700,
    ),
    Budget(
      id: 'bud-dining',
      name: 'Dining Out',
      subtitle: 'Category budget · Dec 1–31',
      limit: 4000,
      spent: 2480,
      categoryFilter: 'Dining',
    ),
  ];

  static List<ExpenseTransaction> transactions() => [
    ExpenseTransaction(
      id: 'tx-1',
      title: 'Shwapno Super Shop',
      category: 'Groceries',
      accountId: 'acc-checking',
      accountName: 'Checking',
      amount: 1850,
      type: TransactionType.expense,
      iconKey: 'shopping_bag',
      createdAt: DateTime(2026, 12, 1),
    ),
    ExpenseTransaction(
      id: 'tx-2',
      title: 'Monthly Gym',
      category: 'Subscription',
      accountId: 'acc-checking',
      accountName: 'Checking',
      amount: 1500,
      type: TransactionType.expense,
      iconKey: 'autorenew',
      createdAt: DateTime(2026, 12, 1),
    ),
    ExpenseTransaction(
      id: 'tx-3',
      title: 'Freelance Deposit',
      category: 'Freelance',
      accountId: 'acc-checking',
      accountName: 'Checking',
      amount: 25000,
      type: TransactionType.income,
      iconKey: 'south_west',
      createdAt: DateTime(2026, 12, 1),
    ),
    ExpenseTransaction(
      id: 'tx-4',
      title: 'North End Coffee',
      category: 'Dining',
      accountId: 'acc-cash',
      accountName: 'Cash',
      amount: 420,
      type: TransactionType.expense,
      iconKey: 'local_cafe',
      createdAt: DateTime(2026, 12, 1),
    ),
  ];

  static List<WorkoutRoutine> workouts() => const [
    WorkoutRoutine(
      id: 'push-day',
      name: 'Push Day',
      durationMinutes: 45,
      scheduledWeekdays: [DateTime.monday, DateTime.friday],
      exercises: [
        WorkoutExercise(name: 'Bench Press', target: '3 × 10 reps'),
        WorkoutExercise(name: 'Overhead Press', target: '3 × 10 reps'),
        WorkoutExercise(name: 'Incline Dumbbell Press', target: '3 × 12 reps'),
        WorkoutExercise(name: 'Lateral Raises', target: '4 × 15 reps'),
        WorkoutExercise(name: 'Tricep Pushdowns', target: '3 × 12 reps'),
      ],
    ),
    WorkoutRoutine(
      id: 'pull-day',
      name: 'Pull Day',
      durationMinutes: 40,
      scheduledWeekdays: [DateTime.tuesday, DateTime.saturday],
      exercises: [
        WorkoutExercise(name: 'Pull-Ups', target: '3 × 8 reps'),
        WorkoutExercise(name: 'Barbell Row', target: '3 × 8 reps'),
        WorkoutExercise(name: 'Lat Pulldown', target: '3 × 12 reps'),
        WorkoutExercise(name: 'Face Pulls', target: '3 × 15 reps'),
        WorkoutExercise(name: 'Hammer Curls', target: '3 × 12 reps'),
      ],
    ),
    WorkoutRoutine(
      id: 'core-mobility',
      name: 'Core & Mobility',
      durationMinutes: 20,
      scheduledWeekdays: [DateTime.wednesday, DateTime.sunday],
      exercises: [
        WorkoutExercise(
          name: 'Plank Hold',
          target: '45s holds',
          targetType: WorkoutTargetType.duration,
        ),
        WorkoutExercise(
          name: 'Hip Flexor Stretch',
          target: '45s holds',
          targetType: WorkoutTargetType.duration,
        ),
        WorkoutExercise(name: 'Dead Bug', target: '3 × 12 reps'),
        WorkoutExercise(
          name: 'Thoracic Rotations',
          target: '45s holds',
          targetType: WorkoutTargetType.duration,
        ),
      ],
    ),
  ];
}
