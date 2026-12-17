# DayLoop 1.1 features and implementation

## A quiet interface

The main navigation remains Today, Calendar, Smart Lists, Insights, Settings. Today shows
one task list with Top 3 first; a task never appears twice. Add task initially asks for title,
date, category and priority. More options contains estimates, goal, subtasks and checklist.
Task details open separately. Today’s overflow holds occasional planning tools rather than
adding permanent feature cards. Settings shows short categories instead of all settings at once.

| Feature | Where to find it | Behavior |
|---|---|---|
| Inbox | Today inbox icon, widget Inbox | Unscheduled captures stay outside daily completion counts; planning converts the capture into a linked task atomically. |
| Day templates | Today menu | Create/edit/duplicate/delete templates or save today; preview a date and confirm applying independent tasks/checklists. Existing Top 3 slots are respected. |
| Focus timer | Task details, Today toolbar timer icon, Insights | 25/5 Pomodoro presets and custom focus/break durations; pause, resume, stop, history. Separate from checklist Focus Mode. |
| Weekly goals | Insights | Task-count target per Monday-start week; link a task through More options. Completion/reopening updates progress; cross-week rescheduling clears the goal link. |
| Available time | Today menu | Optional daily capacity; task estimates show pending workload, unknown estimates and gentle over-capacity guidance. |
| Weekly review | Insights | Wins, learning, next three priorities, completion/focus summary, and explicit selection/confirmation of tasks to carry to next Monday. Review and moves commit together. |
| Encrypted backups | Settings → Backup & data | Password-protected full local backups; validated transactional restore also accepts previous JSON backups. |
| Google Sheets | Settings → Google Sheets | Optional account authorization and one-way foreground mirror, with private notes/reflections excluded by default. |
| Home widget | Android home-screen widget picker → DayLoop | Today’s progress, Top 3 completion/reopening, quick Inbox capture; background writes preserve history and sync outbox. |

## Storage and native behavior

Schema 2 migrates version 1 in place. Existing tasks/history/checklist snapshots are retained.
New JSON product tables store inbox, day_templates, weekly_goals, focus_sessions,
weekly_reviews and daily_capacity. Operational focus_runtime, sync_state and sync_outbox
are separated from product backups. Each task's estimate, goal and capture link is optional.

Native SQLite access stays in the `:reminders` process, separate from Dart's SQLite library.
Widget and focus commands use native transactions; Flutter communicates through the existing
bound service. This preserves the SQLite locking fix. WAL and busy timeout remain configured.
SQL outbox triggers work for both Dart and native writes, with rollback consistency.

The focus timer uses elapsed realtime plus an AlarmManager deadline; Flutter only refreshes
its foreground display and checkpoints. It survives activity recreation and app process loss.
After reboot, only checkpointed time is retained and the timer pauses as interrupted. Timer
completion saves a session and posts a separate notification when notification permission and
quiet-hour policy permit. Finishing a timer never completes a task. Breaks add no focus minutes.
Without exact-alarm permission Android can delay the completion notification; opening the
app reconciles elapsed time. Force-stop and manufacturer power restrictions still require
manual device verification. Alarm rescheduling handles boot/time changes.

PDF/XLSX report options include focus sessions, weekly goals and review summaries; review
prose follows the existing reflection opt-in. Full backups include all new product data.

See [Google Sheets owner setup](GOOGLE_SHEETS.md) and [backup/export details](EXPORTS.md).
