#ifndef WIDGIESSDK_RENDERER_H
#define WIDGIESSDK_RENDERER_H

#include <cstddef>
#include <cstdint>
#include <string_view>
#include <vector>

#include "Color.h"
#include "Config.h"

WIDGIES_CODE_BEGIN

class Widget;

class Renderer {
public:
    void clear(Color color);
    void fillRect(float x, float y, float width, float height, Color color, bool squircle = false);
    void drawRect(float x, float y, float width, float height, Color color, float thickness = 1.0F, bool squircle = false);
    void drawLine(float x1, float y1, float x2, float y2, Color color, float thickness = 1.0F);
    void fillCircle(float x, float y, float radius, Color color);
    void drawCircle(float x, float y, float radius, Color color, float thickness = 1.0F);
    void drawText(float x, float y, float fontSize, Color color, std::string_view text);
    // Loads an image from the widget's resources/ directory. The path must be relative.
    void drawImage(float x, float y, float width, float height, std::string_view path, bool squircle = false);

    [[nodiscard]] std::size_t commandCount() const noexcept;

private:
    friend class Widget;

    void reset() noexcept;

    std::vector<std::byte> _commands;
    std::uint32_t _commandCount{};
};

WIDGIES_CODE_END

#endif
