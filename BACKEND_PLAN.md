# HomeBase — Backend & Persistence Plan

This document outlines HomeBase's existing UI pages, the data and operations each screen requires, and the stack preferences, conventions, and architectural rules already established in the codebase.

---

## 1. Existing UI Pages & Data Requirements

All screens are currently wired in `lib/app.dart` using `ChangeNotifier` ViewModels seeded with in-memory data (`HomeBaseSeedData`).

### 1.1 Homepage (`lib/ui/features/homepage/views/homepage_view.dart`)
- **Role:** Read-only command dashboard aggregating live summaries from all other ViewModels.
- **Data Read:**
  - `SettingsViewModel.settings`: `use24HourClock`, `currencySymbol`.
  - `MyDayViewModel`: `activeProfile`, `isPaused`, `nextRoutineBlock`, `nextCalendarEvent`, `remainingTodosCount`, `completedTodosCount`, `totalTodosCount`, `events.length`.
  - `PomodoroViewModel.state`: `remainingSeconds`, `isRunning`, `dndEnabled`.
  - `WorkoutViewModel`: `todayWorkout` (first split matching `DateTime.now().weekday`, or fallback).
  - `ExpenseViewModel`: `primaryBudget` (first budget in list).
- **Actions:** `MyDayViewModel.cycleProfile()`, navigate to any feature screen.
- **Backend Needs:** None of its own — stays reactive as long as underlying feature repositories/ViewModels persist and emit updates.

### 1.2 MyDay (`lib/ui/features/myday/views/myday_view.dart` & `MyDayViewModel`)
- **Models (`lib/domain/models/routine_models.dart`):**
  - `RoutineProfile`: `id`, `name`, `blocks` (`List<RoutineBlock>`).
  - `RoutineBlock`: `id`, `time` (`TimeOfDay` / `minutesSinceMidnight`), `title`, `subtitle`, `durationMinutes`, `isCompleted`, `isUpNext`.
  - `CalendarEvent`: `id`, `title`, `subtitle`, `time`, `isVideoCall`.
  - `TodoItem`: `id`, `title`, `isCompleted`, `reminder` (`DateTime?`).
- **State & Operations:**
  - Active routine profile selection (`activeProfileIndex`, `isPaused`), add/rename/delete profile (minimum 1 profile retained).
  - Routine blocks: add/edit (with Google Clock `TimeOfDay` picker, sorted chronologically), delete, swipe-to-complete / swipe-to-undo.
  - To-dos: add with optional `DateTime? reminder`, edit title, toggle completion via checkbox or swipe, update/clear reminder, delete with undo.
- **Backend / Platform Needs:**
  - Persist profiles, blocks, and to-dos locally; reset `RoutineBlock.isCompleted` at day rollover.
  - Local scheduled notifications for `TodoItem.reminder`.
  - Real calendar integration (Google Calendar / Android CalendarProvider) for `CalendarEvent` when `calendarSyncConnected` is enabled.

### 1.3 Pomodoro Timer (`lib/ui/features/pomodoro/views/pomodoro_view.dart` & `PomodoroViewModel`)
- **Models (`lib/domain/models/pomodoro_models.dart`):**
  - `PomodoroState`: `mode` (`focus` | `shortBreak` | `longBreak`), `focusMinutes`, `shortBreakMinutes`, `longBreakMinutes`, `remainingSeconds`, `isRunning`, `hasCompletedSession`, `sessionIndex` (`1..4`), `totalSessions` (`4`), `dndEnabled`, `chimeEnabled`, `linkedTaskTitle`, `linkedTaskSubtitle`, `linkedTaskBadge`, `linkedTaskType` (`todo` | `routine` | `workout`).
- **Cross-Screen Data Read:** Reads incomplete `RoutineBlock`s and incomplete `TodoItem`s from `MyDayViewModel` for the **Focusing On** bottom sheet picker.
- **State & Operations:**
  - Mode switching, start/pause/resume, active-session restart, cycle reset (`Session 1 of 4` + `Focus`), editable durations (`Focus 1–120m`, `Short 1–60m`, `Long 1–90m`), DND & chime toggles, post-session transition.
- **Backend / Platform Needs:**
  - Persist user duration presets, `dndEnabled`, `chimeEnabled`, `sessionIndex`, and linked target.
  - Optional session history log (completed focus sessions per day/week).
  - Android audio chime playback on completion, optional foreground service/notification for active background countdowns, and Android Notification Policy (`ACCESS_NOTIFICATION_POLICY`) integration for DND.

### 1.4 Expense Tracker (`lib/ui/features/expenses/views/expense_tracker_view.dart` & `ExpenseViewModel`)
- **Models (`lib/domain/models/expense_models.dart`):**
  - `Account`: `id`, `name`, `balance`.
  - `Budget`: `id`, `name`, `subtitle`, `limit`, `spent`, `categoryFilter` (`null` = all expenses, else category name).
  - `ExpenseTransaction`: `id`, `title`, `category`, `accountName`, `toAccountName` (`String?`, used for transfers), `amount`, `type` (`expense` | `income` | `transfer`), `iconKey`.
  - Category lists: `expenseCategories` (`['Groceries', 'Dining', 'Subscription', 'Transport']`) and `incomeCategories` (`['Salary', 'Freelance', 'Gift', 'Other']`).
- **State & Operations:**
  - Filters: active account chip filter + type filter (`all` | `expense` | `income` | `transfer`).
  - Accounts: add, rename/edit balance (propagating renames to transactions), delete, and atomic `transferFunds` between accounts (adjusting both balances and recording a `transfer` transaction).
  - Budgets: add/edit/delete; automatic `spent` adjustment on matching expenses and reversal on transaction edits/deletions.
  - Transactions: add/edit/delete with atomic reconciliation across `Account.balance` and `Budget.spent`.
  - Categories: add custom categories and delete categories (keeping `>= 1` per kind).
