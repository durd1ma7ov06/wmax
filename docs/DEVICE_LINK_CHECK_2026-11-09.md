# Connected watch/phone check — 2026-11-09

User-requested diagnosis on the connected Samsung SM-R925N and SM-A155F.
The watch has debug build 1003; the phone has build 1 updated after the earlier
watch UI work. No clinical records, device assignments or consent were changed.
No SOS, live AI request or backend deployment was performed.

## Findings from the devices

- The pulse visible when the user reported an unworn watch was on Samsung's
  system watch face. The stored local pulse observation was approximately an
  hour old. Opening WMAX showed a dash, correctly suppressing that old value.
  A watch-face number alone does not establish a fresh sensor observation.
- Passive monitoring is registered on the watch. Its health outbox was empty,
  but its separate upload queue initially contained three batches. The phone's native
  relay queue was empty. Empty outbox does not prove server delivery: the
  direct-upload path first transfers batches into the upload queue.
- In the final snapshot the watch upload queue had grown to 13 batches, with
  17 unauthorized classifications in the uploader log, including one about 50
  seconds earlier. Its code
  groups HTTP 401 and 403 together; these logs alone do not distinguish a revoked
  credential, another authorization failure or an edge rejection.
- Native HTTP GET checks from **both physical devices** reached the public API
  successfully (200). The phone's saved session also successfully fetched the
  selected patient's health summary (200) over the phone's own network.
- That summary contained existing Wear Health Services data. At the comparison,
  its latest observation was about 38 minutes old. Its pulse timestamp and
  today's step count did not match the watch's local state. The API's `fresh`
  label uses a 45-minute window; it does not establish a live watch connection.
- Therefore server-to-phone access works, but delivery of the connected watch's
  current data to that selected profile has **not** been established. The pending
  upload queue and credential/assignment mapping need resolution before claiming
  a working continuous flow.

An earlier Mac-origin request returned Cloudflare error 1010 (browser signature
blocked). This was not reproduced by the device-origin GET checks. That Mac 403
must not be interpreted as evidence of missing patient consent or used to bypass
authorization.

Later in the inspection, new passive pulse observations arrived with native
`ACCURACY_HIGH` metadata. The wearer was asked whether they had since put the
watch back on; that question was still pending when this snapshot was recorded.
The Samsung watch exposes Android's low-latency off-body detector. The current
WMAX bridge does not consume that independent wear-state sensor, so the earlier
stale-value check is not proof that every fresh optical reading is on-wrist.

Inspection used aggregate counts, freshness and in-memory comparisons. Tokens,
patient identifiers and measurement values are omitted. Temporary Android
network probes issued GETs only. An attempted VM credential probe could not
evaluate source and did not execute an ingest request. Debugging did not verify
the watch credential's current server acceptance or clinical sensor accuracy.

## Medical history and AI inventory

- `backend/app/api/profile.py` and the profile schema/repository implement
  persistent conditions, medication, allergies, measurements, risk factors,
  addresses and admissions, with field-specific role checks.
- The mobile dashboard's four sections are monitoring, health measurements,
  devices and account. Its account section exposes language/logout controls;
  there are no mobile clinical-history entry forms or clinical profile API
  methods in `ApiService`.
- Clinical summary/twin and handover routes exist in
  `backend/app/api/ai_clinical.py`. The current prognosis implementation returns
  deterministic observation summaries. A route or provider class existing in
  source is not evidence of an active patient-facing LLM analysis workflow.
- The mobile app has no patient AI chat screen/API integration. The existing
  `pitch_chat.py` endpoint answers product/pitch questions; it is not a patient
  medical chat.

These are source findings; deployed availability of those clinical routes was
not verified with a clinician account. No clinical AI endpoint was invoked with
personal data.

## Required next work

1. Verify the watch's credential and historical/current device assignment with
   an authorized server view. Confirm that the phone is viewing the intended
   patient. Preserve queued batches and existing consent boundaries.
2. Demonstrate a new watch observation reaching storage and the same phone
   profile, with observable delivery state and safe offline workflow regressions.
3. Implement mobile medical-history forms for the fields the current role may
   edit. Separate patient-reported information from clinician-owned diagnoses
   and prescriptions.
4. Specify and implement the patient AI analysis/chat workflow, including its
   context, persistence, access and consent behavior. Existing pitch chat is not
   a substitute for that workflow.

