import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:homebase/app.dart';
import 'package:homebase/data/homebase_dependencies.dart';
import 'package:homebase/data/services/platform_services.dart';
import 'package:homebase/domain/models/routine_models.dart';
import 'package:homebase/ui/core/widgets/homebase_logo.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestCalendarService implements CalendarService {
  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<List<DeviceCalendar>> listCalendars() async => const [
    DeviceCalendar(
      id: 'c1',
      name: 'Work',
      accountName: 'work@example.com',
      colorValue: 0xFF1E88E5,
      isPrimary: true,
    ),
    DeviceCalendar(
      id: 'c2',
      name: 'Personal',
      accountName: 'me@example.com',
      colorValue: 0xFF43A047,
    ),
  ];

  @override
  Future<List<CalendarEvent>> fetchTodayEvents({
    List<String>? calendarIds,
    bool use24HourClock = false,
  }) async => const [
    CalendarEvent(
      id: 'e1',
      title: 'Team Standup',
      subtitle: '15m · Work',
      time: '10:00 AM',
      isVideoCall: true,
    ),
    CalendarEvent(
      id: 'e2',
      title: 'Lunch with Sam',
      subtitle: '45m · Personal',
      time: '01:00 PM',
    ),
    CalendarEvent(
      id: 'e3',
      title: 'Dentist',
      subtitle: '30m · Personal',
      time: '05:00 PM',
    ),
  ];
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    bool disableAnimations = false,
  }) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const app = HomeBaseApp();
    await tester.pumpWidget(
      disableAnimations
          ? const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: app,
            )
          : app,
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDrawerAndTap(WidgetTester tester, String label) async {
    await tester.tap(find.byIcon(Icons.menu).first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text(label)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Homepage renders blank-slate command cards and switches routine profile', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('HomeBase'), findsOneWidget);
    expect(find.byType(HomeBaseLogo), findsOneWidget);
    expect(find.text('Nothing scheduled yet'), findsOneWidget);
    expect(find.text('MyDay'), findsOneWidget);
    expect(find.text('Pomodoro'), findsOneWidget);
    expect(find.text('Workouts'), findsOneWidget);
    expect(find.text('Expense Tracker'), findsOneWidget);
    expect(find.text('My Routine'), findsOneWidget);
    expect(find.text('No accounts or budgets yet · Tap to set up'), findsOneWidget);

    // Create a second profile in MyDay so Homepage Switch cycles between them.
    await tester.tap(find.text('MyDay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Profile'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Deep Sprint Week'),
      'Weekend Reset',
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    await openDrawerAndTap(tester, 'Homepage');
    expect(find.text('Weekend Reset'), findsOneWidget);

    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    expect(find.text('My Routine'), findsOneWidget);
  });

  testWidgets('MyDay supports profile CRUD, block add/swipe/edit, and todo CRUD with reminders', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('MyDay'));
    await tester.pumpAndSettle();

    expect(find.text('My Routine'), findsWidgets);
    expect(find.text('No routine blocks in this profile.'), findsOneWidget);
    expect(find.text('No tasks left for today.'), findsOneWidget);

    // Pause routine
    await tester.tap(find.text('Pause Routine'));
    await tester.pumpAndSettle();
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('Resume Routine'), findsOneWidget);

    // Add routine block with time picker
    await tester.tap(find.text('Add Block'));
    await tester.pumpAndSettle();
    final timePickerBtn = find.byKey(const Key('add-block-time-picker'));
    expect(timePickerBtn, findsOneWidget);
    expect(
      find.descendant(of: timePickerBtn, matching: find.text('07:00 PM')),
      findsOneWidget,
    );
    await tester.tap(timePickerBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Evening reading'),
      'Evening reading',
    );
    await tester.tap(find.text('Save Block'));
    await tester.pumpAndSettle();
    expect(find.text('Evening reading'), findsOneWidget);
    expect(find.text('07:00 PM'), findsOneWidget);

    // Swipe right completes, swipe left uncompletes
    final blockFinder = find.text('Evening reading');
    await tester.drag(blockFinder, const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(find.text('30m · Completed'), findsOneWidget);
    await tester.drag(blockFinder, const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(find.text('30m · Completed'), findsNothing);

    // Tapping reminder bell with empty task shows validation error & stays closed.
    final draftBell = find.byKey(const Key('draft-todo-reminder-button'));
    await tester.ensureVisible(draftBell);
    await tester.pumpAndSettle();
    await tester.tap(draftBell);
    await tester.pumpAndSettle();
    expect(find.text('Enter a task name first'), findsOneWidget);
    expect(find.text('Set Reminder'), findsNothing);

    // Enter task name first, then set reminder and add task.
    final todoField = find.widgetWithText(TextField, 'Add a task for today...');
    await tester.ensureVisible(todoField);
    await tester.pumpAndSettle();
    await tester.enterText(todoField, 'Water plants');
    await tester.pumpAndSettle();
    expect(find.text('Enter a task name first'), findsNothing);

    await tester.tap(draftBell);
    await tester.pumpAndSettle();
    expect(find.text('Set Reminder'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clear-draft-reminder-button')), findsOneWidget);

    await tester.ensureVisible(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Water plants'), findsOneWidget);
    expect(find.text('1 left'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_active_outlined), findsOneWidget);

    // Tap the reminder label on the task to reopen & clear it
    await tester.tap(find.byIcon(Icons.notifications_active_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.notifications_active_outlined), findsNothing);

    // Create & rename & delete second profile
    await tester.ensureVisible(find.text('New Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Profile'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Deep Sprint Week'),
      'Travel Mode',
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Travel Mode'), findsWidgets);

    await tester.longPress(find.text('Travel Mode').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Profile Name'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Profile Name'),
      'Work Trip',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Work Trip'), findsWidgets);

    await tester.longPress(find.text('Work Trip').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Work Trip'), findsNothing);

    // Navigate back to Homepage via drawer and verify 1 left syncs
    await openDrawerAndTap(tester, 'Homepage');
    expect(find.text('1 left'), findsOneWidget);
  });

  testWidgets('Pomodoro switches modes, ticks countdown, links tasks, and toggles DND pill', (
    tester,
  ) async {
    await pumpApp(tester);

    // Add a todo in MyDay so Focusing On picker has a task to link.
    await tester.tap(find.text('MyDay'));
    await tester.pumpAndSettle();
    final todoField = find.widgetWithText(TextField, 'Add a task for today...');
    await tester.ensureVisible(todoField);
    await tester.pumpAndSettle();
    await tester.enterText(todoField, 'Pack gym bag');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await openDrawerAndTap(tester, 'Pomodoro Timer');
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Free Focus'), findsOneWidget);
    expect(find.text('Edit Timers'), findsOneWidget);

    // Pick task from Focusing On bottom sheet, while Free Focus remains available
    await tester.ensureVisible(find.text('Free Focus'));
    await tester.tap(find.text('Free Focus'));
    await tester.pumpAndSettle();
    expect(find.text('Free Focus'), findsWidgets);
    expect(find.text('TO-DO LIST'), findsOneWidget);
    await tester.tap(find.text('Pack gym bag'));
    await tester.pumpAndSettle();
    expect(find.text('Pack gym bag'), findsOneWidget);

    // Reopen Focusing On sheet -> Free Focus is still present and selectable
    await tester.ensureVisible(find.text('Pack gym bag'));
    await tester.tap(find.text('Pack gym bag'));
    await tester.pumpAndSettle();
    expect(find.text('Free Focus'), findsOneWidget);
    expect(find.text('TO-DO LIST'), findsOneWidget);
    await tester.tap(find.text('Free Focus'));
    await tester.pumpAndSettle();
    expect(find.text('Free Focus'), findsOneWidget);

    // Edit timers dialog updates Focus 25m -> 30m
    await tester.ensureVisible(find.byKey(const Key('edit-timers-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-timers-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('edit-focus-minutes-input')),
      '30',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Focus 30m'), findsOneWidget);
    expect(find.text('30:00'), findsOneWidget);

    await tester.ensureVisible(find.text('Short 5m'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Short 5m'));
    await tester.pumpAndSettle();
    expect(find.text('05:00'), findsOneWidget);

    // Starting opens fullscreen focus overlay and ticks countdown
    await tester.ensureVisible(find.text('Start Break'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Break'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('04:58'), findsOneWidget);
    expect(find.text('Keep Screen On'), findsOneWidget);
    expect(find.text('DND Off'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pomodoro-wakelock-button')));
    await tester.pumpAndSettle();
    expect(find.text('Screen Kept On'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pomodoro-dnd-button')));
    await tester.pumpAndSettle();
    expect(find.text('DND On'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Break Complete'), findsOneWidget);
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();

    expect(find.text('Session 2 of 4'), findsOneWidget);
    expect(find.text('30:00'), findsOneWidget);
  });

  testWidgets('Expense Tracker prompts for account first, then supports accounts, budgets, transfers, and transactions', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Expense Tracker');
    expect(find.text('৳0.00'), findsOneWidget);
    expect(find.text('No accounts yet · Tap + Account to get started'), findsOneWidget);
    expect(find.text('No budgets yet · Tap + New Budget to track monthly spending'), findsOneWidget);

    // Trying to add transaction before an account exists prompts Add an Account First
    await tester.ensureVisible(find.byKey(const Key('add-transaction-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-transaction-button')));
    await tester.pumpAndSettle();
    expect(find.text('Add an Account First'), findsOneWidget);
    await tester.tap(find.text('Add Account'));
    await tester.pumpAndSettle();

    // Create Checking (10000) and Cash (2000)
    await tester.enterText(
      find.byKey(const Key('new-account-name-input')),
      'Checking',
    );
    await tester.enterText(
      find.byKey(const Key('new-account-balance-input')),
      '10000',
    );
    await tester.tap(find.text('Add Account'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('add-account-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('new-account-name-input')),
      'Cash',
    );
    await tester.enterText(
      find.byKey(const Key('new-account-balance-input')),
      '2000',
    );
    await tester.tap(find.text('Add Account'));
    await tester.pumpAndSettle();
    expect(find.text('৳12,000.00'), findsOneWidget);

    // Add a multi-category budget and create a custom category directly in the dialog
    await tester.tap(find.text('New Budget'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('budget-name-input')),
      'Home Essentials',
    );
    await tester.enterText(
      find.byKey(const Key('budget-limit-input')),
      '5000',
    );
    await tester.tap(find.byKey(const Key('budget-add-category-chip')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('new-category-name-input')),
      'Utilities',
    );
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('budget-category-chip-Utilities')), findsOneWidget);
    await tester.tap(find.byKey(const Key('budget-category-chip-Groceries')));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.text('Create Budget'));
    await tester.pumpAndSettle();
    expect(find.text('Home Essentials'), findsOneWidget);
    expect(
      find.textContaining('Categories · Groceries, Utilities'),
      findsOneWidget,
    );

    // Tapping budget card does NOT open any transaction drawer
    await tester.tap(find.text('Home Essentials'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tx-title-input')), findsNothing);
    expect(find.text('Add Expense'), findsNothing);

    // Long-pressing budget card still opens budget actions dialog
    await tester.longPress(find.text('Home Essentials'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Budget'), findsOneWidget);
    expect(find.text('Delete Budget'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Log expense of 250 in Groceries and 150 in Utilities -> both count toward budget
    await tester.ensureVisible(find.byKey(const Key('add-transaction-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-transaction-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('tx-title-input')),
      'Shwapno Super Shop',
    );
    await tester.enterText(find.byKey(const Key('tx-amount-input')), '250');
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('add-transaction-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-transaction-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('tx-title-input')),
      'Electric Bill',
    );
    await tester.enterText(find.byKey(const Key('tx-amount-input')), '150');
    await tester.tap(find.text('Utilities').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Shwapno Super Shop'), findsOneWidget);
    expect(find.text('Electric Bill'), findsOneWidget);
    expect(find.text('৳400 spent'), findsOneWidget);
    expect(find.text('৳11,600.00'), findsOneWidget);

    // Transfer 1000 from Checking -> Cash
    await tester.ensureVisible(find.text('Checking'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Checking'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Account'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('transfer-amount-input')),
      '1000',
    );
    await tester.ensureVisible(find.byKey(const Key('transfer-funds-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer-funds-button')));
    await tester.pumpAndSettle();

    expect(find.text('৳11,600.00'), findsOneWidget);
    await tester.ensureVisible(find.text('Transfers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transfers'));
    await tester.pumpAndSettle();
    expect(find.text('Transfer to Cash'), findsOneWidget);
  });

  testWidgets('Workout Tracker creates splits/exercises, runs timers & sets, and edits tracked logs', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Workout Tracker');
    expect(find.text('0 out of 0 Workouts'), findsOneWidget);
    expect(
      find.text('No workout splits yet · Tap New Workout to create your first split'),
      findsOneWidget,
    );

    // Create a duration split (Core -> Plank Hold 45s)
    await tester.tap(find.text('New Workout'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Leg Day'),
      'Core',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Incline Dumbbell Press'),
      'Plank Hold',
    );
    await tester.tap(find.text('Target Duration'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add to Split'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Split'));
    await tester.pumpAndSettle();

    expect(find.text('Core'), findsOneWidget);
    expect(find.text('0 out of 1 Workout'), findsOneWidget);

    // Start Plank Hold -> radial timer ticks down -> Finish
    await tester.tap(find.text('Core'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plank Hold').last);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const Key('workout-radial-timer')), findsOneWidget);
    expect(find.byKey(const Key('keep-display-on-button')), findsOneWidget);
    expect(find.text('Keep Display On'), findsOneWidget);
    expect(find.byKey(const Key('workout-chime-toggle-button')), findsOneWidget);
    expect(find.text('00:43'), findsOneWidget);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();

    expect(find.text('1 out of 1 Workout'), findsOneWidget);
    expect(find.text('1 done'), findsOneWidget);

    // Add reps-based split Push Day -> Bench Press
    await tester.tap(find.text('New Workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Create Split').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Leg Day'),
      'Push Day',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Incline Dumbbell Press'),
      'Bench Press',
    );
    await tester.tap(find.text('Target Reps'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add to Split'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Split'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Push Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Push Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bench Press').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-sets-panel')), findsOneWidget);
    await tester.tap(find.byKey(const Key('workout-set-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('2 out of 2 Workouts'), findsOneWidget);
  });

  testWidgets('Settings switches theme, exports backup JSON, and resets to blank slate', (
    tester,
  ) async {
    await pumpApp(tester);

    // Add a todo in MyDay first so we can verify Reset Data wipes it.
    await tester.tap(find.text('MyDay'));
    await tester.pumpAndSettle();
    final todoField = find.widgetWithText(TextField, 'Add a task for today...');
    await tester.ensureVisible(todoField);
    await tester.pumpAndSettle();
    await tester.enterText(todoField, 'Persisted task');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Persisted task'), findsOneWidget);

    await openDrawerAndTap(tester, 'Settings');
    expect(find.text('Forest Sage'), findsOneWidget);
    expect(find.text('Terracotta'), findsOneWidget);

    await tester.tap(find.text('Terracotta'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Toggle 24-hour clock'));
    await tester.pumpAndSettle();

    const backupChannel = MethodChannel('com.homebase.homebase/backup');
    String? savedFileName;
    String? savedContent;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(backupChannel, (call) async {
      if (call.method == 'saveBackupFile') {
        final args = Map<Object?, Object?>.from(call.arguments as Map);
        savedFileName = args['fileName'] as String?;
        savedContent = args['content'] as String?;
        return true;
      }
      if (call.method == 'pickBackupFile') {
        return null;
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(backupChannel, null);
    });

    // Export backup directly to JSON file without displaying raw JSON dialog
    await tester.ensureVisible(find.text('Export Backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export Backup'));
    await tester.pumpAndSettle();
    expect(find.text('Full Backup JSON'), findsNothing);
    expect(find.text('Copy JSON'), findsNothing);
    expect(savedFileName, endsWith('.json'));
    expect(savedContent, isNotNull);
    final exportedMap = jsonDecode(savedContent!) as Map<String, dynamic>;
    expect(exportedMap['app'], 'HomeBase');
    expect(find.text('Backup file saved'), findsOneWidget);

    // Import backup picks file directly without showing JSON input dialog
    await tester.ensureVisible(find.text('Import Backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import Backup'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-backup-json-input')), findsNothing);

    // Dismiss snackbar before tapping Reset Data at the bottom of the screen
    ScaffoldMessenger.of(
      tester.element(find.text('Reset Data')),
    ).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // Reset Data wipes to blank slate
    await tester.ensureVisible(find.text('Reset Data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset Data'));
    await tester.pumpAndSettle();
    expect(find.text('Reset HomeBase Data?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Reset Data'),
      ),
    );
    await tester.pumpAndSettle();

    // Verify MyDay todo was wiped
    await openDrawerAndTap(tester, 'MyDay');
    expect(find.text('Persisted task'), findsNothing);
    expect(find.text('No tasks left for today.'), findsOneWidget);
  });

  testWidgets('Settings Import Backup restores full persisted backup via UI', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late HomeBaseDependencies deps;
    late HomeBaseViewModels vms;
    late String backupJson;

    await tester.runAsync(() async {
      deps = await HomeBaseDependencies.inMemory();
      vms = await deps.createHydratedViewModels();
      vms.myDay.addTodo('Restored Task');
      await vms.flushAll();
      backupJson = await deps.backupService.exportBackupJson();
      await deps.resetAll();
      await vms.reloadAll();
    });

    await tester.pumpWidget(HomeBaseApp(dependencies: deps, viewModels: vms));
    await tester.pumpAndSettle();
    expect(vms.myDay.todos, isEmpty);

    const backupChannel = MethodChannel('com.homebase.homebase/backup');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(backupChannel, (call) async {
      if (call.method == 'pickBackupFile') {
        return backupJson;
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(backupChannel, null);
    });

    await openDrawerAndTap(tester, 'Settings');
    await tester.ensureVisible(find.text('Import Backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import Backup'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-backup-json-input')), findsNothing);
    expect(find.text('Restore Backup?'), findsOneWidget);
    await tester.tap(find.text('Restore'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(vms.myDay.todos.map((t) => t.title), ['Restored Task']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      vms.dispose();
      await deps.dispose();
    });
  }, timeout: const Timeout(Duration(seconds: 15)));

  testWidgets('Reduced motion navigates cleanly without delays', (tester) async {
    await pumpApp(tester, disableAnimations: true);

    await tester.ensureVisible(find.text('Workouts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Workouts'));
    await tester.pumpAndSettle();
    expect(find.text('0 out of 0 Workouts'), findsOneWidget);
  });

  testWidgets('Shell clears Android 3-button bottom navigation bar inset', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 96);
    addTearDown(tester.view.resetPadding);

    await pumpApp(tester);

    final bottomY =
        tester.getBottomLeft(find.byKey(const Key('shell-content-host'))).dy;
    expect(bottomY, lessThanOrEqualTo(844.0 - 48.0));
  });

  testWidgets('MyDay collapses multiple calendar events behind Show N more toggle', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late HomeBaseDependencies deps;
    late HomeBaseViewModels vms;
    await tester.runAsync(() async {
      deps = await HomeBaseDependencies.inMemory(
        calendarService: _TestCalendarService(),
      );
      vms = await deps.createHydratedViewModels();
      vms.settings.toggleCalendarSync(true);
      await vms.myDay.syncCalendarEvents(
        connected: true,
        selectedCalendarIds: null,
        use24HourClock: false,
      );
      await vms.flushAll();
    });

    await tester.pumpWidget(HomeBaseApp(dependencies: deps, viewModels: vms));
    await tester.pumpAndSettle();

    await tester.tap(find.text('MyDay'));
    await tester.pumpAndSettle();

    // First event visible, remaining 2 hidden behind "Show 2 more"
    expect(find.text('Team Standup'), findsOneWidget);
    expect(find.text('Lunch with Sam'), findsNothing);
    expect(find.text('Dentist'), findsNothing);
    expect(find.text('Show 2 more'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('toggle-more-events-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-more-events-button')));
    await tester.pumpAndSettle();

    expect(find.text('Lunch with Sam'), findsOneWidget);
    expect(find.text('Dentist'), findsOneWidget);
    expect(find.text('Show less'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      vms.dispose();
      await deps.dispose();
    });
  }, timeout: const Timeout(Duration(seconds: 15)));

  testWidgets('Forms show inline validation errors and Settings shows Timer Chime Sound row', (
    tester,
  ) async {
    await pumpApp(tester);

    // MyDay empty block & empty todo validation
    await tester.tap(find.text('MyDay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Block'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a block title'), findsOneWidget);

    await tester.ensureVisible(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a task name'), findsOneWidget);

    // Pomodoro Edit Timers validation
    await openDrawerAndTap(tester, 'Pomodoro Timer');
    await tester.ensureVisible(find.byKey(const Key('edit-timers-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-timers-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('edit-focus-minutes-input')),
      '0',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Focus must be between 1 and 120 minutes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Expense Tracker empty account validation
    await openDrawerAndTap(tester, 'Expense Tracker');
    await tester.tap(find.byKey(const Key('add-account-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Account'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an account name'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Workout Tracker empty split & exercise validation + Chime On toggle
    await openDrawerAndTap(tester, 'Workout Tracker');
    await tester.tap(find.text('New Workout'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add to Split'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Split'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a split name'), findsOneWidget);
    expect(find.text('Enter an exercise name'), findsOneWidget);

    // Settings Background Reminders, Timer Chime Sound row & Auto DND default false
    await openDrawerAndTap(tester, 'Settings');
    expect(find.byKey(const Key('background-reminders-row')), findsOneWidget);
    expect(find.text('Background Reminders'), findsOneWidget);
    expect(find.text('Timer Chime Sound'), findsOneWidget);
    expect(find.text('Default device chime'), findsOneWidget);
  });
}
