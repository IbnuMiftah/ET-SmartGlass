# Phone service integration

## Android setup

Build with Android SDK platform 37 to satisfy the GPS and Bluetooth plugin
compile requirements. The app requests microphone, location and Bluetooth
permissions as the corresponding features are used.

## Voice

Use **Voice command** on Home and say Describe, Ask, Read, Navigate or Stop
speech. Ask also has **Dictate question**, which fills the editable field for
review before submission. The installed speech recognizer handles the
recording. The app requests device-local recognition and the recognizer’s
availability depends on the phone and installed language pack.

Description, answer and OCR text share the Android speech queue. Speech Speed
and Speech Pitch load when the app starts and take effect after saving. The
app uses the in-memory values for playback. The driver
selects an installed offline voice for the device language or English, reports
unavailability when neither exists and waits for native completion. Use
**Speak result** to replay and **Stop speech** to cancel. Automatic result
playback is suppressed when Flutter reports accessible navigation, while
manual playback remains available. Navigation and supplementary telemetry
warnings share the queue.

Device evaluation still needs recognizer permission denial, missing language
packs, offline dictation, TalkBack with app playback, Bluetooth earbuds and
interruption on Android.

## Offline scene descriptions

On Android, pick a photo from the phone camera or gallery, or use **Capture
from glasses** with the glasses camera connected. Tap **Describe offline** to
check it with the bundled image-labeling and Latin-script text models. The
models operate on one still at a time without a network or model download.
Capturing from glasses still requires the local camera link. The phone speaks
likely subjects and a short text excerpt through the same priority queue as
other features. If the models find nothing clear, try a new photo. Use **Read**
for a full text scan.

Offline analysis runs on the phone and follows the **Save History** preference
for successful results. Use **Describe** to send an image to the configured
online service. Verify the offline mode on a freshly installed Android build
with mobile data and internet disabled, first with a phone photo and then
with a glasses capture over its local Wi-Fi link.

## Pedestrian routes

Configure an HTTPS Valhalla `/route` endpoint that covers the test area with
`--dart-define=PEDESTRIAN_ROUTE_URL=<endpoint>`. The app submits the current
location and entered destination to that provider when starting guidance,
with pedestrian costing. Check local walking coverage and applicable usage
limits with the provider. Valhalla accepts explicit pedestrian costing and can
run with regional OpenStreetMap extracts, which makes the same client usable
against a campus or regional self-hosted service and a suitably provisioned
provider. The Addis Ababa readiness check uses endpoints aligned to mapped paths.
Walk the planned demonstration route before using guidance in the field.
Provision the service with the relevant walking network and expose its route
endpoint through HTTPS before device testing. No default service or account is
configured.

From `mobile/`, run `flutter test test/features/navigation/walking_navigation_test.dart`.
It replaces GPS and routing with local fixtures, verifies the Valhalla request
contract, and replays a turn, location degradation and recovery without any
provider account.

The route stays in memory so live GPS can continue step progression after a
network loss. Starting a new route requires a provider response. Guidance
pauses when fixes are stale, inaccurate, unavailable or off the active step,
stops obsolete spoken maneuvers, and announces that guidance paused once. It resumes on a trustworthy fix back on the
route. The 25 m accuracy, 45 m off-route and 14 m maneuver proximity values
are prototype settings for supervised field evaluation. For live routing, a
mapped route must start within 45 m of the requested origin and end within 25 m
of the confirmed destination. The app announces that the destination is near
only when the fix is close to the final path endpoint and the distance to the
confirmed destination plus reported accuracy fits within 25 m. A route and GPS fix
do not establish crossing or path safety.

## Device settings

Open **Settings → Device integration** to configure the local IPv4 still URL,
camera timeout (1–60 seconds), BLE profile JSON and HTTPS Valhalla endpoint.
**Apply device settings** validates and saves the entries together. New captures,
BLE sessions and navigation sessions use the saved values immediately. A changed
BLE profile disconnects the old session. Empty fields disable their respective
integration. Omit credentials, query parameters and fragments from URLs.

**Reset to build defaults** restores the current build’s values. The defaults
come from `GLASSES_SNAPSHOT_URL`, `GLASSES_SNAPSHOT_TIMEOUT_SECONDS`,
`GLASSES_BLE_PROFILE` and `PEDESTRIAN_ROUTE_URL`. The camera timeout defaults to
eight seconds. An invalid build option disables that option while other valid
defaults still work. **Use ESP32-CAM Bluetooth preset** fills the firmware's
BLE profile. Apply settings before scanning in **Device Status**. Existing
custom JSON profiles remain available for other devices. With the ESP32-CAM
preset selected, camera discovery uses `_etglass._tcp` and `/snapshot.jpg` over
local HTTP for Android debug builds. [Firmware setup](../../firmware/README.md) includes wiring and
Wi-Fi configuration. [GATT bring-up](../bluetooth/GATT_BRINGUP.md) describes
the JSON profile fields.

### Ethiopian campus readiness check