## Follow-up repair: frozen phone readings

The user clarified that the phone was not updating while the watch was worn.
The watch had an observation only two seconds old, but its upload queue grew to
22 batches. A device-origin request with its actual saved credential received
401. Read-only server checks established that the credential was revoked and
that the watch's current assignment already matched the phone's selected
patient.

For this same device, a one-time enrollment was prepared using the existing
device service, after checking the unchanged assignment and revoked credential.
The normal watch pairing form claimed the code and saved the replacement key
through its existing encrypted credential store. No patient assignment, consent
or role was changed. The one-time code was not printed and its local temporary
file was removed after use.

Confirmed result before the devices disconnected:

- Watch upload queue became empty.
- The server contained 411 newly received samples for this watch and the phone's
  selected patient (421 stored samples total at that snapshot).
- Those were accumulated records. The latest observation was still about 13
  minutes old; this is evidence of backlog delivery, not proof of live updates.

Two client fixes were then completed:

- The phone health screen now reloads for matching patient reading events and
  every 15 seconds while visible. Returning to the app/tab refreshes immediately.
  Slow requests coalesce, and a previous patient's late response cannot replace
  the current patient's data. The dashboard passes the tab's active state.
- The watch foreground passive callback previously updated local display only.
  It now shares `WearPassiveDataCollector` with the background service, retaining
  its existing sample types, quality metadata, source IDs and durable outbox.
  Thus the foreground route also queues its observations for delivery.

Concurrent work had introduced duplicate native message callbacks and missing
Dart imports. The callbacks were merged, preserving both health and pairing
message paths; pairing schedules delivery after storing the credential. The
patient name was removed from that pairing log. Missing imports were restored.

Verification and current limit:

- 45 targeted offline Flutter tests passed, including the four new health-screen
  update/lifecycle/coalescing/patient-switch regressions. Full Flutter analysis
  passed after the final bridge/import corrections.
- Phone ARM64 and Wear ARM debug APKs, build 1005, compiled successfully.
- **Neither build 1005 APK has been installed.** Both devices disappeared from
  ADB during the work; reconnecting the previous watch endpoint timed out. The
  foreground collector and automatic phone updates still need installation and
  a device check. Do not describe the entire live chain as verified yet.
- No SOS was sent. Backend application code was not deployed and no database
  migration or reset was performed. Normal telemetry delivery resumed through
  the existing server workflow after watch re-enrollment.

Concurrent work also added mobile medical-record/assistant source files after
the earlier inventory snapshot. Their deployed runtime behavior is outside this
repair and has not been verified here.

## Live cross-screen mismatch check

After build 1005 was installed on both connected devices, a read-only check
confirmed current watch uploads reach the selected patient's server record.
The phone's health screen refreshed without a manual pull. Activity itself is
less complete than pulse: interval `steps` samples are arriving, while the
watch's local daily counters update more recently than the server's cumulative
activity records; the selected patient's device feed has no distance or calorie
samples. The app currently gives the overall health-summary freshness time,
which can come from pulse, so it should not be read as proof that activity is
equally fresh.

The watch's active assignment to this patient began after Tashkent local
midnight. The watch's `*_DAILY` counters cover the entire local day, including
time before that assignment. Those full-day totals cannot be attributed to this
patient under the historical assignment-interval rule. Today's phone total can
therefore be partial while the watch face reports the full day; distance and
calories remain unavailable until valid assigned-interval samples arrive. Do
not backdate the assignment or upload the watch's full-day total as if it were
all measured during this assignment.

The Monitoring tab reads the clinical five-minute `Reading` windows; the
Health tab reads individual `HealthSample` measurements and daily activity;
the watch shows local Health Services observations. Pulse values can differ by
time/window and are not interchangeable measurements. The Monitoring cards
now label their five-minute averages, and the Health cards show each latest
measurement's age.

The local backend summary change now combines a cumulative activity snapshot
with non-overlapping step intervals that start after that snapshot. It also
returns activity-specific freshness and conservative same-day coverage start
times so the phone can distinguish partial today's activity from the whole-day
watch total. Phone UI build 1006 is installed; Wear remains on 1005. The backend
summary change is **not deployed**, so the production API still omits the new
activity freshness/coverage fields and retains its existing aggregation.
