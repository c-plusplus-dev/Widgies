#include <WidgiesSDK/WidgiesSDK.h>

#include <chrono>
#include <cmath>
#include <ctime>
#include <string>

using namespace WidgiesSDK;

namespace {
constexpr double Pi = 3.14159265358979323846;
constexpr float Center = 50.0F;

struct ClockTime {
    int hour{};
    int minute{};
    double second{};
};

ClockTime currentLocalTime() {
    const auto now = std::chrono::system_clock::now();
    const auto wholeSeconds = std::chrono::time_point_cast<std::chrono::seconds>(now);
    const double fractional = std::chrono::duration<double>(now - wholeSeconds).count();

    const std::time_t timestamp = std::chrono::system_clock::to_time_t(now);
    std::tm local{};
    if (localtime_r(&timestamp, &local) == nullptr)
        return {};

    return {
        local.tm_hour,
        local.tm_min,
        static_cast<double>(local.tm_sec) + fractional
    };
}

void drawHand(Renderer& renderer, double angle, float length,
              Color color, float thickness) {
    const float x = Center + static_cast<float>(std::sin(angle) * length);
    const float y = Center - static_cast<float>(std::cos(angle) * length);
    renderer.drawLine(Center, Center, x, y, color, thickness);
}
}

int main() {
    Widget widget;

    return widget.run([](Widget& widget) {
        Renderer& renderer = widget.renderer();
        renderer.clear(Color::clear);
        renderer.fillRect(0, 0, 100, 100, Color::black, true);

        renderer.fillCircle(Center, Center, 46.0F, Color{245, 246, 248, 255});
        renderer.drawCircle(Center, Center, 46.0F, Color{80, 80, 80, 255}, 1.5F);

        for (int tick = 0; tick < 60; ++tick) {
            const double angle = static_cast<double>(tick) * (2.0 * Pi / 60.0);
            const float outer = 43.0F;
            const float inner = tick % 5 == 0 ? 37.0F : 40.5F;
            const float x1 = Center + static_cast<float>(std::sin(angle) * inner);
            const float y1 = Center - static_cast<float>(std::cos(angle) * inner);
            const float x2 = Center + static_cast<float>(std::sin(angle) * outer);
            const float y2 = Center - static_cast<float>(std::cos(angle) * outer);
            renderer.drawLine(x1, y1, x2, y2, Color{70, 70, 70, 255},
                              tick % 5 == 0 ? 1.4F : 0.7F);
        }

        for (int hour = 1; hour <= 12; ++hour) {
            const double angle = static_cast<double>(hour) * (2.0 * Pi / 12.0);
            const float x = Center + static_cast<float>(std::sin(angle) * 31.0);
            const float y = Center - static_cast<float>(std::cos(angle) * 31.0);
            const std::string label = std::to_string(hour);
            renderer.drawText(x - 3.5F, y - 5.0F, 9.0F,
                              Color::black, label);
        }

        const ClockTime time = currentLocalTime();
        const double minuteValue =
            static_cast<double>(time.minute) + time.second / 60.0;
        const double hourValue =
            static_cast<double>(time.hour % 12) + minuteValue / 60.0;

        drawHand(renderer, hourValue * (2.0 * Pi / 12.0),
                 20.0F, Color::black, 3.0F);
        drawHand(renderer, minuteValue * (2.0 * Pi / 60.0),
                 29.0F, Color::black, 2.0F);
        drawHand(renderer, time.second * (2.0 * Pi / 60.0),
                 34.0F, Color::red, 1.0F);
        renderer.fillCircle(Center, Center, 3.0F, Color::black);
    });
}
