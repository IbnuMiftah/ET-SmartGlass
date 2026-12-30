#include <Arduino.h>
#include <NimBLEDevice.h>
#include <VL53L0X.h>
#include <Wire.h>
#include <esp_system.h>
#include <sdkconfig.h>

#include <cmath>
#include "board_options.h"
#include "glasses_telemetry.h"

#if !CONFIG_SCCB_HARDWARE_I2C_PORT1
#error "This board requires camera SCCB on I2C port 1 and sensors on I2C port 0"
#endif

void startCameraTask();

namespace {
using namespace glasses;

constexpr int sensorSda = 13;
constexpr int sensorScl = 14;
constexpr int buttonPin = 2;
constexpr uint8_t rangeAddress = 0x29;

struct SensorSample {
  uint32_t serial = 0;
  uint32_t rangeAt = 0;
  RangeHealth health = RangeHealth::warming;
  uint16_t rangeMm = unknownDistance;
  uint32_t pitchAt = 0;
  int16_t pitch = unknownPitch;
};

QueueHandle_t sensorQueue;
QueueHandle_t telemetryQueue;

bool readRegisters(uint8_t address, uint8_t first, uint8_t* output, size_t count) {
  Wire.beginTransmission(address);
  Wire.write(first);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(address, count) != count) return false;
  for (size_t index = 0; index < count; ++index) {
    int byte = Wire.read();
    if (byte < 0) return false;
    output[index] = static_cast<uint8_t>(byte);
  }
  return true;
}

bool writeRegister(uint8_t address, uint8_t reg, uint8_t value) {
  Wire.beginTransmission(address);
  Wire.write(reg);
  Wire.write(value);
  return Wire.endTransmission() == 0;
}

bool startRangeSensor(VL53L0X& range) {
  uint8_t identity = 0;
  if (!readRegisters(rangeAddress, 0xc0, &identity, 1) || identity != 0xee) return false;
  // Reset range state before each bounded initialization attempt.
  if (!writeRegister(rangeAddress, 0xbf, 0x00)) return false;
  vTaskDelay(pdMS_TO_TICKS(5));
  if (!writeRegister(rangeAddress, 0xbf, 0x01)) return false;
  vTaskDelay(pdMS_TO_TICKS(10));
  if (!range.init() || !range.setMeasurementTimingBudget(33000)) return false;
  range.startContinuous();
  return range.last_status == 0;
}

bool updateRange(SensorSample& sample, uint32_t now) {
  uint8_t interrupt = 0;
  if (!readRegisters(rangeAddress, VL53L0X::RESULT_INTERRUPT_STATUS, &interrupt, 1)) {
    return false;
  }
  if ((interrupt & 0x07) == 0) return now - sample.rangeAt < 250;
  uint8_t result[12];
  if (!readRegisters(rangeAddress, VL53L0X::RESULT_RANGE_STATUS, result, sizeof(result)) ||
      !writeRegister(rangeAddress, VL53L0X::SYSTEM_INTERRUPT_CLEAR, 1)) {
    return false;
  }
  const uint8_t deviceStatus = (result[0] >> 3) & 0x0f;
  const uint16_t distance = (static_cast<uint16_t>(result[10]) << 8) | result[11];
  const bool valid = usableRange(deviceStatus, distance);
  sample.serial++;
  sample.rangeAt = millis();
  sample.health = valid ? RangeHealth::valid : RangeHealth::noReturn;
  sample.rangeMm = valid ? distance : unknownDistance;
  return true;
}

uint8_t probeMotion() {
  for (uint8_t address : {0x68, 0x69}) {
    uint8_t identity = 0;
    if (readRegisters(address, 0x75, &identity, 1) &&
        (identity & 0x7e) == 0x68 &&
        writeRegister(address, 0x6b, 0) &&
        writeRegister(address, 0x1c, 0)) {
      return address;
    }
  }
  return 0;
}

bool updatePitch(uint8_t address, SensorSample& sample) {
  uint8_t data[6];
  if (!readRegisters(address, 0x3b, data, sizeof(data))) return false;
  auto axis = [&](size_t index) {
    return static_cast<float>(static_cast<int16_t>(
        (static_cast<uint16_t>(data[index]) << 8) | data[index + 1]));
  };
  const float x = axis(0), y = axis(2), z = axis(4);
  const float norm = std::sqrt(x * x + y * y + z * z);
  sample.pitch = norm >= 11469 && norm <= 21299
      ? static_cast<int16_t>(std::lround(std::atan2(-x, std::hypot(y, z)) * 5729.578f))
      : unknownPitch;
  sample.pitchAt = millis();
  return true;
}

void sensorTask(void*) {
  Wire.begin(sensorSda, sensorScl, 100000);
  Wire.setTimeOut(15);
  VL53L0X range;
  range.setTimeout(100);
  SensorSample sample;
  bool ranging = false;
  uint8_t motionAddress = 0;
  uint32_t lastRangeRetry = millis() - 2000;
  uint32_t lastMotionRetry = millis() - 4000;
  uint32_t lastMotionRead = millis();
  for (;;) {
    const uint32_t now = millis();
    if (!ranging && now - lastRangeRetry >= 2000) {
      ranging = startRangeSensor(range);
      sample.rangeAt = millis();
      lastRangeRetry = sample.rangeAt;
      sample.health = ranging ? RangeHealth::warming : RangeHealth::fault;
      sample.rangeMm = unknownDistance;
      sample.serial++;
    } else if (ranging && !updateRange(sample, now)) {
      ranging = false;
      lastRangeRetry = millis();
      sample.health = RangeHealth::fault;
      sample.rangeMm = unknownDistance;
      sample.serial++;
    }

    if (motionAddress == 0 && now - lastMotionRetry >= 4000) {
      lastMotionRetry = now;
      motionAddress = probeMotion();
    }
    if (motionAddress != 0 && now - lastMotionRead >= 100) {
      lastMotionRead = now;
      if (!updatePitch(motionAddress, sample)) {
        motionAddress = 0;
        sample.pitch = unknownPitch;
      }
    }
    xQueueOverwrite(sensorQueue, &sample);
    vTaskDelay(pdMS_TO_TICKS(12));
  }
}

