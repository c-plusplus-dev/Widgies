#include <WidgiesSDK/WidgiesSDK.h>

#include <cstdio>

#include "RamMonitor.hpp"

using namespace WidgiesSDK;

int main() {
    Widget widget;
    RamMonitor ramMonitor;

    return widget.run([&ramMonitor](Widget& widget) {
        (void)ramMonitor.update();

        Renderer& renderer = widget.renderer();
        renderer.clear(Color::clear);
        renderer.fillRect(0, 0, 220, 63, Color::black, true);

        constexpr float ChartX = 10.0F;
        constexpr float ChartY = 9.0F;
        constexpr float ChartWidth = 200.0F;
        constexpr float ChartHeight = 22.0F;
        constexpr float SampleSpacing =
            ChartWidth / static_cast<float>(RamMonitor::HistorySize - 1);

        const auto& history = ramMonitor.history();
        for (std::size_t index = 0; index + 1 < history.size(); ++index) {
            const float firstHeight =
                static_cast<float>(history[index]) / 100.0F * ChartHeight;
            const float secondHeight =
                static_cast<float>(history[index + 1]) / 100.0F * ChartHeight;

            const float x1 = ChartX + static_cast<float>(index) * SampleSpacing;
            const float y1 = ChartY + ChartHeight - firstHeight;
            const float x2 = ChartX + static_cast<float>(index + 1) * SampleSpacing;
            const float y2 = ChartY + ChartHeight - secondHeight;

            renderer.drawLine(x1, y1, x2, y2, Color::red, 2.0F);
        }

        constexpr double GiB = 1024.0 * 1024.0 * 1024.0;
        char label[96]{};
        std::snprintf(
            label,
            sizeof(label),
            "%.1f / %.1f GiB (%d%%)",
            static_cast<double>(ramMonitor.usedBytes()) / GiB,
            static_cast<double>(ramMonitor.totalBytes()) / GiB,
            ramMonitor.usage()
        );

        renderer.drawText(10.0F, 43.0F, 12.0F, Color::white, label);
    });
}
