#include <WidgiesSDK/WidgiesSDK.h>

#include <array>
#include <chrono>
#include <string>
#include <string_view>

using namespace WidgiesSDK;

int main() {
    Widget widget;

    return widget.run([](Widget& widget) {
        constexpr float CenterX = 16.0F;
        constexpr float ColumnSpacing = 28.0F;
        constexpr float FirstRowY = 88.0F;
        constexpr float RowSpacing = 21.0F;

        constexpr std::array<std::string_view, 12> MonthNames{
            "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December"
        };
        constexpr std::array<std::string_view, 7> WeekdayNames{
            "M", "T", "W", "T", "F", "S", "S"
        };

        const auto now = std::chrono::system_clock::now();
        const std::chrono::year_month_day todayDate{
            std::chrono::floor<std::chrono::days>(now)
        };
        const std::chrono::year_month_day firstOfMonth{
            todayDate.year(), todayDate.month(), std::chrono::day{1}
        };
        const unsigned int sundayBasedWeekday = std::chrono::weekday{
            std::chrono::sys_days{firstOfMonth}
        }.c_encoding();

        // The layout is Monday-first, matching the original widget.
        const unsigned int offset = (sundayBasedWeekday + 6U) % 7U;
        const unsigned int daysInMonth = static_cast<unsigned int>(
            std::chrono::year_month_day_last{
                todayDate.year(),
                std::chrono::month_day_last{todayDate.month()}
            }.day()
        );

        const unsigned int month = static_cast<unsigned int>(todayDate.month());
        const int year = static_cast<int>(todayDate.year());
        const int today = static_cast<int>(static_cast<unsigned int>(todayDate.day()));

        Renderer& renderer = widget.renderer();
        renderer.clear(Color::clear);
        renderer.fillRect(0, 0, 200, 210, Color::black, true);

        const std::string heading =
            std::string{MonthNames.at(month - 1U)} + " " + std::to_string(year);
        const float headingX =
            (200.0F - static_cast<float>(heading.size()) * 9.0F) * 0.5F;
        renderer.drawText(headingX, 18.0F, 15.0F, Color::red, heading);

        for (std::size_t column = 0; column < WeekdayNames.size(); ++column) {
            const float x = CenterX + static_cast<float>(column) * ColumnSpacing - 3.0F;
            renderer.drawText(x, 58.0F, 11.0F, Color{192, 192, 192, 255},
                              WeekdayNames[column]);
        }

        for (unsigned int day = 1; day <= daysInMonth; ++day) {
            const unsigned int cell = offset + day - 1U;
            const unsigned int column = cell % 7U;
            const unsigned int row = cell / 7U;
            const float x = CenterX + static_cast<float>(column) * ColumnSpacing;
            const float y = FirstRowY + static_cast<float>(row) * RowSpacing;

            if (static_cast<int>(day) == today)
                renderer.fillCircle(x, y, 9.0F, Color::red);

            const std::string label = std::to_string(day);
            const float textOffset = label.size() == 1 ? 3.0F : 6.0F;
            renderer.drawText(x - textOffset, y - 6.0F, 11.0F,
                              Color::white, label);
        }
    });
}