bool hapticOn(Warning warning, uint32_t elapsed) {
  switch (warning) {
    case Warning::danger:
      return elapsed % 400 < 250;
    case Warning::caution:
      return elapsed % 900 < 120;
    case Warning::unknown: {
      const uint32_t phase = elapsed % 2200;
      return phase < 90 || (phase >= 170 && phase < 260);
    }
    case Warning::clear:
      return false;
  }
  return false;
}

void safetyTask(void*) {
  pinMode(buttonPin, INPUT_PULLUP);
  CaptureButton button(digitalRead(buttonPin) == LOW);
  SensorSample sample;
  Telemetry frame;
  ObstaclePolicy policy;
  uint32_t warningChangedAt = millis();
  uint32_t evaluatedSerial = 0;
  RangeHealth evaluatedHealth = RangeHealth::warming;

  TickType_t wake = xTaskGetTickCount();
  for (;;) {
    xQueuePeek(sensorQueue, &sample, 0);
    const uint32_t now = millis();
    RangeHealth health = sample.health;
    if (health != RangeHealth::fault && now - sample.rangeAt > rangeFreshMs) {
      health = RangeHealth::fault;
    }
    if (sample.serial != evaluatedSerial || health != evaluatedHealth) {
      const Warning warning = policy.update(health, sample.rangeMm);
      if (frame.warning != warning) warningChangedAt = now;
      frame.warning = warning;
      evaluatedSerial = sample.serial;
      evaluatedHealth = health;
    }
    frame.health = health;
    frame.rangeMm = health == RangeHealth::valid ? sample.rangeMm : unknownDistance;
    frame.rangeSerial = sample.serial;
    frame.pitchHundredths = now - sample.pitchAt <= 300 ? sample.pitch : unknownPitch;
    if (button.update(digitalRead(buttonPin) == LOW, now)) ++frame.buttonCount;
    if (ETGLASS_HAPTIC_PIN >= 0) {
      digitalWrite(ETGLASS_HAPTIC_PIN, hapticOn(frame.warning, now - warningChangedAt));
    }
    xQueueOverwrite(telemetryQueue, &frame);
    vTaskDelayUntil(&wake, pdMS_TO_TICKS(20));
  }
}

void bleTask(void*) {
  NimBLEDevice::init("ET-SmartGlass");
  auto server = NimBLEDevice::createServer();
  server->advertiseOnDisconnect(true);
  auto service = server->createService(serviceUuid);
  auto characteristic = service->createCharacteristic(notifyUuid, NIMBLE_PROPERTY::NOTIFY, 18);
  service->start();
  auto advertising = NimBLEDevice::getAdvertising();
  advertising->addServiceUUID(serviceUuid);
  advertising->setScanResponse(true);
  advertising->start();

  uint16_t sequence = 0;
  uint32_t lastRangeSerial = 0;
  const uint32_t bootId = esp_random();
  Telemetry frame;
  for (;;) {
    if (server->getConnectedCount() > 0 && xQueuePeek(telemetryQueue, &frame, 0) &&
        (frame.health != RangeHealth::valid || frame.rangeSerial != lastRangeSerial)) {
      const auto encoded = encode(frame, ++sequence, bootId, millis());
      characteristic->setValue(encoded.data(), encoded.size());
      characteristic->notify();
      lastRangeSerial = frame.rangeSerial;
    }
    vTaskDelay(pdMS_TO_TICKS(100));
  }
}
}  // namespace

void setup() {
  if (ETGLASS_HAPTIC_PIN >= 0) {
    pinMode(ETGLASS_HAPTIC_PIN, OUTPUT);
    digitalWrite(ETGLASS_HAPTIC_PIN, LOW);
  }
  Serial.begin(115200);
  sensorQueue = xQueueCreate(1, sizeof(SensorSample));
  telemetryQueue = xQueueCreate(1, sizeof(glasses::Telemetry));
  if (!sensorQueue || !telemetryQueue) {
    Serial.println("ET-SmartGlass could not allocate its sensor queues");
    return;
  }
  if (xTaskCreatePinnedToCore(safetyTask, "safety", 3072, nullptr, 4, nullptr, 1) != pdPASS) {
    Serial.println("ET-SmartGlass could not start local safety");
    return;
  }
  if (xTaskCreatePinnedToCore(sensorTask, "sensors", 4096, nullptr, 2, nullptr, 1) != pdPASS) {
    Serial.println("ET-SmartGlass could not start sensor acquisition");
  }
  if (xTaskCreatePinnedToCore(bleTask, "telemetry", 4096, nullptr, 1, nullptr, 0) != pdPASS) {
    Serial.println("ET-SmartGlass could not start Bluetooth");
  }
  startCameraTask();
}

void loop() {
  delay(1000);
}
