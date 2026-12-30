#pragma once

#include <array>
#include <cstddef>
#include <stdint.h>

namespace glasses {

enum class Warning : uint8_t { unknown, clear, caution, danger };
enum class RangeHealth : uint8_t { warming, valid, noReturn, fault };

constexpr uint16_t unknownDistance = UINT16_MAX;
constexpr int16_t unknownPitch = INT16_MIN;
constexpr uint16_t minimumRangeMm = 30;
constexpr uint16_t maximumRangeMm = 2000;
constexpr uint32_t rangeFreshMs = 200;

constexpr char serviceUuid[] = "58ad2100-e5fc-4c70-8e88-5dbaa6f37090";
constexpr char notifyUuid[] = "58ad2101-e5fc-4c70-8e88-5dbaa6f37090";

struct Telemetry {
  Warning warning = Warning::unknown;
  RangeHealth health = RangeHealth::warming;
  uint16_t rangeMm = unknownDistance;
  int16_t pitchHundredths = unknownPitch;
  uint16_t buttonCount = 0;
  uint32_t rangeSerial = 0;  // Internal only. Each genuine sample is sent at most once.
};

inline bool usableRange(uint8_t deviceStatus, uint16_t rangeMm) {
  // VL53L0X raw device status 11 is the completed, valid range measurement.
  return deviceStatus == 11 && rangeMm >= minimumRangeMm && rangeMm <= maximumRangeMm;
}

inline std::array<uint8_t, 18> encode(
    Telemetry frame, uint16_t sequence, uint32_t bootId, uint32_t sentAtMs) {
  const uint8_t flags = static_cast<uint8_t>(frame.warning) |
                        (static_cast<uint8_t>(frame.health) << 2) |
                        (frame.pitchHundredths != unknownPitch ? 0x10 : 0);
  std::array<uint8_t, 18> result{{1, flags}};
  auto write16 = [&](std::size_t offset, uint16_t value) {
    result[offset] = static_cast<uint8_t>(value);
    result[offset + 1] = static_cast<uint8_t>(value >> 8);
  };
  write16(2, sequence);
  write16(4, frame.rangeMm);
  write16(6, static_cast<uint16_t>(frame.pitchHundredths));
  write16(8, frame.buttonCount);
  write16(10, static_cast<uint16_t>(bootId));
  write16(12, static_cast<uint16_t>(bootId >> 16));
  write16(14, static_cast<uint16_t>(sentAtMs));
  write16(16, static_cast<uint16_t>(sentAtMs >> 16));
  return result;
}

class ObstaclePolicy {
 public:
  Warning update(RangeHealth health, uint16_t rangeMm) {
    if (health != RangeHealth::valid || !usableRange(11, rangeMm)) {
      consecutiveClearer_ = 0;
      return Warning::unknown;
    }
    if (rangeMm <= 650) {
      current_ = Warning::danger;
      consecutiveClearer_ = 0;
    } else if (current_ == Warning::danger) {
      if (confirmedExit(rangeMm >= 850)) current_ = Warning::caution;
    } else if (rangeMm <= 1200) {
      current_ = Warning::caution;
      consecutiveClearer_ = 0;
    } else if (current_ == Warning::caution) {
      if (confirmedExit(rangeMm >= 1450)) current_ = Warning::clear;
    }
    return current_;
  }

 private:
  Warning current_ = Warning::caution;
  uint8_t consecutiveClearer_ = 0;

  bool confirmedExit(bool pastThreshold) {
    if (!pastThreshold) {
      consecutiveClearer_ = 0;
      return false;
    }
    if (++consecutiveClearer_ < 3) return false;
    consecutiveClearer_ = 0;
    return true;
  }
};

class CaptureButton {
 public:
  bool update(bool pressed, uint32_t now) {
    if (pressed != candidate_) {
      candidate_ = pressed;
      changedAt_ = now;
    }
    if (candidate_ == stable_ || now - changedAt_ < 45) return false;
    stable_ = candidate_;
    if (!stable_) {
      armed_ = true;
      return false;
    }
    return armed_;
  }

  explicit CaptureButton(bool heldAtBoot) : stable_(heldAtBoot),
                                            candidate_(heldAtBoot),
                                            armed_(!heldAtBoot) {}

 private:
  bool stable_;
  bool candidate_;
  bool armed_;
  uint32_t changedAt_ = 0;
};

}  // namespace glasses
