# Development bench

Run the debug build with `flutter run --dart-define=GLASSES_DEV_TOOLS=true`.
Open **Settings → Simulated glasses bench**. The bench owns an isolated
camera fixture, BLE transport and deterministic speech engine. It avoids
physical hardware, network I/O, and the live app’s alerts and speech queue.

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
