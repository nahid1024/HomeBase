import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:homebase/app.dart';
import 'package:homebase/ui/core/widgets/homebase_logo.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const HomeBaseApp());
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

  testWidgets('Homepage renders all command cards and switches routine profile', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('HomeBase'), findsOneWidget);
    expect(find.byType(HomeBaseLogo), findsOneWidget);
    expect(find.text('Deep Work Sprint'), findsOneWidget);
    expect(find.text('Design Review Sync'), findsOneWidget);
    expect(find.text('MyDay'), findsOneWidget);
    expect(find.text('Pomodoro'), findsOneWidget);
    expect(find.text('Workouts'), findsOneWidget);
    expect(find.text('Expense Tracker'), findsOneWidget);
    expect(find.text('Weekday Focus'), findsOneWidget);

    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    expect(find.text('Weekend Reset'), findsOneWidget);
  });

  testWidgets('MyDay supports profile switch, pause, block add, and todo CRUD', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('MyDay'));
    await tester.pumpAndSettle();

    expect(find.text('Weekday Focus'), findsWidgets);
    expect(find.text('4 left'), findsOneWidget);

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

    // Add todo and verify remaining count increments to 5 left
    final todoField = find.widgetWithText(TextField, 'Add a task for today...');
    await tester.ensureVisible(todoField);
    await tester.pumpAndSettle();
    await tester.enterText(todoField, 'Water plants');
    await tester.ensureVisible(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Water plants'), findsOneWidget);
    expect(find.text('5 left'), findsOneWidget);

    // Navigate back to Homepage via drawer and verify 5 left syncs
    await openDrawerAndTap(tester, 'Homepage');
    expect(find.text('5 left'), findsOneWidget);
  });

  testWidgets('Pomodoro switches modes, ticks countdown, and toggles DND pill', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Pomodoro Timer');
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Edit Timers'), findsOneWidget);
    expect(find.text('25m focus · 5m short · 15m long'), findsOneWidget);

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
    expect(find.text('30m focus · 5m short · 15m long'), findsOneWidget);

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
    expect(find.text('Remaining'), findsOneWidget);
    expect(find.text('Keep Screen On'), findsOneWidget);
    expect(find.text('DND On'), findsOneWidget);

    // Toggle Keep Screen On and DND inside overlay
    await tester.tap(find.byKey(const Key('pomodoro-wakelock-button')));
    await tester.pumpAndSettle();
    expect(find.text('Screen Kept On'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pomodoro-dnd-button')));
    await tester.pumpAndSettle();
    expect(find.text('DND Off'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);

    // Finish shows next-session suggestion dialog -> Exit advances session
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Break Complete'), findsOneWidget);
    expect(find.text('Focus (30m)'), findsOneWidget);
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();

    expect(find.text('Session 2 of 4'), findsOneWidget);
    expect(find.text('30:00'), findsOneWidget);
  });

  testWidgets('Expense Tracker filters transactions and adds new expense', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Expense Tracker');
    expect(find.text('৳45,200.00'), findsOneWidget);
    expect(find.text('Shwapno Super Shop'), findsOneWidget);

    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    expect(find.text('Freelance Deposit'), findsOneWidget);
    expect(find.text('Shwapno Super Shop'), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('add-transaction-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-transaction-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('tx-title-input')),
      'Trader Joes',
    );
    await tester.enterText(
      find.byKey(const Key('tx-amount-input')),
      '50',
    );
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Trader Joes'), findsOneWidget);
    expect(find.text('৳45,150.00'), findsOneWidget);
  });

  testWidgets('Workout Tracker creates split/exercise, picks exercise, and runs smart timer', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Workout Tracker');
    expect(find.text('3 out of 28 Workouts'), findsOneWidget);
    expect(find.text('WORKOUT SPLITS'), findsOneWidget);
    expect(find.text("TODAY'S COMPLETED WORKOUTS"), findsOneWidget);
    expect(find.text('No completed workouts yet today.'), findsOneWidget);
    expect(find.text('Push Day'), findsOneWidget);

    // Create a new split + exercise via New Workout form
    await tester.tap(find.text('New Workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Create Split').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Leg Day'),
      'Leg Day',
    );
    // Toggle off today's preselected weekday and select Mon + Thu
    final todayKey = Key('split-day-${DateTime.now().weekday}');
    await tester.tap(find.byKey(todayKey));
    await tester.tap(find.byKey(const Key('split-day-1')));
    await tester.tap(find.byKey(const Key('split-day-4')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Incline Dumbbell Press'),
      'Bulgarian Split Squat',
    );
    await tester.tap(find.text('Target Duration'));
    await tester.pumpAndSettle();
    final durationPickerBtn = find.byKey(
      const Key('workout-duration-picker-button'),
    );
    expect(durationPickerBtn, findsOneWidget);
    await tester.ensureVisible(durationPickerBtn);
    await tester.pumpAndSettle();
    await tester.tap(durationPickerBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('3').last);
    await tester.tap(find.text('0').last);
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(find.text('1m 30s'), findsOneWidget);

    await tester.tap(find.text('Add to Split'));
    await tester.pumpAndSettle();

    expect(find.text('Leg Day'), findsOneWidget);
    expect(find.text('Bulgarian Split Squat'), findsOneWidget);
    expect(find.text('1 exercise'), findsOneWidget);
    expect(find.textContaining('Target:'), findsNothing);
    expect(find.text('Mon, Thu'), findsOneWidget);
    expect(find.text('3 out of 30 Workouts'), findsOneWidget);

    // Add a reps-based exercise to Push Day using Sets x Reps controls
    await tester.ensureVisible(find.text('New Workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Push Day').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Incline Dumbbell Press'),
      'Weighted Dips',
    );
    await tester.tap(find.text('Target Reps'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('stepper-inc-Sets')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stepper-inc-Sets')));
    await tester.enterText(
      find.byKey(const Key('workout-reps-input')),
      '14',
    );
    await tester.ensureVisible(find.text('Add to Split'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Split'));
    await tester.pumpAndSettle();

    // Tap Push Day split -> opens Exercise Picker -> verify 4 x 14 reps + stopwatch on Bench Press
    await tester.ensureVisible(find.text('Push Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Push Day'));
    await tester.pumpAndSettle();
    expect(find.text('SELECT EXERCISE'), findsOneWidget);
    expect(find.text('Weighted Dips'), findsOneWidget);
    expect(find.text('4 × 14 reps'), findsOneWidget);
    expect(find.text('Bench Press'), findsWidgets);

    await tester.tap(find.text('Bench Press').last);
    await tester.pumpAndSettle();
    expect(find.text('Workout Started'), findsOneWidget);
    expect(find.byKey(const Key('workout-sets-panel')), findsOneWidget);
    expect(find.byKey(const Key('workout-radial-timer')), findsNothing);
    expect(find.byKey(const Key('keep-display-on-button')), findsNothing);
    expect(find.text('Elapsed'), findsNothing);
    expect(find.text('Pause'), findsNothing);
    expect(find.text('LOG SETS & REPS'), findsOneWidget);
    expect(find.text('0/3 · 0/30 reps'), findsOneWidget);

    await tester.tap(find.byKey(const Key('workout-set-inc-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-set-1')));
    await tester.pumpAndSettle();
    expect(find.text('1/3 · 11/30 reps'), findsOneWidget);

    await tester.tap(find.byKey(const Key('workout-add-set-button')));
    await tester.pumpAndSettle();
    expect(find.text('1/4 · 11/30 reps'), findsOneWidget);

    await tester.tap(find.byKey(const Key('workout-set-remove-4')));
    await tester.pumpAndSettle();
    expect(find.text('1/3 · 11/30 reps'), findsOneWidget);

    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('4 out of 32 Workouts'), findsOneWidget);

    // Tap Core & Mobility -> select Plank Hold -> 45s countdown radial timer ticks down + Keep Display On works
    await tester.ensureVisible(find.text('Core & Mobility'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Core & Mobility'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plank Hold').last);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Workout Started'), findsOneWidget);
    expect(find.byKey(const Key('workout-radial-timer')), findsOneWidget);
    expect(find.byKey(const Key('workout-sets-panel')), findsNothing);
    expect(find.text('Remaining'), findsOneWidget);
    expect(find.text('00:43'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);

    final keepAwakeBtn = find.byKey(const Key('keep-display-on-button'));
    expect(keepAwakeBtn, findsOneWidget);
    expect(find.byIcon(Icons.light_mode_outlined), findsOneWidget);
    await tester.tap(keepAwakeBtn);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.light_mode), findsOneWidget);

    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('5 out of 32 Workouts'), findsOneWidget);

    // Completed workouts section at the end records both sessions
    final completedSection = find.byKey(
      const Key('completed-workouts-section'),
    );
    await tester.ensureVisible(completedSection);
    await tester.pumpAndSettle();
    expect(find.text('2 done'), findsOneWidget);
    expect(
      find.descendant(
        of: completedSection,
        matching: find.text('Bench Press'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: completedSection,
        matching: find.text('Plank Hold'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: completedSection,
        matching: find.text('1/3 sets · 11 reps'),
      ),
      findsOneWidget,
    );

    // Long-press tracked Bench Press log -> Edit Tracked Workout -> mark Set 2 done with 11 reps
    final loggedBenchPress = find.descendant(
      of: completedSection,
      matching: find.text('Bench Press'),
    );
    await tester.ensureVisible(loggedBenchPress);
    await tester.pumpAndSettle();
    await tester.longPress(loggedBenchPress);
    await tester.pumpAndSettle();
    expect(find.text('TRACKED WORKOUT'), findsOneWidget);
    await tester.tap(find.text('Edit Tracked Workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-tracked-set-inc-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-tracked-set-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: completedSection,
        matching: find.text('2/3 sets · 22 reps'),
      ),
      findsOneWidget,
    );

    // Long-press tracked Plank Hold -> Edit Tracked Workout -> update duration to 1m
    final loggedPlankHold = find.descendant(
      of: completedSection,
      matching: find.text('Plank Hold'),
    );
    await tester.ensureVisible(loggedPlankHold);
    await tester.pumpAndSettle();
    await tester.longPress(loggedPlankHold);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Tracked Workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-tracked-duration-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('00').last);
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: completedSection,
        matching: find.text('01:00'),
      ),
      findsOneWidget,
    );

    // Long-press tracked Plank Hold -> Delete Tracked Workout -> decrements done & weekly count
    await tester.longPress(loggedPlankHold);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Tracked Workout'));
    await tester.pumpAndSettle();
    expect(loggedPlankHold, findsNothing);
    expect(find.text('1 done'), findsOneWidget);
    expect(find.text('4 out of 32 Workouts'), findsOneWidget);
  });

  testWidgets('Settings switches theme preset and toggles 24-hour clock', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Settings');
    expect(find.text('Forest Sage'), findsOneWidget);
    expect(find.text('Terracotta'), findsOneWidget);

    await tester.tap(find.text('Terracotta'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Toggle 24-hour clock'));
    await tester.pumpAndSettle();

    await openDrawerAndTap(tester, 'Homepage');
    final clockText =
        tester.widget<Text>(find.byKey(const Key('live-clock-text'))).data ??
        '';
    expect(clockText.contains('AM') || clockText.contains('PM'), isFalse);
  });

  testWidgets('Shell clears Android 3-button bottom navigation bar inset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    tester.view.padding = const FakeViewPadding(bottom: 96);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    await tester.pumpWidget(const HomeBaseApp());
    await tester.pumpAndSettle();

    final bottomY =
        tester.getBottomLeft(find.byKey(const Key('shell-content-host'))).dy;
    expect(bottomY, lessThanOrEqualTo(844.0 - 48.0));
  });

  testWidgets('Bottom sheet and expandable inline forms animate and resolve cleanly', (
    tester,
  ) async {
    await pumpApp(tester);

    // Open Pomodoro bottom sheet to pick from Daily Routine or To-Do List
    await openDrawerAndTap(tester, 'Pomodoro Timer');
    await tester.ensureVisible(find.text('Finalize Flutter Drift schema'));
    await tester.tap(find.text('Finalize Flutter Drift schema'));
    await tester.pumpAndSettle();

    expect(find.text('DAILY ROUTINE'), findsOneWidget);
    expect(find.text('TO-DO LIST'), findsOneWidget);
    await tester.ensureVisible(find.text('Pack gym bag for Push Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pack gym bag for Push Day'));
    await tester.pumpAndSettle();
    expect(find.text('DAILY ROUTINE'), findsNothing);
    expect(find.text('Pack gym bag for Push Day'), findsOneWidget);

    // Open Settings bottom sheet for currency
    await openDrawerAndTap(tester, 'Settings');
    await tester.ensureVisible(find.text('Primary Currency'));
    await tester.tap(find.text('Primary Currency'));
    await tester.pumpAndSettle();
    expect(find.text('EUR (€)'), findsOneWidget);
    await tester.tap(find.text('EUR (€)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('EUR (€)'), findsOneWidget);
  });

  testWidgets('Reduced motion navigates and opens modals cleanly without delays', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: HomeBaseApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Workouts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Workouts'));
    await tester.pumpAndSettle();
    expect(find.text('3 out of 28 Workouts'), findsOneWidget);

    await tester.tap(find.text('Push Day'));
    await tester.pumpAndSettle();
    expect(find.text('SELECT EXERCISE'), findsOneWidget);
    await tester.tap(find.text('Bench Press').last);
    await tester.pumpAndSettle();
    expect(find.text('Workout Started'), findsOneWidget);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('4 out of 28 Workouts'), findsOneWidget);
  });

  testWidgets('Settings toggles Dark and Light appearance modes cleanly', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Settings');
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    final darkContext = tester.element(find.text('Settings'));
    expect(Theme.of(darkContext).brightness, Brightness.dark);
    expect(
      Theme.of(darkContext).colorScheme.surface,
      const Color(0xFF111413),
    );
    expect(find.text('Dark Mode'), findsOneWidget);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();

    final lightContext = tester.element(find.text('Settings'));
    expect(Theme.of(lightContext).brightness, Brightness.light);
    expect(find.text('Light Mode'), findsOneWidget);
  });

  testWidgets(
    'MyDay supports swipe delay, long-press actions, profile deletion, and removes click-to-complete',
    (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('MyDay'));
      await tester.pumpAndSettle();

      // Edit & delete icons are hidden by default
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);

      // Click-to-complete is removed on routine block & todo text
      final routineFinder = find.text('Deep Work Sprint');
      await tester.ensureVisible(routineFinder);
      await tester.pumpAndSettle();
      await tester.tap(routineFinder);
      await tester.pumpAndSettle();
      expect(find.text('90m · Up Next'), findsOneWidget);
      expect(find.text('90m · Completed'), findsNothing);

      // Swipe right on Daily Routine block completes after settle delay
      await tester.drag(routineFinder, const Offset(200, 0));
      await tester.pump();
      expect(find.text('90m · Completed'), findsNothing); // delayed until settle
      await tester.pumpAndSettle();
      expect(find.text('90m · Completed'), findsOneWidget);

      // Swipe left on completed Daily Routine block uncompletes after settle delay
      await tester.drag(routineFinder, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(find.text('90m · Completed'), findsNothing);
      expect(find.text('90m · Up Next'), findsOneWidget);

      // Long-press routine block reveals edit & delete buttons
      await tester.longPress(routineFinder);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Edit Deep Work Sprint'), findsOneWidget);
      expect(find.byTooltip('Delete Deep Work Sprint'), findsOneWidget);

      // Todo List: checkbox remains and works, text tap does not toggle, swipe works
      final todoFinder = find.text('Finalize Flutter Drift schema');
      await tester.ensureVisible(todoFinder);
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsWidgets);
      expect(find.text('4 left'), findsOneWidget);

      await tester.tap(todoFinder);
      await tester.pumpAndSettle();
      expect(find.text('4 left'), findsOneWidget);

      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.text('3 left'), findsOneWidget);

      await tester.drag(todoFinder, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(find.text('4 left'), findsOneWidget);

      await tester.drag(todoFinder, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(find.text('3 left'), findsOneWidget);

      // Long-press todo reveals edit & delete, delete + undo restores item
      await tester.longPress(todoFinder);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Edit task'), findsOneWidget);
      expect(find.byTooltip('Delete task'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete task'));
      await tester.pumpAndSettle();
      expect(find.text('Finalize Flutter Drift schema'), findsNothing);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Finalize Flutter Drift schema'), findsOneWidget);

      // Composer reminder bell button beside "Add a task for today..."
      final draftBell = find.byKey(const Key('draft-todo-reminder-button'));
      await tester.ensureVisible(draftBell);
      await tester.pumpAndSettle();
      expect(draftBell, findsOneWidget);
      expect(find.byIcon(Icons.notifications_none_outlined), findsOneWidget);

      await tester.tap(draftBell);
      await tester.pumpAndSettle();
      expect(find.text('Set Reminder'), findsOneWidget);
      expect(
        find.byKey(const Key('reminder-date-picker-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('reminder-time-picker-button')),
        findsOneWidget,
      );

      // Open Google Clock dial time picker from reminder dialog
      await tester.tap(find.byKey(const Key('reminder-time-picker-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Save draft reminder and verify preview time appears
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Today, 07:00 PM'), findsOneWidget);

      // Add task with the reminder attached
      await tester.enterText(
        find.widgetWithText(TextField, 'Add a task for today...'),
        'Pay electricity bill',
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.text('Pay electricity bill'), findsOneWidget);
      expect(find.text('Today, 07:00 PM'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_active_outlined), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none_outlined), findsOneWidget);

      // Tap the reminder time on the task to reopen & clear it
      await tester.tap(find.text('Today, 07:00 PM'));
      await tester.pumpAndSettle();
      expect(find.text('Clear'), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('Today, 07:00 PM'), findsNothing);

      // Long-press profile chip opens Edit / Delete actions menu
      final travelChip = find.text('Travel Mode');
      await tester.ensureVisible(travelChip);
      await tester.pumpAndSettle();
      await tester.longPress(travelChip);
      await tester.pumpAndSettle();
      expect(find.text('Edit Profile Name'), findsOneWidget);
      expect(find.text('Delete Profile'), findsOneWidget);

      await tester.tap(find.text('Edit Profile Name'));
      await tester.pumpAndSettle();
      expect(find.text('Rename Routine Profile'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Profile Name'),
        'Work Trip',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Work Trip'), findsOneWidget);
      expect(find.text('Travel Mode'), findsNothing);

      // Long-press profile chip -> Delete Profile -> confirmation dialog
      final weekendChip = find.text('Weekend Reset');
      await tester.ensureVisible(weekendChip);
      await tester.pumpAndSettle();
      await tester.longPress(weekendChip);
      await tester.pumpAndSettle();
      expect(find.text('Edit Profile Name'), findsOneWidget);
      expect(find.text('Delete Profile'), findsOneWidget);
      await tester.tap(find.text('Delete Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Delete "Weekend Reset"?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Weekend Reset'), findsNothing);
    },
  );

  testWidgets(
    'Workout Tracker supports long-press editing and deleting splits and exercises',
    (tester) async {
      await pumpApp(tester);

      await tester.ensureVisible(find.text('Workouts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Workouts'));
      await tester.pumpAndSettle();

      expect(find.text('3 out of 28 Workouts'), findsOneWidget);

      // Long-press Push Day split card -> Split Options
      await tester.longPress(find.text('Push Day'));
      await tester.pumpAndSettle();
      expect(find.text('SPLIT OPTIONS'), findsOneWidget);
      expect(find.text('Edit Split'), findsOneWidget);
      expect(find.text('Delete Split'), findsOneWidget);

      // Tap Edit Split -> rename, toggle Wednesday, edit Bench Press reps -> Save Changes
      await tester.tap(find.text('Edit Split'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Split'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('edit-split-name-input')),
        'Upper Push',
      );
      await tester.tap(find.byKey(const Key('edit-split-day-3')));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Edit Bench Press'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Workout'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('edit-workout-reps-input')),
        '15',
      );
      await tester.tap(find.text('Save Workout'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Upper Push'), findsOneWidget);
      expect(find.text('Push Day'), findsNothing);
      expect(find.text('3 out of 33 Workouts'), findsOneWidget);

      // Tap Upper Push -> opens SELECT EXERCISE with updated 3 x 15 reps
      await tester.tap(find.text('Upper Push'));
      await tester.pumpAndSettle();
      expect(find.text('SELECT EXERCISE'), findsOneWidget);
      expect(find.text('3 × 15 reps'), findsOneWidget);

      // Long-press Overhead Press -> Workout Options -> Edit Workout -> Target Duration 1m
      await tester.longPress(find.text('Overhead Press').last);
      await tester.pumpAndSettle();
      expect(find.text('WORKOUT OPTIONS'), findsOneWidget);
      expect(find.text('Edit Workout'), findsOneWidget);
      expect(find.text('Delete Workout'), findsOneWidget);

      await tester.tap(find.text('Edit Workout'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Target Duration'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('edit-workout-duration-picker-button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').last);
      await tester.tap(find.text('00').last);
      await tester.tap(find.text('Set'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Workout'));
      await tester.pumpAndSettle();

      // Open picker refreshes live with 1m target
      expect(find.text('1m'), findsOneWidget);

      // Long-press Overhead Press again -> Delete Workout -> updates live
      await tester.longPress(find.text('Overhead Press').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Workout'));
      await tester.pumpAndSettle();
      expect(find.text('Overhead Press'), findsNothing);

      // Close picker -> verify split exercise count decremented from 5 to 4
      // (both Upper Push and Core & Mobility now show "4 exercises")
      await tester.tap(find.byTooltip('Close exercise list'));
      await tester.pumpAndSettle();
      expect(find.text('4 exercises'), findsNWidgets(2));

      // Long-press Pull Day -> Delete Split -> removes split & updates weekly total
      await tester.ensureVisible(find.text('Pull Day'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Pull Day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Split'));
      await tester.pumpAndSettle();

      expect(find.text('Pull Day'), findsNothing);
      expect(find.text('4 exercises'), findsNWidgets(2));
      expect(find.text('3 out of 20 Workouts'), findsOneWidget);
    },
  );

  testWidgets(
    'Pomodoro supports restarting active session and restarting 4-session cycle',
    (tester) async {
      await pumpApp(tester);

      await openDrawerAndTap(tester, 'Pomodoro Timer');
      expect(find.text('Session 1 of 4'), findsOneWidget);

      // Configure Focus duration to 20 minutes
      await tester.ensureVisible(find.byKey(const Key('edit-timers-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-timers-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('edit-focus-minutes-input')),
        '20',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('20:00'), findsOneWidget);

      // Start Focus overlay and tick 2 seconds
      await tester.ensureVisible(find.text('Start Focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start Focus'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('19:58'), findsOneWidget);

      // Restart while running -> resets to 20:00, stays open & running
      await tester.tap(find.byKey(const Key('pomodoro-overlay-restart-button')));
      await tester.pumpAndSettle();
      expect(find.text('20:00'), findsOneWidget);
      expect(find.text('Remaining'), findsOneWidget);
      expect(find.text('Pause'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('19:59'), findsOneWidget);

      // Pause then restart -> resets to 20:00 and stays ready without ticking
      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pomodoro-overlay-restart-button')));
      await tester.pumpAndSettle();
      expect(find.text('20:00'), findsOneWidget);
      expect(find.text('Ready'), findsOneWidget);
      expect(find.text('Start'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('20:00'), findsOneWidget);

      // Minimize overlay, switch to Short Break, skip twice -> Session 2 of 4 / Short Break
      await tester.tap(find.byTooltip('Minimize focus timer'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Short 5m'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Short 5m'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Skip to next session'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Skip to next session'));
      await tester.pumpAndSettle();
      expect(find.text('Session 2 of 4'), findsOneWidget);
      expect(find.text('05:00'), findsOneWidget);

      // Restart Cycle next to Session X of 4 -> Session 1 of 4 Focus 20:00
      await tester.tap(find.byKey(const Key('pomodoro-restart-cycle-button')));
      await tester.pumpAndSettle();
      expect(find.text('Session 1 of 4'), findsOneWidget);
      expect(find.text('Start Focus'), findsOneWidget);
      expect(find.text('20:00'), findsOneWidget);

      // Advance to Session 4 of 4 Focus (6 skips) -> Finish -> Restart Cycle in popup
      for (int i = 0; i < 6; i++) {
        await tester.tap(find.byTooltip('Skip to next session'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Session 4 of 4'), findsOneWidget);
      expect(find.text('Start Focus'), findsOneWidget);

      await tester.tap(find.text('Start Focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();

      expect(find.text('4 Sessions Complete!'), findsOneWidget);
      final finishRestartCycleBtn = find.byKey(
        const Key('pomodoro-finish-restart-cycle-button'),
      );
      expect(finishRestartCycleBtn, findsOneWidget);
      await tester.tap(finishRestartCycleBtn);
      await tester.pumpAndSettle();

      expect(find.text('4 Sessions Complete!'), findsNothing);
      expect(find.text('Session 1 of 4'), findsOneWidget);
      expect(find.text('Start Focus'), findsOneWidget);
      expect(find.text('20:00'), findsOneWidget);
    },
  );

  testWidgets(
    'Expense Tracker supports accounts transfer, budget/tx long-press edit & delete, and custom categories',
    (tester) async {
      await pumpApp(tester);

      await openDrawerAndTap(tester, 'Expense Tracker');

      // Tap Dining Out budget card -> opens Add Expense sheet with Dining preselected (no Income toggle)
      await tester.ensureVisible(find.text('Dining Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dining Out'));
      await tester.pumpAndSettle();
      expect(find.text('Add Expense'), findsOneWidget);
      expect(find.text('Income'), findsOneWidget); // background filter pill only, not sheet tab

      // Add custom category Utilities via + Add category chip
      await tester.ensureVisible(find.byKey(const Key('add-category-chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-category-chip')));
      await tester.pumpAndSettle();
      expect(find.text('New Category'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('new-category-name-input')),
        'Utilities',
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.text('Utilities'), findsOneWidget);

      // Long-press Transport chip -> Delete Category? -> Delete removes chip
      await tester.longPress(find.text('Transport'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Category?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Transport'), findsNothing);

      // Save expense under Utilities (৳200) -> updates net balance (45200 - 200 = 45000)
      await tester.enterText(
        find.byKey(const Key('tx-title-input')),
        'DESCO Bill',
      );
      await tester.enterText(find.byKey(const Key('tx-amount-input')), '200');
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('DESCO Bill'), findsOneWidget);
      expect(find.text('৳45,000.00'), findsOneWidget);

      // Long-press Shwapno Super Shop -> Edit Transaction -> change amount to 2000 -> Save
      await tester.ensureVisible(find.text('Shwapno Super Shop'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Shwapno Super Shop'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Transaction'), findsOneWidget);
      await tester.tap(find.text('Edit Transaction'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('tx-amount-input')), '2000');
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('৳44,850.00'), findsOneWidget);

      // Long-press Shwapno Super Shop -> Delete Transaction -> refunds 2000 -> 46850
      await tester.longPress(find.text('Shwapno Super Shop'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Transaction'));
      await tester.pumpAndSettle();
      expect(find.text('Shwapno Super Shop'), findsNothing);
      expect(find.text('৳46,850.00'), findsOneWidget);

      // Long-press Checking account -> Edit Account -> transfer 1000 to Cash
      await tester.ensureVisible(find.text('Checking'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Checking'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Account'), findsOneWidget);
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

      // Net balance stays 46,850.00 while Transfers filter shows Checking -> Cash
      expect(find.text('৳46,850.00'), findsOneWidget);
      await tester.ensureVisible(find.text('Transfers'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transfers'));
      await tester.pumpAndSettle();
      expect(find.text('Transfer to Cash'), findsOneWidget);
      expect(find.text('Checking → Cash'), findsOneWidget);

      // Long-press Dining Out budget -> Edit Budget -> rename to Food & Drinks -> Delete Budget
      await tester.ensureVisible(find.text('Dining Out'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Dining Out'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Budget'), findsOneWidget);
      await tester.tap(find.text('Edit Budget'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('budget-name-input')),
        'Food & Drinks',
      );
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();
      expect(find.text('Food & Drinks'), findsOneWidget);

      await tester.longPress(find.text('Food & Drinks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Budget'));
      await tester.pumpAndSettle();
      expect(find.text('Food & Drinks'), findsNothing);
    },
  );
}
