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
and Speech Pitch are read from saved settings before playback. The driver
selects an installed offline voice for the device language or English, reports
unavailability when neither exists and waits for native completion. Use
**Speak result** to replay and **Stop speech** to cancel. Automatic result
playback is suppressed when Flutter reports accessible navigation, while
manual playback remains available. Navigation and supplementary telemetry
warnings share the queue.

Device evaluation still needs recognizer permission denial, missing language
packs, offline dictation, TalkBack with app playback, Bluetooth earbuds and
interruption on Android. OCR uses its existing Latin-script model. Scene
descriptions still use the existing online API. Fresh offline scene
description requires on-device inference from the AI owners.
