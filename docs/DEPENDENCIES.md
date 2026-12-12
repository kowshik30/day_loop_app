# Dependency compatibility and licensing

Versions are pinned transitively by `pubspec.lock`. Resolution succeeded offline using the
available package cache. Dart static analysis checks the selected public Dart APIs.

| Component | Selected version | License | Purpose |
|---|---|---|---|
| flutter_riverpod | 3.5.0 | MIT | Reactive application state |
| drift / drift_flutter | 2.35.4 / 0.3.1 | MIT | Local transactional SQLite |
| shared_preferences | 2.5.6 | BSD-3-Clause | Local preference cache/onboarding |
| flutter_local_notifications | 23.0.4 | BSD-3-Clause | Permission support and diagnostic notification |
| intl | 0.20.3 | BSD-3-Clause | Local dates and presentation |
| fl_chart | 1.3.2 | MIT | Local-data charts |
| pdf | 3.12.0 | Apache-2.0 | Offline PDF generation |
| printing | 5.14.3 | Apache-2.0 | PDF preview and printing |
| excel | 4.0.6 | MIT | Genuine XLSX workbook generation |
| path_provider | 2.1.6 | BSD-3-Clause | App-private file paths |
| share_plus | 13.3.1 | BSD-3-Clause | User-initiated system sharing |
| uuid | 4.6.0 | MIT | Independent task/occurrence identity |
| AndroidX WorkManager | 2.10.1 | Apache-2.0 | Deferred reconciliation |
| AndroidX Core | 1.16.0 | Apache-2.0 | Native channels and secure content URIs |

Licenses remain available in Flutter's generated package license registry. Lato is bundled
under OFL-1.1; DejaVu Sans is bundled with its redistribution notices in assets/fonts.
No paid component or remote service is required for core local use. Optional Google Sheets
uses Google Identity Android authorization (play-services-auth 22.0.0), http 1.6.0 and
connectivity_plus 7.3.2. cryptography 2.9.0 supplies local backup cryptography.
Transitive packages may contain networking capabilities used by their generic APIs; DayLoop
does not download fonts. The manifest permits internet/network-state access for opt-in
Google Sheets uploads. Access tokens are held in memory and never backed up.

The selected notification plugin requires Android compile SDK 37 and AGP 9.1.1. Java 17 and
core-library desugaring are configured; minimum Android SDK is 24. WorkManager is native,
so there is no redundant Dart workmanager dependency. Native `ZonedDateTime` supplies device
timezone and DST-aware alarms, avoiding duplicate timezone configuration in Dart.

Compatibility sources:
- https://pub.dev/packages/flutter_local_notifications
- https://pub.dev/packages/drift
- https://pub.dev/packages/pdf/versions/3.12.0
- https://pub.dev/packages/excel
- https://developer.android.com/develop/background-work/services/alarms

Licensing review here is a source inventory; dependency audits and native release validation
should be repeated when package versions change.
