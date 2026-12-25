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
          time: '07:30 AM',
          title: 'Morning Mobility & Coffee',
          subtitle: '30m · Completed',
          durationMinutes: 30,
          isCompleted: true,
        ),
        RoutineBlock(
          id: 'blk-2',
          time: '09:30 AM',
          title: 'Deep Work Sprint',
          subtitle: '90m · Up Next',
          durationMinutes: 90,
          isUpNext: true,
        ),
        RoutineBlock(
          id: 'blk-3',
          time: '01:00 PM',
          title: 'Lunch & Walk',
          subtitle: '45m · Daily recurring',
          durationMinutes: 45,
        ),
        RoutineBlock(
          id: 'blk-4',
          time: '05:30 PM',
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
          time: '09:00 AM',
          title: 'Slow Coffee & Journal',
          subtitle: '45m · Up Next',
          durationMinutes: 45,
          isUpNext: true,
        ),
        RoutineBlock(
          id: 'wk-2',
          time: '11:30 AM',
          title: 'Grocery & Meal Prep',
          subtitle: '60m · Weekend recurring',
          durationMinutes: 60,
        ),
        RoutineBlock(
          id: 'wk-3',
          time: '04:00 PM',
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
          time: '08:00 AM',
          title: 'Pack & Flight Check-in',
          subtitle: '30m · Up Next',
          durationMinutes: 30,
          isUpNext: true,
        ),
        RoutineBlock(
          id: 'tr-2',
          time: '06:00 PM',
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
    Account(id: 'acc-checking', name: 'Checking', balance: 3420),
    Account(id: 'acc-cash', name: 'Cash', balance: 185),
    Account(id: 'acc-savings', name: 'Savings', balance: 8900),
  ];

  static List<Budget> budgets() => const [
    Budget(
      id: 'bud-dec',
      name: 'December Budget',
      subtitle: '7 days left · All expenses',
      limit: 2000,
      spent: 760,
    ),
    Budget(
      id: 'bud-dining',
      name: 'Dining Out',
      subtitle: 'Category budget · Dec 1–31',
      limit: 300,
      spent: 185,
      categoryFilter: 'Dining',
    ),
  ];

  static List<ExpenseTransaction> transactions() => const [
    ExpenseTransaction(
      id: 'tx-1',
      title: 'Whole Foods Market',
      category: 'Groceries',
      accountName: 'Checking',
      amount: 84.50,
      type: TransactionType.expense,
      iconKey: 'shopping_bag',
    ),
    ExpenseTransaction(
      id: 'tx-2',
      title: 'Monthly Gym',
      category: 'Subscription',
      accountName: 'Checking',
      amount: 45.00,
      type: TransactionType.subscription,
      iconKey: 'autorenew',
    ),
    ExpenseTransaction(
      id: 'tx-3',
      title: 'Freelance Deposit',
      category: 'Income',
      accountName: 'Checking',
      amount: 1200.00,
      type: TransactionType.income,
      iconKey: 'south_west',
    ),
    ExpenseTransaction(
      id: 'tx-4',
      title: 'Blue Bottle Coffee',
      category: 'Dining',
      accountName: 'Cash',
      amount: 6.75,
      type: TransactionType.expense,
      iconKey: 'local_cafe',
    ),
  ];

  static List<WorkoutRoutine> workouts() => const [
    WorkoutRoutine(
      id: 'wo-push',
      name: 'Push Day',
      exerciseCount: 6,
      durationMinutes: 45,
      targetLabel: '3 × 10 reps',
      targetType: WorkoutTargetType.reps,
      exercises: ['Bench Press', 'Overhead Press', '+4 more'],
      isToday: true,
    ),
    WorkoutRoutine(
      id: 'wo-pull',
      name: 'Pull Day',
      exerciseCount: 5,
      durationMinutes: 40,
      targetLabel: '3 × 8 reps',
      targetType: WorkoutTargetType.reps,
      exercises: ['Pull-Ups', 'Barbell Row', '+3 more'],
    ),
    WorkoutRoutine(
      id: 'wo-core',
      name: 'Core & Mobility',
      exerciseCount: 4,
      durationMinutes: 20,
      targetLabel: '45s holds',
      targetType: WorkoutTargetType.duration,
      exercises: ['Plank Hold', 'Hip Flexor Stretch'],
    ),
  ];
}
