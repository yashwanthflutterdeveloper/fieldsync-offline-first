# Demonstration guide

[Android recording · approximately 88 seconds](demo/fieldsync-demo.mp4)

The recording shows a real Android 15 debug session using synthetic data. It has no audio. It was encoded as constant-frame-rate H.264 for playback. Download the MP4 if the repository viewer does not play it inline.

| Time | What to look for |
| --- | --- |
| 0–11s | Five visits, appearance selection and dark/light switching |
| 11–26s | Airplane mode, Mango Lane East and Successful outcome |
| 26–43s | Android photo picker, preview, save and a sixth pending record |
| 44–59s | Force-stop and reopen offline. The pending visit and image survive |
| 60–72s | Permanent error selected before reconnecting. The failed visit remains visible |
| 73–88s | Restore normal operation, manually retry, inspect the six synced visits and sync summary |

## Reproduction

Use a debug build. The top-right sliders open **Demo backend**. Interface connectivity comes from the operating system. Only the backend's response changes when a mode is selected. Use airplane mode with Wi-Fi off for an actual offline save. The demo mode resets to normal after process restart. The receipt count survives.

| Control | Result |
| --- | --- |
| Restore normal operation | Accept eligible records. Existing failed rows still need Retry |
| Fail next request | Reject once temporarily, then accept on the next eligible attempt |
| Server unavailable | Keep returning temporary errors. Leave the app foregrounded for about 67 seconds to reach six failed attempts |
| Slow network | Delay acknowledgment for six seconds. Force-stop during Syncing and reopen to exercise interrupted recovery |
| Permanent error | Reject immediately. Restore normal operation, then retry manually |
| Lose next acknowledgment | Persist the next request, then report confirmation loss. A retry reuses the receipt |

The overview sync button and pull-to-refresh honor existing deadlines. Use the card Retry button for terminal failures. The overview info sheet also exposes failed visits from earlier local dates. Only a visit with a complete remote acknowledgment appears synced.

Use the emulator system camera or place a non-sensitive image in the emulator gallery. To demonstrate a cold restart on Android use `adb shell am force-stop com.fieldsync.app`, then reopen the launcher icon. Do not clear app storage.
