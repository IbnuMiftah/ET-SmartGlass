# ET-SmartGlass ESP32 prototype notification

The BLE device advertises as **ET-SmartGlass**. Match the service UUID during
discovery and subscribe to the characteristic after connecting.

- Service UUID `58ad2100-e5fc-4c70-8e88-5dbaa6f37090`
- Notify characteristic UUID `58ad2101-e5fc-4c70-8e88-5dbaa6f37090`

Each notification is 18 bytes. Multibyte fields are little-endian. The
firmware checks for new samples every 100 ms and skips retransmitting a
previous good range measurement.

| Offset | Width | Data |
| --- | --- | --- |
| 0 | 1 | Format version, currently 1 |
| 1 | 1 | Bits 0–1 warning (unknown 0, clear 1, caution 2, danger 3). Bits 2–3 range health (starting 0, valid 1, no reliable return 2, sensor fault 3). Bit 4 pitch valid. Bits 5–7 reserved and zero. |
| 2 | 2 | Notification sequence, unsigned, wraps at 65,536 |
| 4 | 2 | Distance in millimeters, unsigned. A valid measurement is 30–2,000. Unknown is `0xffff`. |
| 6 | 2 | Optional signed pitch in hundredths of a degree, from −9,000 to 9,000. Unknown is `-32768`. |
| 8 | 2 | Debounced shutter count, unsigned, wraps at 65,536 |
| 10 | 4 | Random boot identifier, unsigned, constant until reboot |
| 14 | 4 | Send time in milliseconds since boot, unsigned, wraps at 2³² |

Observe the boot identifier and sequence per link. The first valid packet
establishes a baseline. Within that connection, a forward sequence delta
must be positive and below half the 16-bit counter range. A changed boot
identifier requires a new link. The receiver also uses the sender's elapsed
time and packet arrival intervals to discard delayed packets. A shutter
event requires a single-step count increase on a fresh packet. Missed or
unreliable events are dropped and are not replayed.

A distance and nonzero warning require valid range health. Invalid or stale
telemetry makes the phone's obstacle status unknown. Pitch is diagnostic
only. The profile has no voltage or battery measurement.
