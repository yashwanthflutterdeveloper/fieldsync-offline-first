# Verification log

20 December 2026 · Flutter 3.41.5 stable · Dart 3.11.3 · Windows · Android 15 API 35 x86_64 on FieldVisit_API35. FieldSync uses its own application ID com.fieldsync.app. All fixture data is fictional.

## Automated checks

| Check | Result | Evidence |
| --- | --- | --- |
| SDK diagnostics | Passed with warnings | flutter doctor -v detected outstanding Android licenses and incomplete Windows desktop tooling. Android builds succeeded |
| Dependencies, Drift generation and formatting | Passed | `flutter pub get`, `dart run build_runner build`, `dart format --set-exit-if-changed lib test integration_test` (16 files, 0 changed) |
| Static analysis | Passed | `flutter analyze` reported no issues |
| Unit and widget suite | Passed | 25 tests passed (17 non-widget cases and 8 widget cases, including the picker denial model test and manual sync connectivity refresh test) |
| Integration | Passed (v1.0.0-rc.1) | `flutter test integration_test -d emulator-5562` saved through the form, reopened a temporary file-backed database, uploaded and matched the UUID to one receipt. Subsequent updates isolate integration runs under the `.integration` application ID suffix |
| Coverage | Passed | `flutter test --coverage` ran 25 tests. Handwritten lines 812/1039 (78.2%). All lines 1073/1898 (56.5%) |
| Debug build | Passed | `flutter build apk --debug` succeeded cleanly (`app-debug.apk`, debug-signed, `com.fieldsync.app` version `1.0.0+1`). APK v2 signature verified and installed on Android 15 emulator during v1.0.0-rc.1 verification |
| Final APK sustained outage | Passed | Orchid Supplies reached failed with retry_count 6 and zero receipts. Sync details → Retry after restoring normal service produced one receipt |
| Final APK camera-roll save | Passed | Mango Lane synced with 414,282 photo bytes. Its thumbnail survived a subsequent process restart |
| Final APK in-flight process death | Passed | During slow upload Harbor Books remained syncing after force-stop. Restart recovered it and the third unique receipt appeared |
| Remote CI | Pending push verification | Workflow configured in `.github/workflows/ci.yml` to run on push and pull requests |
| iOS build | Not Tested | Requires macOS and Xcode |

Coverage is the sum of LCOV LH divided by LF. Only lib/core/database.g.dart was omitted from the handwritten measure. The integration test is separate. Coverage files are local build outputs.

## Behavior checks

| Scenario | Result | Method and observation |
| --- | --- | --- |
| Startup, empty state and required fields | Passed | Android showed zero counts, then both inline errors on empty save |
| Online visit | Passed | Cedar Market committed and produced one receipt |
| Permanent failure and manual retry | Passed | Park Bakery retained the failed row. Normal mode and Retry delivered it |
| Lost acknowledgment | Passed | Willow Books was pending with three receipts already present. Automatic replay completed with three receipts |
| Multiple queued visits | Passed | Airplane mode with Wi-Fi disabled left Elm Hardware and Mango Lane pending with zero attempts |
| Duplicate input | Passed | Two rapid Save taps created one Mango Lane row |
| Offline process restart | Passed | Force-stop and launch showed the same five visits with two pending and the attachment intact |
| Reconnect | Passed | Five UUIDs became synced. A receipt contained 414,282 photo bytes |
| Camera | Passed | Android virtual camera returned a preview. The draft image was removed |
| Gallery, replacement and removal | Passed | Picker returned a fictional shop photo. Replacement changed its private filename and removal cleared the uncommitted file |
| Theme and restart | Passed | Dark selection persisted after force-stop. The light and dark form and dashboard were captured |
| Small screen, keyboard and large text | Passed | 320 × 680 dp at 145% text, editor and dashboard inspected. Horizontal filters and vertical form scroll. No reported overflow in the checked states |
| Filter and counters | Passed | Widget checks and Android filter taps. Summary stays independent of filters |
| Date filtering and prior-day retry | Passed | Automated local midnight boundary, ordering and all-date failed queue tests |
| Retry schedule, exhaustion and pause | Passed | Injected clock verifies 2/4/8/16/32 seconds and a terminal sixth failure. Paused worker defers delivery |
| Concurrency and interruption | Passed | Tests share a worker across triggers, reopen a syncing row and preserve a prior remote acceptance |
| Save failures and photo errors | Passed | Automated corrupt input, missing attachment, storage failure, picker cancellation and denied permission fixtures |
| Actual OS permission refusal | Not Tested | The Android system picker and camera intent did not present a FieldSync permission prompt. The denial path was tested through injection |
| Actual OS process death during picker activity | Not Tested | Widget coverage injects a recovered photo. No forced Android picker reclamation |
| Physical handset and VoiceOver/TalkBack | Not Tested | Emulator and widget checks only |
| Live HTTP and terminated background delivery | Not Tested | Outside the local demo contract |

## Recorded evidence

The [video](demo/fieldsync-demo.mp4) adds Mango Lane East offline. Its UUID persisted through restart and rejection. Retry moved the run from five receipts to six with two photo payloads. Every final visit ID matched a receipt. The screenshots and video document that emulator run. Later hardening added prior-day retry access, cache cleanup and lifecycle guards. Automated checks above were repeated after those changes. Integration runs use an isolated database and may uninstall the test application, so a fresh installation starts empty.

## Issues found during development

- Drift generator 2.36 was incompatible with the SDK-pinned meta package. The lockfile resolves Drift 2.34.4 and drift_dev 2.34.0.
- The first Gradle distribution download timed out. A checksum-verified distribution populated the local cache. The project retains the standard Gradle distribution URL.
- A long generated Android build path prevented recursive formatting on Windows. A clean rebuild resolved it. Use the source-only formatting command from the README for repeat checks.
- The first photo widget test looked for an off-screen control. It now scrolls to the button before asserting its presence.
