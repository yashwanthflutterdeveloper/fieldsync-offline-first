<img src="assets/branding/mark.png" width="66" alt="FieldSync layered field record logo">

# FieldSync

**Field visits. Anywhere.**

Record shop visits with an outcome, notes and a photo. Save in airplane mode, close the app and reopen it without losing the visit. A separate on-device demo service acknowledges each upload by UUID.

[Watch the 88-second Android demo](docs/demo/fieldsync-demo.mp4) · [Reproduce the demo](docs/demo.md) · [QA evidence](docs/testing.md) · [Design decisions](docs/decisions.md)

| Today · Light | Today · Dark | New visit · Light | New visit · Dark |
| --- | --- | --- | --- |
| <img src="docs/screenshots/dashboard-light.png" width="200" alt="Five visits synced"> | <img src="docs/screenshots/dashboard-dark.png" width="200" alt="Dashboard in dark mode"> | <img src="docs/screenshots/log-visit-light.png" width="200" alt="Form with four outcomes"> | <img src="docs/screenshots/log-visit-dark.png" width="200" alt="New visit in dark mode"> |

| Empty day | Offline restart | Photo preview | Retry a rejection |
| --- | --- | --- | --- |
| <img src="docs/screenshots/empty-state.png" width="200" alt="No visits yet"> | <img src="docs/screenshots/offline-state.png" width="200" alt="Two visits pending in airplane mode"> | <img src="docs/screenshots/photo-attachment.png" width="200" alt="Shop-front photo and note"> | <img src="docs/screenshots/sync-failure.png" width="200" alt="Failed visit with Retry button"> |

These captures are from the Android 15 emulator using fictional data. The Mango Lane shop image is synthetic.

## Features

- Log shop visits with shop name, outcome (`Successful`, `Follow-up required`, `Shop closed`, `Not interested`), optional notes and optional camera or gallery photo.
- Local-first persistence with Drift/SQLite on a background isolate; visits survive airplane mode and process restarts.
- Automatic foreground sync queue with exponential backoff (`2, 4, 8, 16, 32s` across six attempts), interrupted in-flight upload recovery and manual retry (including earlier-date failures).
- Persistent separate demo backend modeling idempotent `PUT /visits/{id}` receipts with duplicate prevention and debug failure simulation (temporary error, outage, slow network, permanent rejection, lost acknowledgment).
- Search, status filters, daily progress counters, visit/sync detail sheets, unsaved-changes confirmation and persistent System, Light and Dark Material 3 themes.

## Run locally

Use Flutter 3.41.5 stable with Dart 3.11.3 and an Android device or emulator. Install the Android SDK, accept its licenses and check `flutter doctor -v`. The iOS target requires macOS, Xcode and a suitable simulator or signing setup. No backend account, secrets or API keys are required.

From the directory containing `pubspec.yaml` run

```sh
flutter pub get
flutter run
```

Select a mobile device if prompted. Use `flutter devices` and `flutter run -d DEVICE_ID` for explicit selection. The generated Drift source and lockfile are included. Initial dependency and native SDK downloads may require internet access.

## Reviewer walkthrough

1. Tap **Log New Visit**, enter a shop, choose an outcome, optionally add notes or a camera/gallery photo, then save. A save confirmation means SQLite committed the row.
2. Turn on airplane mode and disable Wi-Fi. Save multiple visits. Force-stop and reopen FieldSync. Check the pending records, then reconnect to trigger upload.
3. Use the sliders in the dashboard header in debug mode. Choose **Permanent error**, save a visit, then choose **Restore normal operation** and tap **Retry**. Open the overview information sheet for failed visits across dates.
4. Choose **Lose next acknowledgment**. After remote acceptance the visit remains pending for a retry. Check the unique count in the demo sheet before and after retry. The same UUID is acknowledged once.
5. Filter, search or tap a card for notes and delivery details. Use the contrast icon for persistent System, Light or Dark appearance.

The demo also supports one temporary failure, continuous server unavailability and a six-second delay. [Full controls and expected outcomes](docs/demo.md).

## Technology and architecture

Flutter and Material 3 provide two routes via go_router. Riverpod scopes the coordinator, dependencies, form state, filters and summaries. Drift uses SQLite with a background isolate. connectivity_plus supplies interface hints. Other dependencies include image_picker, path_provider, path, uuid and intl.

```mermaid
flowchart LR
  UI[Dashboard and editor] --> RP[Riverpod providers]
  RP --> R[VisitRepository]
  R --> DB[(Local SQLite)]
  DB -->|Watched day query| RP
  RP --> P[Private photo files]
  RP --> S[SyncCoordinator]
  S --> R
  S --> API[Remote.put]
  API --> D[(Demo receipts and photo bytes)]
```

