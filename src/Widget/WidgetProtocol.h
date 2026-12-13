#ifndef WIDGIES_WIDGET_PROTOCOL_H
#define WIDGIES_WIDGET_PROTOCOL_H

#include <cstdint>
#include <string>
#include <vector>

#include "Render/Render.h"

namespace WidgetIPC {

inline constexpr std::uint16_t ProtocolVersion = 1;
inline constexpr std::uint32_t MaximumMessageSize = 16U * 1024U * 1024U;

enum class InputType : std::uint16_t {
    Key = 1,
    MouseMove = 2,
    MouseButton = 3,
    MouseScroll = 4,
    Focus = 5
};

struct InputEvent {
    InputType type{};
    std::uint32_t keyCode{};
    bool pressed{};
    bool repeat{};
    std::uint8_t button{};
    float x{};
    float y{};
    float deltaX{};
    float deltaY{};
    bool focused{};
};

enum class DrawType : std::uint16_t {
    Clear = 1,
    FillRect = 2,
    DrawRect = 3,
    DrawLine = 4,
    FillCircle = 5,
    DrawCircle = 6,
    DrawText = 7,
    DrawImage = 8
};

struct DrawCommand {
    DrawType type{};
    float x{};
    float y{};
    float width{};
    float height{};
    float x2{};
    float y2{};
    float value{};
    float thickness{};
    Color color{};
    std::string text;
    bool squircle{};
};

struct FrameResult {
    std::vector<DrawCommand> commands;
};

bool sendInitialize(int fd, float width, float height, std::string& error);
bool receiveReady(int fd, std::string& error);
bool sendFrame(int fd, float dt, float width, float height,
               const std::vector<InputEvent>& events, std::string& error);
bool receiveFrameResult(int fd, FrameResult& result, std::string& error);
bool sendShutdown(int fd, std::string& error);

} // namespace WidgetIPC

#endif
