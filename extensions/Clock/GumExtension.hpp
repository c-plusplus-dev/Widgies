#pragma once

#include "gum-builtins.hpp"
#include "Clock.hpp"

inline float secondAngle() {
    return Clock::secondAngle();
}

inline float minuteAngle() {
    return Clock::minuteAngle();
}

inline float hourAngle() {
    return Clock::hourAngle();
}
