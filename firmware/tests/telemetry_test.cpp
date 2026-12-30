#include <cassert>
#include "glasses_telemetry.h"

using namespace glasses;

int main() {
  assert(!usableRange(11, 8190));
  assert(!usableRange(11, 65535));
  assert(!usableRange(11, 0));
  assert(!usableRange(4, 750));
  assert(usableRange(11, 750));

  ObstaclePolicy policy;
  assert(policy.update(RangeHealth::warming, unknownDistance) == Warning::unknown);
  assert(policy.update(RangeHealth::valid, 1900) == Warning::caution);
  assert(policy.update(RangeHealth::valid, 1900) == Warning::caution);
  assert(policy.update(RangeHealth::valid, 1900) == Warning::clear);
  assert(policy.update(RangeHealth::valid, 600) == Warning::danger);
  assert(policy.update(RangeHealth::valid, 800) == Warning::danger);
  assert(policy.update(RangeHealth::valid, 1500) == Warning::danger);
  assert(policy.update(RangeHealth::noReturn, 8190) == Warning::unknown);
  assert(policy.update(RangeHealth::valid, 1600) == Warning::danger);
  assert(policy.update(RangeHealth::valid, 1600) == Warning::danger);
  assert(policy.update(RangeHealth::valid, 1600) == Warning::caution);
  assert(policy.update(RangeHealth::fault, unknownDistance) == Warning::unknown);
  assert(policy.update(RangeHealth::valid, 1700) == Warning::caution);

  CaptureButton button(true);
  assert(!button.update(true, 500));
  assert(!button.update(false, 600));
  assert(!button.update(false, 646));
  assert(!button.update(true, 650));
  assert(!button.update(false, 665));
  assert(!button.update(true, 670));
  assert(button.update(true, 720));
  assert(!button.update(true, 1500));
  assert(!button.update(false, 1550));
  assert(!button.update(false, 1600));
  assert(!button.update(true, UINT32_MAX - 19));
  assert(button.update(true, 26));  // millis() wrapped while held.

  Telemetry packet;
  packet.warning = Warning::danger;
  packet.health = RangeHealth::valid;
  packet.rangeMm = 600;
  packet.pitchHundredths = -250;
  packet.buttonCount = 0xbeef;
  const std::array<uint8_t, 18> expected{{
    0x01, 0x17, 0x34, 0x12, 0x58, 0x02, 0x06, 0xff,
    0xef, 0xbe, 0xde, 0xad, 0xbe, 0xef, 0x78, 0x56, 0x34, 0x12
  }};
  assert(encode(packet, 0x1234, 0xefbeadde, 0x12345678) == expected);
}
