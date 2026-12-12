# Vitalia mobile app

Private Android-first Flutter application for Abba's personal health records.

## Current starter scope

- Material 3 mobile shell using the Vitalia sage/cream visual language.
- Quick actions for manual glucose, blood-pressure, weight, meal, activity, and symptom entries.
- Reading timestamps are captured from the phone clock at save time and stored in UTC.
- Glucose captures measurement context (fasting/before/after/random, meal, and minutes after meal).
- Blood pressure captures systolic, diastolic, optional pulse, and notes.
- Weight, meal descriptions, activity type/duration, and symptom descriptions can be logged with optional notes.
- Local schema version 4 upgrades earlier app databases in place.
- SQLite local storage: readings are saved on-device and remain available offline.
- Each entry is marked `pending` for future secure cloud synchronisation.

## Run locally

Install Flutter and Android Studio, then from this directory:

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

The migration is committed to the repository but has **not** been executed against the live Supabase project. Verify the project and review the SQL before applying it. Do not paste service-role keys into the app or repository.

The local SQLite schema now assigns a stable UUID to each measurement and tracks pending/synced/error states. Existing version-1 local databases are upgraded in place. Cloud sync is not implemented yet; records remain local until authenticated sync is added.

## Next engineering stages

1. Add Supabase authentication and a per-user health profile.
2. Add encrypted local storage and a conflict-safe offline sync queue.
3. Add row-level security and explicit Abba-approved family access.
4. Expand health records with notes and lab results (weight, meals, activity, and symptom logging are now in the starter).
5. Integrate WHOOP and Android Health Connect.
6. Add local scheduled notifications and user-controlled routines.
7. Add a permission-scoped Vitalia AI service and a separate authenticated MCP server for ChatGPT.

## Continuous checks

GitHub Actions workflow `.github/workflows/flutter-check.yml` runs `flutter pub get`, `flutter analyze`, and `flutter test` when mobile sources change. The first run will provide the first remote compiler/analyzer result; this source has not yet been built on a physical Android device.

## Security and privacy

Never put Supabase service-role keys, OpenAI API keys, WHOOP secrets, or user health records in this mobile source tree. The GitHub Pages site and repository source are separate from the private health database. All cloud access must be authenticated and protected by database row-level security. The current local SQLite starter is not yet encrypted and does not yet sync; do not use it as the final production storage/security implementation.
