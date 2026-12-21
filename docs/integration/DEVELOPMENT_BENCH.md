# Development bench

Run the debug build with `flutter run --dart-define=GLASSES_DEV_TOOLS=true`.
Open **Settings → Simulated glasses bench**. The bench owns an isolated
camera fixture, BLE transport and deterministic speech engine. It avoids
physical hardware and network I/O. Visual mode keeps speech in the bench;
optional audible mode uses scoped playback through the shared phone queue.

- Connect the simulated glasses and check that telemetry initially waits for
  a reading.
- Play a simulated scene and send caution. Watch the active engine text
  change and the stop count increment. Complete playback and repeat for danger.
- Send an invalid reading, then low battery. Lose the link, recover it and
  check that a fresh reading is needed.
- Capture twice. The synthetic image changes. The normal still decoder
  validates both frames. **Simulate a failed still** clears the old preview.
  Capture again to verify recovery.

The bench exposes simulated playback in the interface. Audible Android TTS
and latency through earbuds still require actual device checks.

## Performance measurements

With the same debug flag, open **Settings → Device performance**. The
simulated bench has its own separate performance view. Measurements are
bounded to the most recent 200 samples in memory. There are no coordinates,
speech text, identifiers, network addresses or telemetry payloads in the
measurements. **Clear measurements** resets the view.

- BLE connection time ends when the app attaches its notification listener.
  Reconnect time starts at detected link loss and includes retry delays.
  Connection duration before loss records one sample per established link that
  drops. The packet rate is an estimate from the median interarrival interval.
- Camera time covers the still request, validation and writing its temporary
  file. Failed requests count separately in the displayed sample totals.
- Voice queue time ends at engine dispatch. The safety row reports only safety
  dispatches. Driver-completion time can end on cancellation. The stop row
  measures time to acknowledgement. These measurements do not time acoustic
  output or Bluetooth earbud buffering.
- GPS shows reported accuracy and the gap between streamed location fixes.
  Unusable fixes are marked unsuccessful. Walk a surveyed segment to compare
  position accuracy and stability in the field.

### Optional Android audio

In the debug bench enable **Hear simulated speech** to use Android's
installed TTS voice. Connect the simulated glasses, choose **Play simulated
scene**, then use the adjacent **Trigger simulated danger now** control.
The simulated safety queue interrupts the simulated scene. Every audible
fixture is prefixed with “Simulation.” Live navigation and live safety have
priority at the actual output. Audible simulation is muted when live glasses
or another live utterance is active. Turning audio off, leaving the bench or
using its stop control cancels only the bench's own output.

### Fault and recovery exercises

- **Press simulated temple button** captures a fresh generated still through the
  normal still validator. After **Simulate a failed still**, the preview stays
  empty until another successful button press. There is no upload. To test an
  external LAN camera stand-in, use the separate Camera workflow and its
  configured local still URL.
- Send a danger reading, then deliver an older clear or repeat the last
  reading. The older stamped fixture is rejected and the repeated danger
  stays subject to the normal alert cooldown. The fixture uses phone receipt
  timestamps and makes no claim about ordering in unconfirmed firmware.
- Simulate a sensor fault or malformed reading, then send fresh caution to
  recover. Lose and reconnect the synthetic link to check that a new session
  awaits another sample.
- Start a simulated walk, degrade GPS, then restore a good fix at the turn.
  Switch the simulated routing network off and start another route to see
  the failure. Restore it and start again. These actions use neither GPS
  hardware nor a remote routing provider.
