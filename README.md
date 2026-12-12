# DayLoop

**Small steps. Better days. A better you.**

An Android-only, offline-first Flutter daily accountability app. No login, backend, ads,
tracking, mandatory internet connection or external AI services. Optional Google Sheets
sync asks for Google authorization only when you connect it.

Today, Calendar, Smart Lists, Insights and Settings are the five main tabs. The application
includes task planning and historical outcomes, Top 3 focus, priorities/categories,
subtasks, recurrence, carry-forward, independent reusable checklists, Focus Mode,
reflections, streaks/achievements, native state-aware reminders, PDF/XLSX reports and local
encrypted backup/restore. Quick Capture, day templates, a native focus timer, weekly goals,
workload planning, weekly reviews and an Android home widget are available through the
existing screens. First launch opens onboarding; returning launches open Today.
See [feature guide](docs/FEATURES.md) and [Google Sheets setup](docs/GOOGLE_SHEETS.md).

## Setup

Use a stable Flutter installation supporting Dart 3.13+, Android SDK 37, Java 17 and the
project's Gradle wrapper. Minimum supported Android version is **7.0 / API 24**.

```sh
flutter pub get
flutter run -d <android-device-id>
```

These are instructions for the owner; no emulator, application launch, tests or APK build
was performed during implementation. `flutter analyze --no-pub` is the static check.
Dependencies resolve together and are pinned in pubspec.lock; PDF 3.12.0 is selected because
PDF 3.13.1 requires XML 7 while Excel 4.0.6 requires XML below 7.

## Structure

- `lib/app`: Material 3 tokens, themes and preserved navigation shell.
- `lib/features`: onboarding, today, calendar, Smart Lists, insights, settings, recurrence,
  reflections and task/checklist interaction screens.
- `lib/core/database`: explicit Drift SQL schema and transactional repository.
- `lib/core/utilities/analytics.dart`: shared completion, weighting, recurrence and streak rules.
- `lib/core/notifications`: Flutter notification adapter and Android platform channel.
- `lib/core/export`: isolate-based PDF/XLSX generation and one reusable report screen.
- `lib/core/backup`: validated versioned transactional backup/restore.
- `android/app/src/main/kotlin/com/example/day_loop`: native AlarmManager scheduler,
  rule engine, SQLite background access, WorkManager recovery, actions and SAF file operations.

The Drift schema is defined in `lib/core/database/database.dart`; JSON payloads retain
subtasks, list items and immutable task checklist snapshots. Indexed relational task fields
support native background queries. No generated database files or build_runner step is needed.

Local data stays in application-private SQLite/preferences. If you opt into Google Sheets,
a selected subset is also copied to your private spreadsheet. Planned local dates are retained;
event timestamps are UTC. See [implementation policies](docs/IMPLEMENTATION.md),
[notification setup and limitations](docs/NOTIFICATIONS.md), [export/backup behavior](docs/EXPORTS.md),
[verification instructions](docs/TESTING.md) and [dependency licensing](docs/DEPENDENCIES.md).

## Release builds (instructions only)

Configure your own application ID and release keystore. The starter Gradle release block
uses debug signing until you supply release signing credentials; do not distribute that build.

```sh
flutter build apk --release
flutter build appbundle --release
```

No APK or AAB has been built. Native scheduling and file-picker behavior still require
physical-device verification; static analysis alone does not establish release readiness.