The **visits** table stores UUID, shop name, outcome code, optional notes and photo reference, creation and update times, sync state, attempt count, last attempt, retry deadline, acknowledgment time and error category. Indexes cover creation time and eligibility. UTC epoch milliseconds are filtered using local calendar boundaries. Pending counts include uploads in progress. Filters leave the daily totals unchanged.

The **preferences** table stores appearance. The simulated **receipts** table is in a different database. A unique UUID, serialized payload, optional image bytes and acceptance time model an idempotent `PUT /visits/{id}`.

```mermaid
sequenceDiagram
  participant User
  participant Form
  participant DB as SQLite
  participant Worker as SyncCoordinator
  participant API as Demo service
  User->>Form: Save visit
  Form->>DB: Commit pending visit and private photo reference
  DB-->>Form: Success
  Form-->>User: Show saved visit
  Form->>Worker: Request delivery
  Worker->>DB: Claim oldest eligible row when online
  Worker->>API: PUT UUID, payload and optional photo
  alt Confirmed
    API-->>Worker: Accepted
    Worker->>DB: Commit synced state
  else Temporary failure
    Worker->>DB: Record retry deadline or exhaustion
  else Permanent rejection
    Worker->>DB: Mark failed and retain visit
  end
```

### Retry behavior

```mermaid
stateDiagram-v2
  [*] --> pending
  pending --> syncing: Eligible and connected
  syncing --> pending: Transient error or restart recovery
  syncing --> synced: Acknowledged
  syncing --> failed: Rejection or exhausted attempts
  failed --> pending: Manual retry
```

One worker drains eligible visits across dates. It coalesces concurrent requests, skips delayed rows and releases the database transaction before upload. Five delays of **2, 4, 8, 16 and 32 seconds** allow six attempts. Offline waiting uses no attempts. Manual retry resets the budget. A single foreground timer follows the earliest deadline. Startup and resume also trigger checks.

Photos are validated and copied to private files before insertion. Only a relative reference is stored locally. The demo acknowledges a photo visit after recording its payload and attachment bytes together. On replay the same immutable UUID resolves to the original receipt. [Storage, lifecycle and migration details](docs/architecture.md).

## Verified on Android

The final debug APK was installed on Android 15. A sustained outage stopped at six attempts. Manual retry succeeded. A forced stop mid-upload recovered on restart. The final APK run ended with three visits and three receipts. The separate recorded run ended with six of six.

Local analysis passed, as did 25 unit and widget tests and one Android integration test (on `v1.0.0-rc.1`). Line coverage was 78.2% for handwritten code and 56.5% including generated Drift output. Manual pull-to-refresh and Sync now also trigger a fresh connectivity check, and integration tests use a `.integration` application ID suffix to keep installed app data isolated. See the [checklist](docs/testing.md) for methods and untested cases.

## Development checks

```sh
dart run build_runner build
dart format --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
flutter test --coverage
flutter test integration_test -d DEVICE_ID
flutter build apk --debug
```

The debug APK is written to `build/app/outputs/flutter-apk/app-debug.apk`. With one Android target connected, install it using `adb install -r build/app/outputs/flutter-apk/app-debug.apk`. This is a debug build for evaluation. [CI configuration](.github/workflows/ci.yml) runs on push and pull requests. See [test results](docs/testing.md) for executed checks and exclusions.

## Limits and next step

- The endpoint runs locally. Connectivity reports an available interface and cannot guarantee service reachability. There is no live deployment or guaranteed sync while suspended or terminated.
- Private storage has no application-level encryption. Clearing app data removes both local records and simulated remote receipts. Use non-sensitive sample data.
- A saved visit is immutable. Repairing an unavailable attachment requires a future edit workflow. Android picker recovery can restore a photo, but unsaved text is not durably drafted.
- The application targets Android and iOS. Only Android has been built and exercised here.

The first production step would be an authenticated server implementing the same idempotent contract, with durable attachment acknowledgment and explicit rate-limit responses.

## Development assistance

The author specified the requirements and approved the implementation plan. Coding agents assisted with implementation and delivery: Codex inspected the environment, wrote the Flutter implementation, tests and documentation, operated the emulator, recorded the demo and reviewed initial verification results; Antigravity completed the final verification pass, coverage check, documentation updates, security audit, GitHub publication and release packaging. An image generation tool supplied the fictional shop photo. The expanded scope includes design, QA, documentation and interview preparation beyond the suggested one-hour exercise.
