#include "WidgiesSDK/Renderer.h"

#include <limits>
#include <stdexcept>

#include "Protocol.h"

namespace WidgiesSDK {
namespace {
constexpr std::size_t MaximumCommandBufferSize = detail::MaximumMessageSize - sizeof(std::uint32_t);

void ensureCapacity(const std::vector<std::byte>& buffer, std::size_t additional) {
    if (additional > MaximumCommandBufferSize || buffer.size() > MaximumCommandBufferSize - additional)
        throw std::length_error("Frame drawing commands exceed the 16 MiB protocol limit.");
}
void appendColor(std::vector<std::byte>& out, Color color) {
    out.push_back(static_cast<std::byte>(color.r));
    out.push_back(static_cast<std::byte>(color.g));
    out.push_back(static_cast<std::byte>(color.b));
    out.push_back(static_cast<std::byte>(color.a));
}
void beginCommand(std::vector<std::byte>& out, detail::DrawCommand type, std::size_t payloadSize) {
    if (payloadSize > std::numeric_limits<std::uint32_t>::max())
        throw std::length_error("Drawing command is too large.");
    ensureCapacity(out, 6 + payloadSize);
    detail::appendU16(out, static_cast<std::uint16_t>(type));
    detail::appendU32(out, static_cast<std::uint32_t>(payloadSize));
}
void appendFloat(std::vector<std::byte>& out, float value) {
    detail::appendFloat(out, value);
}
void appendBool(std::vector<std::byte>& out, bool value) {
    out.push_back(static_cast<std::byte>(value));
}
} // namespace

void Renderer::clear(Color color) {
    beginCommand(_commands, detail::DrawCommand::Clear, 4);
    appendColor(_commands, color);
    ++_commandCount;
}
void Renderer::fillRect(float x, float y, float width, float height, Color color, bool squircle) {
    beginCommand(_commands, detail::DrawCommand::FillRect, 21);
    appendFloat(_commands, x); appendFloat(_commands, y);
    appendFloat(_commands, width); appendFloat(_commands, height);
    appendColor(_commands, color);
    appendBool(_commands, squircle);
    ++_commandCount;
}
void Renderer::drawRect(float x, float y, float width, float height, Color color, float thickness, bool squircle) {
    beginCommand(_commands, detail::DrawCommand::DrawRect, 25);
    appendFloat(_commands, x); appendFloat(_commands, y);
    appendFloat(_commands, width); appendFloat(_commands, height);
    appendColor(_commands, color); appendFloat(_commands, thickness);
    appendBool(_commands, squircle);
    ++_commandCount;
}
void Renderer::drawLine(float x1, float y1, float x2, float y2, Color color, float thickness) {
    beginCommand(_commands, detail::DrawCommand::DrawLine, 24);
    appendFloat(_commands, x1); appendFloat(_commands, y1);
    appendFloat(_commands, x2); appendFloat(_commands, y2);
    appendColor(_commands, color); appendFloat(_commands, thickness);
    ++_commandCount;
}
void Renderer::fillCircle(float x, float y, float radius, Color color) {
    beginCommand(_commands, detail::DrawCommand::FillCircle, 16);
    appendFloat(_commands, x); appendFloat(_commands, y); appendFloat(_commands, radius);
    appendColor(_commands, color);
    ++_commandCount;
}
void Renderer::drawCircle(float x, float y, float radius, Color color, float thickness) {
    beginCommand(_commands, detail::DrawCommand::DrawCircle, 20);
    appendFloat(_commands, x); appendFloat(_commands, y); appendFloat(_commands, radius);
    appendColor(_commands, color); appendFloat(_commands, thickness);
    ++_commandCount;
}
void Renderer::drawText(float x, float y, float fontSize, Color color, std::string_view text) {
    if (text.size() > std::numeric_limits<std::uint32_t>::max())
        throw std::length_error("Text command is too large.");
    const std::size_t payloadSize = 20 + text.size();
    beginCommand(_commands, detail::DrawCommand::DrawText, payloadSize);
    appendFloat(_commands, x); appendFloat(_commands, y); appendFloat(_commands, fontSize);
    appendColor(_commands, color);
    detail::appendU32(_commands, static_cast<std::uint32_t>(text.size()));
    detail::appendBytes(_commands, text.data(), text.size());
    ++_commandCount;
}
void Renderer::drawImage(float x, float y, float width, float height, std::string_view path, bool squircle) {
    if (path.empty())
        throw std::invalid_argument("Image path must not be empty.");
    if (path.size() > std::numeric_limits<std::uint32_t>::max())
        throw std::length_error("Image path is too large.");

    const std::size_t payloadSize = 21 + path.size();
    beginCommand(_commands, detail::DrawCommand::DrawImage, payloadSize);
    appendFloat(_commands, x);
    appendFloat(_commands, y);
    appendFloat(_commands, width);
    appendFloat(_commands, height);
    appendBool(_commands, squircle);
    detail::appendU32(_commands, static_cast<std::uint32_t>(path.size()));
    detail::appendBytes(_commands, path.data(), path.size());
    ++_commandCount;
}
std::size_t Renderer::commandCount() const noexcept { return _commandCount; }
void Renderer::reset() noexcept {
    _commands.clear();
    _commandCount = 0;
}
} // namespace WidgiesSDK
