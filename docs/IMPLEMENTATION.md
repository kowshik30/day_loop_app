# DayLoop implementation checklist and policies

- [x] Offline Android Flutter application, five preserved navigation tabs, onboarding and themes.
- [x] Drift/SQLite schema, transactional history, UUID identity, indexes, versioned migrations.
- [x] Task operations, categories, Top 3, subtasks, recurrence, skip, closure and carry-forward.
- [x] Reusable lists, independent task checklists, historical snapshots and focus activity.
- [x] Shared analytics, weighted rates, streaks, achievements and reflections.
- [x] Native state-aware AlarmManager scheduling, actions, reconciliation and diagnostics.
- [x] PDF/XLSX history reports, SAF file operations, local versioned backup/restore.
- [x] Setup, notification limitations, export policies and source-level verification.
- [ ] Physical-device acceptance verification (not executed at user request).

## Architecture
Feature-first presentation with Riverpod application state; repositories own mutation rules;
Drift executes parameterized SQL in transactions. SQL schema is explicit instead of generated
Dart tables, so no build_runner step is needed. Android reads the same committed SQLite database
in a private reminders process. Receiver callbacks run there directly; foreground and
WorkManager calls reach it through a short-lived bound service. WAL + busy timeout protect concurrent readers/writers.

Local day keys are device-local ISO yyyy-MM-dd; absolute event timestamps use UTC ISO strings.
Changing timezone changes future scheduling, never historical planned-day keys.

## Analytics contract
Every planned task instance remains in the denominator, including cancelled, deleted (soft
deleted), and rescheduled instances. Only completed status contributes to the numerator.
Moving creates a linked independent instance and a rescheduled source history record.
Checklist items never count as tasks. Zero-task days have rate zero and are not successful.
Skipped and inactive days pause streaks; unfinished active historical days break them.
An unfinished current day does not break yesterday's ongoing streak until the day ends.

## Scheduling state transitions
Each alarm evaluates local date, active days, vacation, skip, quiet hours, snooze, settings,
pending count and completed count. Morning repeats only for zero-task days. Check-ins require
pending tasks. End-of-day repeats while pending, and appreciation is persisted once per day
only when every originally planned instance is completed. Deferred WorkManager reconciles
periodically; AlarmManager handles time-sensitive triggers. Exact access is optional.
Task/settings mutations reconcile alarms after committing. Midnight generates recurrence,
optionally carries tasks, and schedules the new day. Native maintenance works while Flutter
is closed. Notification actions never ambiguously complete every task: completion opens the
pending list for explicit selection. Move-to-tomorrow is the explicitly labelled bulk action.
