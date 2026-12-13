# Vitalia mobile app

Private Android-first Flutter application for Abba's personal health records.

## Current starter scope

- Material 3 mobile shell using the Vitalia sage/cream visual language.
- Quick actions for manual glucose, blood-pressure, weight, meal, activity, and symptom entries.
- Reading timestamps are captured from the phone clock at save time and stored in UTC.
- Glucose captures measurement context (fasting/before/after/random, meal, and minutes after meal).
- Blood pressure captures systolic, diastolic, optional pulse, and notes.
- Weight, meal descriptions, activity type/duration, symptom descriptions, general health notes, and lab results can be logged with optional notes. Lab entries include test name, result, unit, reference range, and status.
- Home dashboard shows the latest glucose, blood pressure and weight readings with comparisons against the previous logged reading.
- Trend charts support glucose, weight, and paired systolic/diastolic blood-pressure lines over 7, 30, or 90 days.
- Recent health history can be filtered by all records, glucose, blood pressure, or weight.
- Local schema version 5 upgrades earlier app databases in place.
- SQLite local storage: readings are saved on-device and remain available offline.
- Each entry has a stable client UUID and is marked `pending` until the cloud confirms it.
- Authenticated manual sync uploads pending and previously failed entries to the owner's private Supabase profile using an idempotent `(profile_id, client_record_id)` upsert. Failed records remain on-device and can be retried.

## Run locally

Install Flutter and Android Studio, then from this directory. To enable Supabase authentication, use the project URL and the public anon/publishable key as build-time values (never the service-role key):

```sh
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY
```

Without these values the app stays in local-only mode. The app does not contain credentials in source code.

```sh
flutter pub get
flutter create --platforms=android .
flutter run
```

If `flutter create` reports existing project files, retain this `pubspec.yaml` and `lib/` source. Review generated Android configuration before building.

## Supabase health schema

The first private health schema migration is at
`supabase/migrations/202612130001_vitalia_health_foundation.sql`.

Apply it to the existing Supabase project using the Supabase Dashboard SQL Editor
(or the Supabase CLI after linking the correct project). It creates:

- `health_profiles`: one owner-controlled profile per Supabase user.
- `health_profile_access`: email invitations for separate, explicitly authorised family accounts.
- `health_records`: timestamped, typed health records with JSON payloads and stable client-generated IDs for idempotent sync.
- Row Level Security policies and an invitation-acceptance function.

The migrations are committed to the repository but have **not** been executed against the live Supabase project. Apply `202612130001_vitalia_health_foundation.sql` first, then `202612130002_vitalia_function_privileges.sql`. Verify the project and review the SQL before applying it. Do not paste service-role keys into the app or repository. The mobile app now has an email/password sign-in and sign-up screen and creates the signed-in owner's `health_profiles` row after authentication. This profile step requires the migration to have been applied first. Email confirmation settings are controlled in Supabase Auth.

The local SQLite schema now assigns a stable UUID to each measurement and tracks pending/synced/error states. Existing version-1 local databases are upgraded in place. Authenticated manual cloud sync is now implemented in the app. Automatic background sync, encrypted SQLite, conflict resolution for edits, and live-project verification are still outstanding. The current local SQLite database is not encrypted yet.

## Next engineering stages

1. Complete and test Supabase authentication and a per-user health profile (starter implementation is committed).
2. Complete cloud backup and offline synchronisation: manual idempotent upload is implemented; background retry, encryption and conflict handling remain.
3. Add row-level security and explicit Abba-approved family access.
4. Add edit/delete flows, export, and validation for lab units and reference ranges (trend views and history filters are now in the starter).
5. Integrate WHOOP and Android Health Connect.
6. Add local scheduled notifications and user-controlled routines.
7. Add a permission-scoped Vitalia AI service and a separate authenticated MCP server for ChatGPT.

## Build and QA status

The Flutter analysis and automated tests have passed in GitHub Actions for commit `ccd4e52f`. The Android debug APK build is run by the separate Vitalia QA agent workflow; check the repository Actions tab for the latest build and downloadable artifact. The trend and history-filter changes after that commit are awaiting their own CI run.

## Continuous checks

GitHub Actions workflow `.github/workflows/flutter-check.yml` runs `flutter pub get`, `flutter analyze`, and `flutter test` when mobile sources change. The first run will provide the first remote compiler/analyzer result; this source has not yet been built on a physical Android device.

## Security and privacy

Never put Supabase service-role keys, OpenAI API keys, WHOOP secrets, or user health records in this mobile source tree. The GitHub Pages site and repository source are separate from the private health database. All cloud access must be authenticated and protected by database row-level security. The current local SQLite starter is not yet encrypted and does not yet sync; do not use it as the final production storage/security implementation.

## Firebase App Distribution (automatic tester releases)

The QA workflow now includes an optional Firebase App Distribution step. It will continue to publish the GitHub APK artifact if Firebase credentials are not configured. To enable tester releases:

1. In Firebase Console, open the Vitalia Firebase project and register an **Android app** with package name `com.vitalia.vitalia_mobile` (the package generated by the current CI build).
2. Copy that Android app's Firebase App ID (format: `1:...:android:...`).
3. In Google Cloud Console for the same project, create a service account and grant it the **Firebase App Distribution Admin** role. Create a JSON key for that service account. Keep the key private.
4. In GitHub, open **Settings → Secrets and variables → Actions → New repository secret** and add:
   - `FIREBASE_APP_ID`: the Firebase Android App ID.
   - `FIREBASE_SERVICE_ACCOUNT_JSON`: the complete service-account JSON key contents.
5. In Firebase Console → App Distribution → Testers & Groups, create a tester group named `vitalia-testers` and add the tester's email address. If you use another group alias, add a GitHub Actions repository variable named `FIREBASE_TESTER_GROUP` with that exact alias.

After these are configured, every successful push that runs the Vitalia QA workflow will upload the APK to Firebase App Distribution. Firebase emails the invited testers when a new release is available. The tester still needs to accept/install the release; App Distribution is not silent background updating. Do not commit Firebase service-account keys or upload them to chat.
