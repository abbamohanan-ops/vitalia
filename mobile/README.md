# Vitalia mobile app

Private Android-first Flutter application for Abba's personal health records.

## Current starter scope

- Material 3 mobile shell using the Vitalia sage/cream visual language.
- Quick actions for manual glucose and blood-pressure readings.
- Reading timestamps are captured from the phone clock at save time and stored in UTC.
- Glucose captures measurement context (fasting/before/after/random, meal, and minutes after meal).
- Blood pressure captures systolic, diastolic, optional pulse, and notes.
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

## Next engineering stages

1. Add Supabase authentication and a per-user health profile.
2. Add encrypted local storage and a conflict-safe offline sync queue.
3. Add row-level security and explicit Abba-approved family access.
4. Add weight, meals, symptoms, activity, and lab-result records.
5. Integrate WHOOP and Android Health Connect.
6. Add local scheduled notifications and user-controlled routines.
7. Add a permission-scoped Vitalia AI service and a separate authenticated MCP server for ChatGPT.

## Security and privacy

Never put Supabase service-role keys, OpenAI API keys, WHOOP secrets, or user health records in this mobile source tree. The GitHub Pages site and repository source are separate from the private health database. All cloud access must be authenticated and protected by database row-level security. The current local SQLite starter is not yet encrypted and does not yet sync; do not use it as the final production storage/security implementation.
