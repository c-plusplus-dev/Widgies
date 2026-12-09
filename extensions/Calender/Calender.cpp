//
// Created by Ayaan Banday on 2026-07-20.
//

#include "Calender.hpp"

#include <chrono>
#include <ctime>

namespace {
    std::tm localTime() {
        tzset();  // re-check TZ / system zone in case it changed since process start
        std::time_t t = std::time(nullptr);
        return *std::localtime(&t);
    }
}

namespace Calender {
    int getToday() {
        std::tm tm = localTime();
        return tm.tm_mday;
    }

    int getMonth() {
        std::tm tm = localTime();
        return tm.tm_mon;
    }

    int getYear() {
        std::tm tm = localTime();
        return tm.tm_year + 1900;
    }

    int getMonthOffset() {
        std::tm tm = localTime();
        tm.tm_mday = 1;
        std::mktime(&tm);
        int weekday = tm.tm_wday;
        return (weekday + 6) % 7;
    }
}
