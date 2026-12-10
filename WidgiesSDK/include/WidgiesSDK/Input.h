#ifndef WIDGIESSDK_INPUT_H
#define WIDGIESSDK_INPUT_H

#include <cstdint>

#include "Config.h"

WIDGIES_CODE_BEGIN

enum class InputEventType : std::uint16_t {
    Key = 1,
    MouseMove = 2,
    MouseButton = 3,
    MouseScroll = 4,
    Focus = 5
};

struct InputEvent {
    InputEventType type{};

    // Key
    std::uint32_t keyCode{};
    bool pressed{};
    bool repeat{};

    // Pointer and mouse button
    float x{};
    float y{};
    std::uint8_t button{};

    // Scroll
    float deltaX{};
    float deltaY{};

    // Focus
    bool focused{};
};

WIDGIES_CODE_END

#endif
