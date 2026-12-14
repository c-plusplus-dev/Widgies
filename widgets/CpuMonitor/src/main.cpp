#include <WidgiesSDK/WidgiesSDK.h>

#include <string>

#include "CpuMonitor.hpp"

using namespace WidgiesSDK;

int main() {
    Widget widget;
    CpuMonitor cpuMonitor;

    return widget.run([&cpuMonitor](Widget& widget) {
        cpuMonitor.update();

        Renderer& renderer = widget.renderer();

        constexpr float ChartX = 10.0F;
        constexpr float ChartY = 10.0F;
        constexpr float ChartWidth = 200.0F;
        constexpr float ChartHeight = 20.0F;

        // Background.
        renderer.clear(Color::clear);
        renderer.fillRect(0, 0, 220, 63, Color::black, true);

        // CPU usage history.
        const auto& usages = cpuMonitor.history();

        constexpr float SampleSpacing =
            ChartWidth / static_cast<float>(CpuMonitor::HistorySize - 1);

        // Draw the graph.
        for (std::size_t i = 0; i + 1 < usages.size(); ++i) {
            const float currentHeight =
                static_cast<float>(usages[i]) / 100.0F * ChartHeight;

            const float nextHeight =
                static_cast<float>(usages[i + 1]) / 100.0F * ChartHeight;

            const float x1 = ChartX + static_cast<float>(i) * SampleSpacing;
            const float y1 = ChartY + ChartHeight - currentHeight;

            const float x2 = ChartX + static_cast<float>(i + 1) * SampleSpacing;
            const float y2 = ChartY + ChartHeight - nextHeight;

            renderer.drawLine(
                x1, y1,
                x2, y2,
                Color::red,
                2.0F
            );
        }

        // Current CPU usage.
        const std::string label =
            std::to_string(cpuMonitor.usage()) + "%";

        renderer.drawText(
            10.0F,
            40.0F,
            13.0F,
            Color::white,
            label
        );
    });
}