Save an HTTPS Valhalla endpoint that has permission to route pedestrians in
the test area. In **Device integration**, open **Check saved walking provider**.
Review the displayed fixed Addis Ababa sample coordinates and provider. Allow
that individual request, then run the check. A usable response confirms that
the pedestrian route schema could be parsed and contains a walking segment
whose route endpoints are within 25 m of the sample points. The result shows elapsed time
and the UTF-8 request and decoded response body sizes. These sizes omit HTTP,
TLS and transport overhead. The check neither accesses phone location nor
chooses a provider. Opening its screen makes no request.

Before supervised campus walking:

1. Confirm coverage, route quota and usage terms for the selected provider.
   Record the endpoint operator, map extract date and permitted usage.
2. Walk the proposed route with a sighted reviewer. Confirm pedestrian
   access, actual footpaths, crossings, construction and entry restrictions.
   Choose an observation plan with Civil and keep ordinary mobility aids.
3. Record phone model, GNSS accuracy, approximate cue timing, missed turns and
   time/data cost for requesting a fresh route. Confirm navigation stops
   speaking instructions on GPS loss or an off-route fix. Record mobile
   data, Wi-Fi and offline behavior separately.
4. Record whether the phone continues an already loaded route after data is
   lost and recovers on a reliable fix. Test permissions denied and the
   provider unavailable before retrying.
5. Record only agreed measurements and keep actual routes or locations out of
   shared logs. Mark simulated and deferred checks explicitly.

No live provider or on-campus route was verified by the local fixture tests.
Run `flutter test test/features/navigation/route_readiness_test.dart` from
`mobile/` to repeat the sample request contract and opt-in checks offline.

### Place names and voice

Apply an HTTPS Nominatim-compatible search endpoint in **Device integration**
or set `PLACE_SEARCH_URL` for a build. There is no bundled provider. Check
the operator's terms, credentials policy, coverage, and attribution before
using it. Enter its search endpoint without embedded credentials, query
parameters or fragments. The application identifies itself in requests and
shows OpenStreetMap contributor attribution for this compatible service.

Say “Navigate to Addis Ababa University” in Home's **Voice command** or use
**Dictate place name** in Navigate. The spoken name fills an editable field.
Review it, allow the individual search request and tap **Search for place**.
The selected provider receives only the submitted place text, never the
phone's location from this search. Provider logs are subject to its policy.
Avoid entering private addresses or other sensitive details in place searches.
The app uses no autocomplete and limits requests to one per second or less.

Choose a result and confirm it before routing starts. The confirmation names
the receiving walking provider. **Request a new walking route** reopens the
confirmation for the same destination after a pause or failed request.
**Repeat direction** replays the active cue while the location is fresh.
You can also enter
latitude and longitude manually and confirm those coordinates. Confirmation
sends the current phone location and selected destination to the configured
walking route provider. Search text and results stay in the open screen.

### Automatic rerouting

In the walking confirmation dialog, enable **Automatically recalculate this
trip** to allow the configured walking provider to receive an updated phone
location and the confirmed destination when you remain off route. The control
starts unchecked for each trip. Without it, guidance pauses off route and the
user can return to the route or start a new request manually.

The app requires at least three distinct, fresh fixes of 25 m accuracy or
better, spanning six seconds with no gap over five seconds. It checks the
remaining route before deciding that the pedestrian has left it. The first
automatic request pauses outdated guidance and announces recalculation once.
The app retains the old route for possible recovery while the request is
pending. It discards an outstanding result when the pedestrian returns to the
route, GPS becomes unreliable, or the trip ends. Attempts are serialized and
spaced at least 30 seconds apart per trip.

A failed request leaves turn instructions paused. A fresh fix back on the
original route can resume guidance. After the cooldown, sustained deviation
may trigger a further attempt. The confirmed destination is kept for the
current session. Test these prototype distances and timing on a supervised
campus walk. The app does not certify crossings or path safety.

### Accessibility settings

**Settings** can raise the app's minimum text scale and use a high-contrast
palette. Higher Android text scaling still applies. Keyboard focus is marked
with a wider outline. The Home menu puts Navigate first among its shortcuts.
Verify focus order, Android TalkBack announcements, large-text scrolling and
Bluetooth earbud behavior on the target phone before field use.

**Voice guide** on Home explains available commands, offers optional spoken
instructions and lets users practice recognition without opening the named
feature or searching. It only starts playback or the microphone after the
corresponding action. A live safety notice takes priority over practice.

**Speech Speed** and **Speech Pitch** apply to subsequent utterances after
saving. **More detail in spoken device status** adds context to connection
and camera-recovery cues. BLE connection and reconnection have distinct
notices. These cues report the phone link, and safety warnings and walking
instructions use their full wording at either setting.

The live walking route, automatic reroute and readiness probe bound decoded
responses to 2 MiB. Route geometry and maneuver counts are also bounded.
Route requests reject redirects. Oversized or malformed routes leave
guidance paused and do not become spoken directions.

Walking guidance is foreground-only. Leaving the app cancels active guidance
and requires confirmation before starting again. A permission prompt may
finish after the app returns, and no routing request starts in the background.
A queued turn expires if a higher-priority warning delays playback beyond
the location freshness window, even if additional fixes keep guidance live.
