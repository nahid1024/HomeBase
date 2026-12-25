# HomeBase — Personal Command Center

**HomeBase** is a Flutter Android productivity and personal management application that brings daily routines, tasks, Pomodoro focus sessions, personal finance tracking, and workout logging together in a calm, editorial Material 3 interface.

---

## Features

### 1. Homepage (Command Center)
- **Live Clock & Date Header:** Displays real-time clock (12-hour or 24-hour format) alongside the active routine profile status badge and quick **Switch** action.
- **Unified Overview Cards:** At-a-glance summaries for **MyDay** (up-next routine block, calendar events, and to-do progress bar), **Pomodoro** (remaining focus time and DND status), **Workouts** (today's scheduled split), and **Expense Tracker** (primary budget remaining), each navigating straight to its screen.

### 2. MyDay (Daily Routine & To-Do List)
- **Routine Profiles:** Switch between profiles (`Weekday Focus`, `Weekend Reset`, `Travel Mode`), add custom profiles, and **press and hold** any profile chip to rename or delete it.
- **Daily Routine Timeline:** Pause or resume your routine, add or edit routine blocks with a native Google Clock-style time picker (`showTimePicker`), and keep blocks automatically sorted chronologically.
- **Calm Elastic Swipe Gestures:** Swipe right to complete or swipe left to uncomplete both routine blocks and to-do items with smooth settle-delayed strikethrough (plus checkboxes retained on to-dos). Press and hold any routine block or to-do item to reveal its edit and delete controls.
- **Task Reminders:** Attach optional date and time reminders directly from the **Set Reminder** bell beside `"Add a task for today..."` (or tap an existing reminder badge to update or clear it).

### 3. Pomodoro Timer
- **3-Mode Segmented Switcher:** Switch smoothly between `Focus`, `Short Break`, and `Long Break` with editable minute durations via **Edit Timers**.
- **Focus Target Linker:** Tap **Focusing On** to pick an active task from either your **Daily Routine** or **To-Do List** inside a bottom sheet.
- **Full-Screen Focus Overlay:** Radial countdown ring with **Keep Screen On** (Android `FLAG_KEEP_SCREEN_ON` wake lock), **DND On/Off** pill toggles, **Restart** (`replay`) button to reset the active countdown while staying in the overlay, **Pause / Start / Resume**, and **Finish** suggestions.
- **4-Session Cycle Controls:** Track `Session X of 4`, reset anytime with the **Restart Cycle** button beside the session counter, or start a fresh cycle directly from the completion popup when a 4-session cycle finishes.

### 4. Expense Tracker
- **Accounts & Net Balance (`BDT ৳` default + multi-currency):** View live net balance and filter transactions by account (`Checking`, `Cash`, `Savings`, or custom accounts). Add accounts via `+ Account`, or **press and hold** any account chip to edit details, delete it, or **Transfer to Another Account** (automatically logging a transfer entry and updating both balances).
- **Budgets:** Create category-specific or all-expense budgets via `+ New Budget`. Color-coded progress bars show `< 50%`, `>= 50%`, and `over` budget states. Tap any budget card to quickly log an expense for that category, or **press and hold** to edit or delete the budget.
- **Transactions & Customizable Categories:** Filter by `All`, `Expenses`, `Income`, or `Transfers`. Tap **Add Transaction** to open the bottom sheet with `Expense` / `Income` tabs, custom category creation (`+ Add category`), **press-and-hold category deletion**, and **press-and-hold Edit / Delete** on existing transactions with automatic account balance and budget reconciliation.

### 5. Workout Tracker
- **Weekly Progress & Scheduled Splits:** Tracks completed workouts against weekly scheduled exercise volume (`3 out of 28 Workouts`). Organize exercises into splits (`Push Day`, `Pull Day`, `Core & Mobility`) with repeating weekday pills (`M–S`) and exercise counts.
- **Structured Workout Builder:** Create splits or add exercises with numeric `Sets × Reps` steppers or a Google Clock-style circular duration keypad (`hh mm ss`). **Press and hold** any split card or exercise inside `SELECT EXERCISE` to edit or delete it.
- **Smart Active Workout Overlay:**
  - **Duration Exercises:** Full-screen radial countdown timer with **Keep Display On**, **Pause / Restart / Resume**, and **Finish**.
  - **Sets & Reps Exercises:** Dedicated, timer-free **LOG SETS & REPS** tracker with per-set completion toggles, `-`/`+` rep steppers, remove set, `+ Add Set`, and live rep-volume progress bar.
- **Today's Completed Workouts:** Logs finished sessions at the bottom of the screen (`1/3 sets · 11 reps` or elapsed time). **Press and hold** any tracked entry to edit its logged sets/reps or duration, or delete it.

### 6. Settings & Visual Customization
- **6 Curated Themes & Adaptive Appearance:** Choose from **Forest Sage**, **Terracotta**, **Crisp Cobalt**, **Ochre Ink**, **Blush Rose**, and **Sunlit Lemon**, with **System**, **Light**, and **Dark** modes.
- **Preferences & Data Tools:** Toggle 12h/24h clock, Calendar sync, Auto-DND, primary currency (`BDT ৳`, `USD $`, `EUR €`, `GBP £`, `JPY ¥`), default routine profile, view a JSON backup snapshot, or reset all data.

---

## UX & Platform Highlights

- **Calm & Fluid Motion:** Deliberate decelerated transitions (`AppMotion`), reduced-motion support (`MediaQuery.disableAnimationsOf`), and native Android `MaterialPageRoute` page transitions without jittery bounce.
- **Content-Proportional Dialogs:** Action/confirmation dialogs remain compact, while single-field, single-column, and multi-column edit dialogs scale cleanly (`340px`, `380px`, `440px` max width).
- **Android Integration:** Edge-to-edge system bar styling with safe 3-button bottom navigation bar clearance, custom adaptive Android launcher icon (`mipmap-anydpi-v26`) and house logo (`assets/images/homebase_logo.png`), and native `MethodChannel("com.homebase.homebase/display")` wake-lock control in [`MainActivity.kt`](android/app/src/main/kotlin/com/homebase/homebase/MainActivity.kt).

---

## Project Structure

```text
lib/
├── app.dart                        # Root MaterialApp, themes, and AppViewModel wiring
├── main.dart                       # App entry point
├── data/
│   └── repositories/
│       └── homebase_seed_data.dart # Initial profiles, workouts, budgets, accounts & transactions
├── domain/
│   └── models/                     # Immutable models (routines, pomodoro, expenses, workouts, settings)
└── ui/
    ├── core/
    │   ├── motion/                 # Calm & Fluid motion tokens, dialog/sheet routes & animated widgets
    │   ├── platform/               # Native Android DisplayWakeLock MethodChannel bridge
    │   ├── theme/                  # 6 color presets, typography, and spacing/dialog tokens
    │   ├── utils/                  # Currency, duration, clock, and weekday formatters
    │   └── widgets/                # AppBar, Drawer, Card, Switch, Logo, ProgressBar, StatusBadge
    └── features/
        ├── shell/                  # Responsive navigation drawer & bottom inset clearance shell
        ├── homepage/               # Command Center dashboard
        ├── myday/                  # Daily Routine & To-Do List views & view model
        ├── pomodoro/               # Pomodoro timer & fullscreen focus overlay
        ├── expenses/               # Accounts, budgets, transfers, and transaction sheet
        ├── workouts/               # Splits, sets/reps logger, radial timer, and tracked logs
        └── settings/               # Appearance, preferences, backup snapshot, and reset
test/
└── widget_test.dart                # End-to-end widget & interaction test suite
```

---

## Getting Started

### Prerequisites
- Flutter SDK (`^3.14.0` Dart SDK, Android toolchain / JDK configured for Android builds)
- Connected Android device or emulator (`adb`)

### Useful Commands

```bash
# Install dependencies
flutter pub get

# Run static analysis
flutter analyze

# Run the widget test suite
flutter test

# Run on a connected Android device or emulator
flutter run

# Build a release APK (disable icon tree-shaking on macOS Apple Silicon if font-subset aborts)
flutter build apk --release --no-tree-shake-icons
```
