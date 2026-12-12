# Vitalia QA agent

The GitHub Actions workflow `.github/workflows/vitalia-qa-agent.yml` is the project's automated QA agent.

## When it runs

- On pushes and pull requests that change the mobile app or this workflow.
- On demand through GitHub Actions > Vitalia QA agent > Run workflow.
- Every Monday at 02:30 UTC as a scheduled regression check.

## Checks performed

1. Installs the current stable Flutter SDK and resolves packages.
2. Runs `flutter analyze`; analyzer errors fail the run.
3. Runs the Dart/Flutter automated test suite.
4. Builds a debug Android APK to catch Android compilation and packaging problems.
5. Uploads the debug APK as a short-lived GitHub Actions artifact when all checks pass.

The agent uses no Supabase, WHOOP, OpenAI, or personal-health credentials. It tests the app's build and source-level behavior without accessing private health records.

## Current test coverage

- App configuration defaults to local-only mode when no Supabase URL or public key is supplied.
- Additional tests should be added alongside each feature, especially local database persistence, UTC timestamps, duplicate-safe sync, RLS access, and device integrations.

## Manual device QA still required

CI cannot verify the behavior of a real Android phone, biometric/device permissions, Health Connect data, WHOOP OAuth, notification delivery, or Supabase policies against the live project. Those need a separate controlled test account/device and must not use real patient data.

## Reviewing a run

Open the repository's Actions tab and select **Vitalia QA agent**. A green run means the automated checks and debug build passed for that commit; it does not mean the app has been clinically validated, deployed, or tested on a physical device.
