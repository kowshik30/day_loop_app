# Optional Google Sheets mirror

DayLoop remains usable offline without a Google account. Settings → Google Sheets →
Connect and create spreadsheet requests authorization only when you choose to connect.
The app creates a private spreadsheet in the selected Google account. It does not share
that file with anyone. One phone writes one dataset; SQLite remains the source of truth.

## Owner setup before connecting

Google requires an Android OAuth registration for the package and signing certificate.
This configuration belongs to your Google Cloud account and cannot be supplied by source
code alone. No client secret, service-account key, or access token belongs in this repo.

1. Create/select a Google Cloud project and enable **Google Sheets API** and **Google Drive API**.
2. Configure the Google Auth Platform consent screen, audience, support email, and app name.
   For an external app in testing, add the Google accounts that will use DayLoop as test users.
3. Add the scope `https://www.googleapis.com/auth/drive.file` to data access. It grants access
   to files this app creates or the user explicitly opens with it, rather than the entire Drive.
4. Create an OAuth client of type **Android**. Use the installed application ID (currently
   `com.example.day_loop`) and the SHA-1 of the signing certificate for that installation.
   Register separate Android clients for debug, release, and Play App Signing certificates as needed.
   If you change the package ID, update this registration too.
5. Obtain the signing fingerprint using Android Studio's signing report, or locally:

   ```sh
   keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore
   # Default debug keystore password: android
   # Release/Play builds must use their own signing certificate fingerprint.
   ```

6. Install your configured version on a device with working Google Play services and a
   Google account. Open Settings → Google Sheets and connect. Consent must include file access.
   The native Google Identity AuthorizationClient supplies short-lived tokens; this flow
   does not require a web client ID, embedded secret, or google-services.json.

For distribution, complete the consent/publishing requirements shown by your own Cloud
project. Live authorization was not verified during implementation because no owner Cloud
project, signing registration, or account was provided.

## Workbook

The first tab is Dashboard, with this-week counts, a completion formula, streaks, privacy
status, and a daily completion chart. Other managed tabs contain Tasks, Inbox, Daily History,
Goals, Focus Sessions, Day Templates, Smart Lists, List Items, Task History, Checklist History,
Categories, Recurrence, Achievements, Weekly Reviews and Reflections. A hidden `_Sync` tab
records the dataset, schema, revision and last update. Headers are frozen and tables styled;
dates, percentages and numbers use typed cells. User text always uses a literal string cell,
including text beginning with `=`. Only application-authored dashboard formulas run.

Private notes/descriptions/checklist notes and reflection/review prose are excluded by
default, with separate opt-in switches. Turning them off clears the copied fields on the
next successful sync. Prior shared copies and Google's version history remain outside
DayLoop's control. Reminder configuration, preferences, passwords and credentials are never
projected into workbook cells.

## Sync contract

- Foreground automatic uploads debounce local changes and run at most once per 15 seconds.
  Sync now can also be used explicitly. No background account polling or upload worker runs.
- SQLite triggers queue committed product-table mutations, including native widget,
  timer and notification actions. Failed/rolled-back transactions cannot queue phantom changes.
- A short SQLite read transaction captures a consistent revision; network I/O starts after
  that transaction ends. Only affected tabs are uploaded during routine sync. Dashboard and
  synchronization metadata are refreshed with each upload.
- Stable record IDs update existing rows; deleted IDs are removed. Ambiguous IDs in an
  app-managed tab cause that tab to be reconstructed. Retries reread remote IDs, so a timeout
  does not blindly append duplicates. Batch sizes are bounded; temporary network, rate-limit
  and server failures retain the queue for bounded delayed retries and the next foreground attempt.
- Outbox entries are acknowledged only after the entire captured revision succeeds. Edits
  made while uploading remain queued. File app-properties identify the expected dataset.
- Sheet edits are not imported. Changes to managed cells may be overwritten; unmanaged
  tabs are left alone. Warning-only protection identifies managed ranges and allows inspection.
- Disconnect disables future uploads and attempts to revoke authorization. It keeps the
  spreadsheet. Account-side revocation may be needed if the phone is offline. Reconnect
  reuses the saved file; Create another spreadsheet explicitly starts a new mirror.
- Restoring a backup disconnects sync, discards runtime credentials/queue state, and requires
  creation of a new spreadsheet after explicit reconnection. It never silently overwrites the
  spreadsheet associated with the phone's previous dataset.

Useful official references:
[Android authorization](https://developers.google.com/identity/authorization/android/authorize-access),
[Drive file scope](https://developers.google.com/workspace/drive/api/guides/api-specific-auth),
[Sheets batch updates](https://developers.google.com/workspace/sheets/api/guides/batchupdate).
