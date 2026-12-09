# Offline reports and local backup

Open Export your story from Calendar, Insights or Settings. Choose a preset or a custom
inclusive local-date range, sections, and PDF or Excel. Notes and reflections are opt-in.

All report metrics use the same `Analytics` and `DaySummary` contracts as the application.
Cancelled, rescheduled and soft-deleted tasks remain planned; only completed tasks count
as completed. A completed parent checklist is one task. Current/longest streak summary
metrics are labelled as all-history values; per-day streaks are evaluated as of each day.

PDF is A4 with local fonts, repeated branded headers, footer page numbers, section tables,
status charts and detailed wrapping records. Preview offers printing and sharing. Excel is
an actual XLSX ZIP workbook, with selected Summary, Daily History, Task Details, Priority
Analysis, Category Analysis, Daily Reflections, Smart List History, and Streaks and
Achievements sheets. Dates and numbers use typed cells. Every user-entered string is an
explicit TextCellValue; no user text becomes a formula. Excel 4 does not offer freeze panes
or autofilter APIs, so these optional formatting features are omitted. Header styling,
column widths, wrapping and percentage/date formats are applied.

Generation happens in a Dart isolate with a progress indicator; only persisted local state
is used. Report size is ultimately limited by device memory. No background network request
or font download is made. Report filenames identify dates, while temporary cached copies
include a unique timestamp. Android's document picker handles user-selected destinations,
duplicate-name decisions and cancellation. No broad storage permission is requested.

After generation: preview/print PDF, save to a chosen destination with Storage Access
Framework, open through a content URI, or share with the Android system share sheet.
Missing viewers, storage failures and cancellation are surfaced without deleting app data.
Temporary report copies stay in app-private cache and can be removed by Android.

Backup uses a separate versioned JSON file containing the database tables and preferences.
Restore validates format/schema/structure before asking to replace current local data, uses
one transaction and reconciles notifications afterward. PDF/Excel cannot be restored as
backups. Backup files are plain local JSON and include private notes and reflections; choose
their destination with care. Restore accepts backups up to 64 MB to limit memory exhaustion.
