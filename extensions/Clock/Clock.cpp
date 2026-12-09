//
// Created by Ayaan Banday on 2026-07-20.
//

#include "Clock.hpp"

#include <chrono>
#include <ctime>

namespace {
    constexpr double PI = 3.14159265358979323846;

    std::tm localTime() {
        tzset();  // re-check TZ / system zone in case it changed since process start
        std::time_t t = std::time(nullptr);
        return *std::localtime(&t);
    }

    double fractionalSeconds() {
        auto now = std::chrono::system_clock::now();

        auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(
            now.time_since_epoch()) % 1000;

        std::tm tm = localTime();
        return tm.tm_sec + ms.count() / 1000.0;
    }
}

namespace Clock {

    double secondAngle() {
        return fractionalSeconds() * (2.0 * PI / 60.0);
    }

    double minuteAngle() {
        std::tm tm = localTime();

        double minutes = tm.tm_min + fractionalSeconds() / 60.0;
        return minutes * (2.0 * PI / 60.0);
    }

    double hourAngle() {
        std::tm tm = localTime();

        double minutes = tm.tm_min + fractionalSeconds() / 60.0;
        double hours = (tm.tm_hour % 12) + minutes / 60.0;

        return hours * (2.0 * PI / 12.0);
    }

}
