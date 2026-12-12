# Notification setup and reliability

Android 7.0 / API 24 minimum; compile SDK 37; Java 17; AGP 9.1.1.
Dependencies are locked in pubspec.lock. flutter_local_notifications 23.0.4 requires
compile SDK 37 and AGP 9.1.1. Native WorkManager 2.10.1 performs deferred reconciliation.

Release builds load `android/app/proguard-rules.pro` to preserve the constructors used
reflectively by Room, WorkManager input mergers and DayLoop's reconciliation worker.
Without the Room constructor rule, R8 can remove `WorkDatabase_Impl.<init>()`, causing
`InitializationProvider` to crash before Flutter opens. A reported device crash and the
existing release `usage.txt` confirmed this failure. The keep-rule correction has not
been rebuilt or verified on-device in this session.

1. Finish or skip onboarding. Settings → Allow notifications requests POST_NOTIFICATIONS
   on Android 13+. Declining permission does not block tasks, lists, history or exports.
2. Optional Settings → Precise reminder access opens Android's SCHEDULE_EXACT_ALARM
   special-access page. The app never requests restricted USE_EXACT_ALARM.
3. Select enabled check-ins, reminder intervals, active days, quiet hours and vacation.
4. Settings → Notification diagnostics shows permission state, timezone, battery
   restriction status, actual next alarm times, exact/inexact scheduling mode, the last
   scheduling failure and recent receiver logs. Recalculate reminders retries scheduling.
   Test notification is an explicit user action.

## Scheduling
`NotificationScheduler.kt` runs in the private `:reminders` process and owns one AlarmManager PendingIntent per trigger, replaces
existing alarms on reconciliation, and persists delivery/snooze/appreciation markers.
`NotificationTiming.kt` selects the next eligible local date and time. When today's reminder
is already delivered or unnecessary, the next active day is armed instead of relying solely
on midnight rollover. Consumed alarms reconcile in a finally block even when delivery is
skipped, early or snoozed. Transient native failures arrange a five-minute recovery alarm;
Android may defer it under the same operating-system scheduling policies.
`NotificationRuleEngine.kt` queries current committed tasks and daily settings at delivery.
Morning repeats only when no planned task exists; check-ins require pending tasks; review
repeats until resolution. Completed checklists never inflate counts. Appreciation requires
every planned task to be completed, and is recorded once per local date. Cancellation and
rescheduling can resolve pending reminders without qualifying a day for appreciation.
Blocked channels are recorded as failed deliveries with an interval before retry, avoiding
rapid alarm loops. Reflection reminders are suppressed after a reflection has
been saved and remain independent of the end-of-day check-in toggle.

Flutter local notifications supplies permission support and the foreground diagnostic
notification. The background receiver uses Android NotificationCompat directly, avoiding a
headless Flutter engine and evaluating SQLite before display. Channels exist for daily
planning, progress check-ins, pending reminders, achievements and weekly summaries.
Sound/vibration choices use separate channel variants because Android channel behavior is
immutable after creation. Users retain final control over channels in Android Settings.
No Do Not Disturb access, foreground service or continuous polling is used.

The receiver handles boot, application update, wall-clock/timezone changes and exact-access
grants. Foreground resume reconciles permission changes. An inexact midnight alarm performs
local rollover and recurrence generation; periodic WorkManager work is a recovery path,
not a precision promise. The foreground midnight Timer refreshes only the visible UI;
background reliability does not depend on it. Recurrence generates due occurrences up to
today, keyed by template UUID and planned local date. Resuming a paused series starts from
the resume date. Monthly rules clamp to the month's last valid day.

Snooze applies to today's routine reminders. Skip pauses today's routines while retaining
history. Moving to tomorrow in the notification is a bulk pending-task action. Completion
actions open pending tasks for explicit selection; they do not guess which task was done.
Task notes and checklist contents never appear in routine notifications.

## Platform limits
- Android force-stop prevents alarms and work until the user opens DayLoop again.
- Doze, revoked permissions, manufacturer restrictions and battery saver may delay delivery.
- Denied exact access uses `setAndAllowWhileIdle`; precise delivery is not guaranteed.
- A powered-off device cannot deliver at the requested time. On boot, relevant current-day
  reminders reconcile; DayLoop never retroactively sends a queue of prior-day reminders.
- Repeated alarms obey Android idle quotas and can be batched by the operating system.
- System restrictions can postpone midnight maintenance. Reconciliation repairs it on the
  next allowed callback or application resume, preserving planned dates and source history.
- Bundled report fonts cover Latin, Greek and Cyrillic plus common symbols; unsupported
  scripts and emoji require adding an appropriately licensed local font fallback.

No physical-device or emulator notification validation was performed in this implementation
session, as requested. Follow the acceptance matrix in TESTING.md before distribution.

## SQLite connection ownership

Drift's connection setup enables a 10-second busy timeout before migrations and checks
journal mode before switching to WAL. Native SQLite opens with ENABLE_WRITE_AHEAD_LOGGING
already set, avoiding a temporary switch back to Android's default journal mode.
Native timeout configuration consumes the result row with rawQuery. Android execSQL must
not be used for this PRAGMA: a row-returning statement can raise an unknown SQLite error
and abort the entire notification reconciliation before any routine alarm is scheduled.

All native access to `dayloop.sqlite` runs in the private `:reminders` process: alarm and
action receivers are assigned to that process, and main-process calls and WorkManager jobs
use a short-lived bound `NotificationDatabaseService` through `NotificationBridge`.
This keeps Android's SQLite and Dart's bundled SQLite in separate processes so they do not
maintain conflicting in-process POSIX lock bookkeeping. SQLite's WAL file locks coordinate
the two processes. The bound service does not run continuously or require a foreground
service. WorkManager initialization remains in the main process.

Duplicate maintenance calls share one in-flight operation. A failed app initialization
closes its database connection before allowing a retry. Failure to reconcile reminders is
reported independently and does not prevent opening successfully loaded local task data.
Notification permission requests report the Android permission result separately from
reconciliation. A scheduling failure no longer masquerades as a permission denial; it is
retained in diagnostics and surfaced through the Today reminder-health card.


## Morning motivation

Morning planning reminders rotate through 60 original, action-focused prompts using the
local calendar date. The same prompt stays stable throughout a day, including repeated
planning reminders, and the rotation continues across month/year boundaries. No download
or AI request is needed. The collection cycles every 60 calendar days; days without delivery
still advance the calendar rotation. Existing morning eligibility (no tasks planned), enabled
check-ins, quiet hours, active days, vacation and notification permissions still apply.
Turning motivational wording off keeps the existing plain reminder text.
