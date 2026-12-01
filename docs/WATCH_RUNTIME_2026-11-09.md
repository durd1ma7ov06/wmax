# Watch runtime: pulse measurement and round-screen UI

Outcome: the watch wearer can start a local pulse check from the first screen
and distinguish missing contact, missing permission, an old reading and server
enrollment. The previous screen mostly exposed the time and an empty pulse;
its monitoring controls required scrolling and enrollment.

## Changes

- One vertical scroll: pulse/actions first, then measurements and setup. There
  is no horizontal pager to compete with the watch's system back gesture.
- Large heart/measurement, SOS, steps, temperature, sleep and connection icons
  replace long labels. Brief text remains for permission/contact/error states;
  tooltips and semantic labels describe icon buttons to assistive technology.
- Pulse measurement is available without server enrollment. SOS keeps its
  existing enrollment requirement, countdown, cancellation and delivery status.
- The foreground pulse action uses Health Services MeasureClient, stops after
  60 seconds or on Activity pause, and does not start a workout. Passive
  monitoring remains a separate action on the connection page.
- No-contact, unreliable and low-accuracy spot readings are excluded from the
  displayed pulse. Missing data does not produce a healthy status. A spot
  reading updates local display state; this addition does not add a new server
  upload path. Existing passive collection/outbox delivery remains in place.
- Permission is requested through the normal OS flow. Measurement errors are
  visible rather than swallowed by a generic ready message.

