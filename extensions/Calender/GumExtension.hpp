#pragma once

#include "gum-builtins.hpp"
#include "Calender.hpp"

inline int getToday() {
    return Calender::getToday();
}

inline int getMonth() {
    return Calender::getMonth();
}

inline int getYear() {
    return Calender::getYear();
}

inline int getMonthOffset() {
    return Calender::getMonthOffset();
}
