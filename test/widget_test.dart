import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:homebase/app.dart';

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

    // Add routine block
    await tester.tap(find.text('Add Block'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '07:00 PM');
    await tester.enterText(find.byType(TextField).at(1), 'Evening reading');
    await tester.tap(find.text('Save Block'));
    await tester.pumpAndSettle();
    expect(find.text('Evening reading'), findsOneWidget);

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
    expect(find.text('DND On'), findsOneWidget);

    await tester.tap(find.text('Short 5m'));
    await tester.pumpAndSettle();
    expect(find.text('05:00'), findsOneWidget);

    await tester.tap(find.text('Start Focus'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('04:58'), findsOneWidget);
    expect(find.text('Focusing...'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('Paused'), findsOneWidget);

    await tester.tap(find.byTooltip('Reset timer'));
    await tester.pumpAndSettle();
    expect(find.text('05:00'), findsOneWidget);

    // Toggle DND switch off
    await tester.tap(find.bySemanticsLabel('Toggle Do Not Disturb'));
    await tester.pumpAndSettle();
    expect(find.text('DND Off'), findsOneWidget);
  });

  testWidgets('Expense Tracker filters transactions and adds new expense', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Expense Tracker');
    expect(find.text(r'$12,505.00'), findsOneWidget);
    expect(find.text('Whole Foods Market'), findsOneWidget);

    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    expect(find.text('Freelance Deposit'), findsOneWidget);
    expect(find.text('Whole Foods Market'), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Add Expense'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Expense'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.widgetWithText(TextField, 'Merchant or title'),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Merchant or title'),
      'Trader Joes',
    );
    await tester.enterText(
      find.widgetWithText(TextField, '24.50'),
      '50',
    );
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Trader Joes'), findsOneWidget);
    expect(find.text(r'$12,455.00'), findsOneWidget);
  });

  testWidgets('Workout Tracker creates workout and opens active workout modal', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Workout Tracker');
    expect(find.text('3 of 4 Workouts'), findsOneWidget);
    expect(find.text('Push Day'), findsOneWidget);

    await tester.tap(find.text('New Workout'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Leg Day or HIIT Sprint'),
      'HIIT Sprint',
    );
    await tester.tap(find.text('Target Duration'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Workout'));
    await tester.pumpAndSettle();
    expect(find.text('HIIT Sprint'), findsOneWidget);

    await tester.tap(find.text('Push Day'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Workout Started'), findsOneWidget);
    expect(find.text('00:02'), findsOneWidget);

    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('4 of 4 Workouts'), findsOneWidget);
  });

  testWidgets('Settings switches theme preset and toggles 24-hour clock', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Settings & Themes');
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

    // Open Pomodoro bottom sheet to link a MyDay task
    await openDrawerAndTap(tester, 'Pomodoro Timer');
    await tester.ensureVisible(find.text('Finalize Flutter Drift schema'));
    await tester.tap(find.text('Finalize Flutter Drift schema'));
    await tester.pumpAndSettle();

    expect(find.text('Link Task from MyDay'), findsOneWidget);
    await tester.tap(find.text('Pack gym bag for Push Day'));
    await tester.pumpAndSettle();
    expect(find.text('Link Task from MyDay'), findsNothing);
    expect(find.text('Pack gym bag for Push Day'), findsOneWidget);

    // Open Settings bottom sheet for currency
    await openDrawerAndTap(tester, 'Settings & Themes');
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
    expect(find.text('3 of 4 Workouts'), findsOneWidget);

    await tester.tap(find.text('Push Day'));
    await tester.pump();
    expect(find.text('Workout Started'), findsOneWidget);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('4 of 4 Workouts'), findsOneWidget);
  });

  testWidgets('Settings toggles Dark and Light appearance modes cleanly', (
    tester,
  ) async {
    await pumpApp(tester);

    await openDrawerAndTap(tester, 'Settings & Themes');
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
    'MyDay supports swipe right to complete and swipe left to uncomplete on routine blocks and todos',
    (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('MyDay'));
      await tester.pumpAndSettle();

      // Daily Routine block: swipe right on Deep Work Sprint to complete
      final routineFinder = find.text('Deep Work Sprint');
      await tester.ensureVisible(routineFinder);
      await tester.pumpAndSettle();
      await tester.drag(routineFinder, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(find.text('90m · Completed'), findsOneWidget);

      // Swipe left on completed Deep Work Sprint to uncomplete
      await tester.drag(routineFinder, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(find.text('90m · Completed'), findsNothing);
      expect(find.text('90m · Up Next'), findsOneWidget);

      // Todo List: checkbox remains present, swipe right completes and swipe left uncompletes
      final todoFinder = find.text('Finalize Flutter Drift schema');
      await tester.ensureVisible(todoFinder);
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsWidgets);
      expect(find.text('4 left'), findsOneWidget);

      await tester.drag(todoFinder, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(find.text('3 left'), findsOneWidget);

      await tester.drag(todoFinder, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(find.text('4 left'), findsOneWidget);
    },
  );
}