There are no backend contract, migration, billing or clinical threshold changes.
Relevant product rules: IDEOLOGY D1, F2 and F3. The foreground measurement follows
[Android's MeasureClient guidance](https://developer.android.com/health-and-fitness/health-services/active-data/measure-client).

## Verification

- Flutter analyze with fatal infos passed.
- Watch SOS, watch health and watch sync suites: 17 tests passed, including an
  unenrolled 225dp watch starting a measurement, vertical scrolling, pairing with
  the keyboard open, and the existing SOS outcomes using fake HTTP only.
- Wear debug build and Phone debug compile passed; Phone has no-op native
  measurement methods for the shared bridge API.
- The previous revision was installed on the connected SM-R925N and inspected on
  the device. Starting a measurement produced the actual Health Services state
  `UNAVAILABLE_DEVICE_OFF_BODY`; the screen showed the wrist-contact instruction.
- The single-scroll revision passed the same 17 tests, analysis and Wear build.
  It was subsequently installed on SM-R925N through the refreshed wireless ADB
  endpoint. Its top screen and measurements were inspected on hardware; a
  vertical swipe scrolled the content while MainActivity remained foreground.

An on-wrist numeric pulse, clinical accuracy, all supported sensor types and
end-to-end server delivery have not been verified by this change. There was no
live SOS, payment or external notification test. No real health values are
included in this report. Existing concurrent phone UI changes were preserved.

## Follow-up: freshness, accuracy metadata and daily activity

The earlier display allowed a cached pulse up to ten minutes old and did not
retain sensor accuracy/source metadata. This could make an observation appear
more trustworthy than the evidence allowed. Pulse display now requires a source,
explicit sensor status and an age of at most 60 seconds; future timestamps and
newer poor-contact/low-quality observations suppress the previous reading. A new
spot measurement cannot reuse its predecessor. Unknown accuracy is labelled,
and high values are never clamped to an invented lower pulse.

Both native HR callbacks record timestamp-ordered local observation metadata.
The existing raw passive upload path is retained. These are display integrity
checks, not a clinical validation of the sensor or new clinical thresholds.

Authorized passive monitoring is restored on activity resume, with visible
registration/error state. An initial sensor flush is bounded to once per five
minutes. Daily distance and calorie totals are now persisted alongside steps,
exposed through the native bridge and shown on the watch. Yesterday's or future
daily observations are not presented as today's activity. SpO2/temperature tiles
appear only if an actual source supplies those measurements.

The follow-up Wear APK was installed on SM-R925N. Runtime inspection confirmed
successful passive registration, support for steps/distance/calories and fresh
callbacks updating all three local timestamps. The reported step count was zero;
a deliberate walking comparison and independent Samsung Health pulse comparison
still require wearer participation. Phone and Wear debug builds and Flutter
analysis passed. Tests cover high/unknown/poor/stale/future pulse observations,
new-measurement freshness, daily metrics and existing SOS/scroll/pairing flows.
No claim of clinical sensor accuracy or end-to-end cloud delivery is made.

## Follow-up: parallel usability review

Two read-only reviewers examined round-screen ergonomics and runtime state at
the user's request. Their feedback was implemented and reviewed again:

- Keep one vertical scroll, use 52dp icon controls, fit the pulse/clock to small
  screens, and provide a bottom shortcut back to the pulse. Enlarged text wraps
  within status rows instead of overflowing.
- Keep a fixed, visible SOS countdown/cancel control when the content scrolls.
  Helper actions and metric sheets cannot open over it during the countdown.
  Countdown timing and actual delivery behavior remain unchanged.
- Show the native spot session's real active state and allow one-tap stop.
  Registration failure clears the native callback/timer and preserves its error
  state. Coalesce overlapping status reads; an older read cannot overwrite a
  newly started measurement session.
- Separate pairing/workout busy state from cloud upload feedback. Add short
  actionable errors, activity update age, and tappable metric details with a
  visible close control on a 225dp screen.
- Suspend visual polling when the app is hidden and refresh immediately on
  resume. Durable native collection and the existing offline delivery timer are
  independent of the visual timers.

Validation of this revision:

- 28 targeted offline tests passed across `watch_comfort_test.dart`,
  `watch_pulse_test.dart`, `watch_sos_test.dart`, `wear_health_test.dart` and
  `wear_sync_test.dart`. New regressions cover native stop vs restart, an old
  in-flight read, SOS cancellation after scrolling with 1.5x Uzbek/Russian text,
  closing metric details and returning to the pulse on a 225dp screen.
- Scoped Dart analysis of the changed watch screen, bridge and comfort/SOS
  tests passed. Full Flutter analysis reported an unrelated unused
  `_buildAppBarPersonaPill` in the concurrently edited phone dashboard.
- Wear debug APKs for armeabi-v7a, arm64-v8a and x86_64 and the Phone debug APK
  built successfully. Real-font rendered previews were visually inspected.
- ADB currently lists only the phone. This last revision has **not** been
  installed or inspected on the watch; a current wireless debugging endpoint is
  needed. Crown/rotary input and wearer interaction remain unverified.

No live SOS or external notification was triggered. Existing concurrent phone
and backend edits were preserved.

## Device installation and contrast follow-up

The user reconnected SM-R925N over wireless ADB. The default APK's build number
was below the installed version and Android rejected it. A versioned debug build
was installed with `-r -t`, preserving application data. Build 1002 was inspected
on the watch: starting/stopping the spot session, incoming local measurements,
daily activity, vertical scrolling and the return-to-pulse button worked.

Hardware inspection and user feedback exposed two additional UI defects:

- Metric-sheet text inherited the outer light theme's dark text color despite
  the sheet's dark background. A regression reproduced the rendered foreground
  failure before the fix. Both watch sheets now explicitly inherit a light
  foreground and share a visible 52dp close control.
- The information button exposed raw Health Services type identifiers. It now
  shows localized connection/monitoring state and recognized supported
  measurements/workouts with icons. Raw API identifiers are not rendered.
  Lower control icons use plain, crisp glyphs and secondary foreground colors
  have stronger contrast; shared phone icon components were left intact.

Final Wear debug build 1003 (ARM engine) was installed successfully and its
updated information panel, lower controls and metric detail were inspected on
SM-R925N. Text was legible and the information panel displayed human-readable
labels. Local UI previews/screenshots remain outside the repository; this
report includes no personal measurement values.

- APK SHA-256: `d910750822129f92801b909fd249ecbb68cfeb91fa9cc9248dad25f8d1144cbf`.
- 31 targeted offline tests passed, including rendered text contrast and both
  Uzbek/Russian information panels at 1.5x text size.
- `flutter analyze --fatal-infos` passed across the current Flutter worktree.
- Wear and Phone debug builds passed. The phone was not reinstalled.
- No live SOS, external notification, backend release or database reset was
  performed. Clinical sensor accuracy, independent activity-count comparison,
  end-to-end delivery and crown/rotary interaction remain unverified.
