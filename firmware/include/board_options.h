#pragma once

#if __has_include("wifi.local.h")
#include "wifi.local.h"
#endif

#ifndef ETGLASS_HAPTIC_PIN
#define ETGLASS_HAPTIC_PIN -1
#endif

static_assert(ETGLASS_HAPTIC_PIN == -1 || ETGLASS_HAPTIC_PIN == 15,
              "Use GPIO15 with the documented haptic driver or disable output");