- **Backend / Platform Needs:**
  - Relational SQLite/Drift tables with ACID transactions for balance, budget, and transaction/transfer updates.
  - Monthly/cycle budget rollover logic and dated transaction timestamps (currently seed transactions have no `createdAt` date field).

### 1.5 Workout Tracker (`lib/ui/features/workouts/views/workout_tracker_view.dart` & `WorkoutViewModel`)
- **Models (`lib/domain/models/workout_models.dart`):**
  - `WorkoutRoutine` (split): `id`, `name`, `durationMinutes`, `exercises` (`List<WorkoutExercise>`), `scheduledWeekdays` (`1..7` Mon–Sun).
  - `WorkoutExercise`: `name`, `target`, `targetType` (`reps` | `duration`).
  - `CompletedWorkoutLog`: `id`, `splitName`, `exerciseName`, `target`, `elapsedSeconds`, `completedAt` (`DateTime`), `completedSets`, `totalSets`, `totalReps`, `setLogs` (`List<({int reps, bool done})>?`).
- **State & Operations:**
  - Weekly counter (`completedThisWeek out of weeklyTotalWorkouts`, where total sums `scheduledWeekdays.length * exercises.length`) + `streakDays`.
  - Splits & exercises: create split with weekday schedule, add/edit/delete exercises (`Sets × Reps` or duration), edit/delete splits.
  - Active session: radial countdown timer (duration exercises) or timer-free **Log Sets & Reps** tracker (per-set done toggle, rep steppers, add/remove set).
  - Completed logs: save on finish, press-and-hold to edit logged sets/reps or duration, or delete (decrementing `completedThisWeek`).
- **Backend / Platform Needs:**
  - Relational storage for splits, ordered exercises, weekday schedules, and historical `CompletedWorkoutLog` + set entries.
  - Compute `completedThisWeek` and `streakDays` dynamically from persisted `CompletedWorkoutLog.completedAt` history instead of fixed initial counters (`3` completed, `4`-day streak).

### 1.6 Settings (`lib/ui/features/settings/views/settings_view.dart` & `SettingsViewModel`)
- **Models (`lib/domain/models/app_settings.dart`):**
  - `AppSettings`: `themeId` (6 `HomeBaseThemeId` presets), `themeMode` (`system` | `light` | `dark`), `defaultRoutineProfile`, `use24HourClock`, `calendarSyncConnected`, `autoDnd`, `currencyCode` (default `'BDT'`), `currencySymbol` (default `'৳'`).
- **Operations:**
  - Persist all preferences immediately; update `MyDayViewModel` when changing default profile.
  - Export JSON backup snapshot (`exportBackupJson`) and Reset All Data (`onResetAll`).
- **Backend / Platform Needs:**
  - Persist settings locally (key-value prefs or `settings` table).
  - Extend `exportBackupJson` into a full backup/restore serializer (currently exports settings + item counts rather than full records).

---

## 2. Stack Preferences, Conventions & Decided Rules

### Architectural & Code Rules Already Established
- **Layered MVVM Structure:**
  - `lib/domain/models/`: Immutable `@immutable` value classes with `copyWith`.
  - `lib/data/repositories/`: Data source boundary (currently `HomeBaseSeedData`; designed so ViewModels can inject repository interfaces without changing UI widgets).
  - `lib/ui/features/<feature>/`: `view_models/` (`ChangeNotifier`) + `views/` (stateless/stateful presentation).
- **UI Package Rule:** Always import `package:material_ui/material_ui.dart` — **never** `package:flutter/material.dart`.
- **Android-First Target:** Package ID `com.homebase.homebase`, Dart SDK `^3.14.0`, edge-to-edge UI with safe bottom navigation bar clearance, custom `MethodChannel("com.homebase.homebase/display")` in `MainActivity.kt` for `FLAG_KEEP_SCREEN_ON`.
- **UX Rules:** No haptic feedback (`HapticFeedback`), Calm & Fluid motion tokens (`AppMotion`) respecting `MediaQuery.disableAnimationsOf`, native Android `MaterialPageRoute` transitions, compact action/confirmation dialogs with content-tiered edit dialogs (`AppTokens`).
- **Build Convention:** Release APKs on macOS Apple Silicon are built with `flutter build apk --release --no-tree-shake-icons` to avoid `font-subset` crashes.

### Recommended Backend / Persistence Stack
- **Local-First Database — Drift (SQLite):**
  - Fits the relational nature of Profiles/Blocks, Accounts/Budgets/Transactions/Transfers, and Workout Splits/Exercises/SetLogs (and aligns with the app's existing seed task *"Finalize Flutter Drift schema"*).
  - Supports reactive `Stream`s, migrations, and atomic database transactions (critical for Expense Tracker transfers and budget reconciliation).
- **Settings & Lightweight State — `shared_preferences` (or a single-row Drift settings table):**
  - Persists `AppSettings` (`themeId`, `themeMode`, `currencyCode`, `use24HourClock`, flags) and active Pomodoro duration presets synchronously on startup.
- **Native Android Integrations (Phase 2):**
  - `flutter_local_notifications` + timezone scheduling for To-Do reminders and Pomodoro completion alerts.
  - Platform channels / packages for Android DND (`NotificationManager`) and Google Calendar / device calendar read access.
- **Optional Remote Sync / Backup (Phase 3):**
  - Offline-first remains primary; add full JSON import/export first, then optional remote sync (e.g., Supabase/Postgres or encrypted Drive backup) synced via repository adapters.
