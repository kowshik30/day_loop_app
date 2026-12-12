# Verification instructions (not executed in this session)

The user requested implementation without running tests, building APKs, or starting an
emulator. Dependency resolution, formatting and Dart static analysis were performed.
For the notification and day-closure corrections, `:app:compileDebugKotlin` also passed
without assembling an APK, installing/launching the app, or executing any tests.

Written source suites:
- `test/domain_test.dart`: denominator, weighting, zero-task days, timestamps, streaks,
  skipped days and recurrence rules.
- `test/repository_test.dart`: carry-forward, occurrence uniqueness, independent instances,
  checklist snapshots, soft deletion, Top 3 and reopen history.
- `test/export_backup_test.dart`: real XLSX typed cells, formula-safe titles, PDF structure,
  and invalid backup rejection.
- `test/widget_test.dart`: onboarding and exactly five primary navigation destinations.
- `test/accountability_regression_test.dart`: completion feedback expiration, dismissal
  without accidental day closure, and rejection of a blank reflection.
- `test/repository_test.dart` additionally covers atomic reflection/day closure and
  retention of unfinished task outcomes.
- `integration_test/dayloop_flow_test.dart`: onboard, create a task, visit Calendar.

When the owner is ready to validate:

```sh
flutter analyze
flutter test
flutter test integration_test/dayloop_flow_test.dart -d <physical-device-id>
```

## Physical-device acceptance matrix
Use at least Android 12, 13 and a current Android device; include a manufacturer with
aggressive battery policies. Log configured times, actual delivery times and permission states.

- Morning zero tasks repeats; creating/generated tasks stops repeats; tasks before morning
  suppress unnecessary planning reminders.
- Afternoon/evening counts and pending review repeat reflect current committed task state.
- Completing the final pending task stops repeats, while appreciation fires once after review;
  cancelled/rescheduled tasks prevent false full-completion claims. Reopening/new tasks
  resumes relevant pending reminders without duplicate appreciation.
- Snooze 15/30/60/custom, quiet hours crossing midnight, all-day/non-crossing quiet hours,
  skip/resume, active days, weekend toggle and vacation mode.
- Normal closure, screen off, Doze, reboot, app update, force-stop/reopen, permission denial
  and revocation, exact-access denial/grant, manual clock changes, timezone changes, DST
  and midnight rollover. WorkManager is allowed to defer; measure actual behavior.
- Notification actions route to create/pending/complete/reflection/insights; skip and bulk
  move update SQLite without app UI. Standalone lists never trigger task reminders.
- Daily/weekly/weekday/monthly/custom/end-date recurrence generates independent instances
  once; pause/resume and carry-forward retain history and source links.
- List creation, bulk input, reorder, pin/archive/duplicate/template, unavailable items,
  category grouping, Focus Mode, parent completion prompt and completed snapshot immutability.
- Calendar/search/filter, all analytics denominators, weighted scores, skipped/missed days,
  streaks, Top 3, achievements, optional reflections and undo/reopen actions.
- PDF day/month/empty/custom/multi-page/long Unicode notes; real XLSX worksheets and typed
  percentages/dates; private section exclusion; report totals match UI/database.
- SAF cancel/duplicate filename/storage full, viewer missing, sharing/printing and large
  reports. Large exports should keep navigation responsive while work runs in an isolate.
- Local backup/restore, malformed/unsupported backups, transactional failure rollback,
  restored settings and alarm reconciliation, persisted data after application restart.
- Airplane mode, themes, large text, TalkBack labels, reduced motion and landscape layout.

Do not ship an APK signed with the starter debug key. Configure a private release signing
key and review native notification behavior on physical hardware before release.

`android/app/src/test/kotlin/com/example/day_loop/NotificationRuleEngineTest.kt` also contains
unexecuted native rule tests for morning suppression, real task counts, quiet-hour boundaries,
skip/vacation/active days, zero-task review, reopening and once-only appreciation. Run native
unit tests only when verification is authorized; they were not executed here.

`NotificationTimingTest.kt` contains unexecuted cases for next-day fallback alarms,
repeat intervals, failed-delivery backoff, cancelled/skipped days, quiet hours, snooze,
once-only check-ins, post-review appreciation and independent reflection controls.

After installing the update, inspect Settings → Notification diagnostics → Recalculate
reminders. Confirm that actual next alarm times appear and there is no scheduling error.
Set check-ins a few minutes ahead on a physical device with a pending task; use an empty
day for the morning-planning case. Verify delivery after leaving the app normally, quiet
hours and snooze, and verify that completing the task cancels stale pending notifications.
Native compilation does not establish runtime SQLite or alarm-delivery correctness.


## Version 1.1 additions (not executed during implementation)

`test/growth_regression_test.dart` adds source coverage for v1 migration preservation,
transactional native-style outbox mutations/rollback, inbox counting/conversion, independent
template instances and Top 3 limits, goal reopening/cross-week movement, atomic weekly
review carry-forward, projection privacy/literal text, and authenticated encrypted backups.
These tests have been written and statically analyzed, not run.

Manual device checks still required by the owner:

- Migrate a populated version-1 database without reinstalling; compare tasks, immutable
  history, checklists, settings and notifications before/after the update.
- Add the widget, complete/reopen a task, repeat a tap, delete/reschedule in-app, and advance
  the day. Verify counts/history and that obsolete widget actions cannot change resolved tasks.
- Start/pause/resume/stop a timer; background/kill/reopen, reboot, change timezone, deny
  notification/exact-alarm permissions. Confirm breaks do not add focused minutes or complete tasks.
- Save/apply the same template twice, verify independent checklists, fill Top 3, and apply again.
- Save a review with selected and unselected pending tasks; verify original history remains.
- Encrypt/restore with Unicode/private text; try wrong password, modified file, malformed legacy
  JSON, file-picker cancellation and restore confirmation cancellation. Verify no partial replacement.
- Configure Google Cloud as documented, connect, inspect workbook types/chart/frozen headers,
  and verify notes/reflections are absent. Toggle each privacy option on then off and sync.
- Disconnect network mid-batch and reopen after connectivity returns. Verify stable IDs do not
  duplicate rows, local edits during sync remain queued, and notification/widget changes sync
  when foregrounded. Check revoked authorization, deleted spreadsheet, quota errors, and retries.
- Restore a backup while connected; confirm uploads stop and reconnection creates a new mirror.
- Check Today and task editor on narrow screens, large text, dark theme, empty data and many tasks.

Implementation verification is limited to static Dart analysis and native Kotlin compilation.
No unit/widget/integration tests, APK assembly, emulator launch or physical-device run was requested.
