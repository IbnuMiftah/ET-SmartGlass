# ET-SmartGlass ESP32-CAM firmware

Build the telemetry firmware from the repository root with PlatformIO. Change
the upload port for your USB-to-UART adapter.

```sh
pio run -d firmware
pio run -d firmware -t upload --upload-port COM5
pio device monitor -d firmware --port COM5 --baud 115200
```

Build the host-side policy, debounce, and packet tests with a C++11 compiler.

```sh
g++ -std=c++11 -Wall -Wextra -Werror -Ifirmware/include \
  firmware/tests/telemetry_test.cpp -o /tmp/etglass-telemetry-test
/tmp/etglass-telemetry-test
```

## Bench wiring

Use an AI Thinker ESP32-CAM with working PSRAM for the camera. Its camera driver
probes the installed module. The serial log prints the sensor ID if it can
initialize the camera. Both OV2640 and OV3660 are supported by the pinned camera
driver. Confirm your board and ribbon orientation with power disconnected.

| Function | Connection |
| --- | --- |
| ESP32-CAM supply | Stable regulated 5 V to the board's 5 V pin and GND. Size for camera and radio bursts. |
| USB UART | 3.3 V logic, adapter TX to U0R and RX to U0T, common GND. Hold GPIO0 at GND during reset for upload. Remove the jumper and reset to run. |
| I²C sensors | SDA GPIO13, SCL GPIO14, common GND. Use sensor breakout power and pull-ups compatible with 3.3 V GPIO. |
| VL53L0X | Address `0x29`. Use breakout-specific wiring for VIN and any shutdown pin. |
| Optional MPU6050 | Address `0x68` or `0x69`. Pitch is an uncalibrated accelerometer estimate for bench diagnostics. |
| Snapshot button | Normally open switch between GPIO2 and GND. Firmware enables the pull-up after boot. |
| Optional haptic | GPIO15 to a suitable external active-high driver. Use a gate pull-down and flyback protection with a DC motor. Size the motor supply separately and share GND. |

Leave the microSD slot unused. Its pins are shared with the sensors and button.
The firmware leaves the camera flash LED unused. Do not drive a motor directly
from a GPIO. GPIO2 and GPIO15 have boot strap functions. Keep GPIO2 free of
external pull-up during flashing and verify reset behavior with the GPIO15
driver fitted. A pull-down on GPIO15 can suppress early boot UART output.
GPIO12 is unused. Enable haptic only after assembling and testing the driver
by defining `ETGLASS_HAPTIC_PIN 15` in `include/wifi.local.h`. A file with only
that define enables haptic without Wi-Fi.

The ToF policy uses 650 mm for danger and 1,200 mm for caution. Exiting those
levels requires three fresh samples at 850 mm or 1,450 mm respectively. A
missing, failed, or out-of-range measurement produces unknown, including the
VL53L0X 8190 mm sentinel. The optional motor uses distinct patterns for
danger (long pulses), caution (short pulses) and unknown (paired short pulses).
Measure I²C faults, startup behavior and warning timing on the assembled bench.
The single forward sensor cannot establish that a path or crossing is safe.

## Local camera

The default firmware has Bluetooth telemetry and no Wi-Fi camera server.
For an isolated private 2.4 GHz WPA network, copy `include/wifi.example.h` to
the gitignored `include/wifi.local.h` and enter that network's SSID and password
locally. Keep the network off the public internet and disable guest access and
port forwarding. The camera serves unauthenticated HTTP on that network.
Build and flash again. The serial log provides the IPv4 snapshot URL. In the
phone app, enter that URL or discover `_etglass._tcp` using `/snapshot.jpg`
with HTTPS switched off. Use the Android debug APK for this HTTP endpoint and
join the same local network on the phone and glasses. Release APKs require a
camera endpoint with HTTPS and a trusted certificate.

The firmware accepts `GET /snapshot.jpg` and returns a fresh JPEG whose first
camera DMA buffer arrived during that request, or a 503 error. Camera work and
Bluetooth notifications run independently of the sensor and haptic tasks.

## Bluetooth

In the phone app open **Settings → Device integration**, select **Use ESP32-CAM
Bluetooth preset**, then apply. Open **Device Status** to scan and connect to
your unit. For a build that opens with this preset already selected, use the
shell argument `--dart-define='GLASSES_BLE_PROFILE={"profile":"et-smartglass-esp32-v1"}'`.

The physical button requests one new still when the connected phone has
**Camera** visible, a camera URL configured, and no capture in progress.
Capture stays on the phone. A button held at boot or a count first received
on reconnect does not request an image.

[The BLE wire format](../docs/bluetooth/ESP32_PROTOTYPE.md) documents the
notification and sequence rules.
