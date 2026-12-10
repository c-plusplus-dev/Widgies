#include "WidgiesSDK/WidgiesSDK.h"

#include <cmath>
#include <iostream>
#include <string>

#include "Protocol.h"

namespace WidgiesSDK {
namespace {
using detail::Message;
using detail::MessageType;

std::vector<std::byte> makeErrorPayload(std::uint16_t code, const std::string& message) {
    std::vector<std::byte> payload;
    detail::appendU16(payload, code);
    detail::appendU32(payload, static_cast<std::uint32_t>(message.size()));
    detail::appendBytes(payload, message.data(), message.size());
    return payload;
}

void sendError(std::uint16_t code, const std::string& message) {
    std::string ignored;
    const auto payload = makeErrorPayload(code, message);
    detail::writeMessage(std::cout, MessageType::Error, payload, ignored);
}

bool parseInitialize(const Message& message, float& width, float& height, std::string& error) {
    if (message.payload.size() != 10) {
        error = "Initialize payload must be exactly 10 bytes.";
        return false;
    }
    std::size_t offset = 0;
    std::uint16_t version{};
    if (!detail::readU16(message.payload, offset, version)
        || !detail::readFloat(message.payload, offset, width)
        || !detail::readFloat(message.payload, offset, height)) {
        error = "Malformed Initialize payload.";
        return false;
    }
    if (version != detail::ProtocolVersion) {
        error = "Unsupported Widgies IPC protocol version.";
        return false;
    }
    if (!std::isfinite(width) || !std::isfinite(height) || width <= 0.0F || height <= 0.0F) {
        error = "Widget dimensions must be finite and greater than zero.";
        return false;
    }
    return true;
}

bool parseFrame(const Message& message, float& dt, float& width, float& height,
                std::vector<InputEvent>& events, std::string& error) {
    std::size_t offset = 0;
    std::uint32_t eventCount{};
    if (!detail::readFloat(message.payload, offset, dt)
        || !detail::readFloat(message.payload, offset, width)
        || !detail::readFloat(message.payload, offset, height)
        || !detail::readU32(message.payload, offset, eventCount)) {
        error = "Frame payload is missing dt, dimensions, or event count.";
        return false;
    }
    if (!std::isfinite(dt) || dt < 0.0F) {
        error = "Frame dt must be finite and non-negative.";
        return false;
    }
    if (!std::isfinite(width) || !std::isfinite(height) || width <= 0.0F || height <= 0.0F) {
        error = "Frame dimensions must be finite and greater than zero.";
        return false;
    }
    if (eventCount > 100000U) {
        error = "Frame contains too many input events.";
        return false;
    }

    events.clear();
    events.reserve(eventCount);
    for (std::uint32_t i = 0; i < eventCount; ++i) {
        std::uint16_t type{};
        std::uint32_t payloadSize{};
        if (!detail::readU16(message.payload, offset, type)
            || !detail::readU32(message.payload, offset, payloadSize)
            || payloadSize > message.payload.size() - offset) {
            error = "Malformed input event record.";
            return false;
        }
        const std::size_t end = offset + payloadSize;
        InputEvent event{};
        event.type = static_cast<InputEventType>(type);
        bool valid = true;

        switch (event.type) {
            case InputEventType::Key: {
                std::uint8_t pressed{}, repeat{};
                valid = payloadSize == 6
                     && detail::readU32(message.payload, offset, event.keyCode)
                     && detail::readU8(message.payload, offset, pressed)
                     && detail::readU8(message.payload, offset, repeat)
                     && pressed <= 1 && repeat <= 1;
                event.pressed = pressed != 0;
                event.repeat = repeat != 0;
                break;
            }
            case InputEventType::MouseMove:
                valid = payloadSize == 8
                     && detail::readFloat(message.payload, offset, event.x)
                     && detail::readFloat(message.payload, offset, event.y)
                     && std::isfinite(event.x) && std::isfinite(event.y);
                break;
            case InputEventType::MouseButton: {
                std::uint8_t pressed{};
                valid = payloadSize == 10
                     && detail::readU8(message.payload, offset, event.button)
                     && detail::readU8(message.payload, offset, pressed)
                     && detail::readFloat(message.payload, offset, event.x)
                     && detail::readFloat(message.payload, offset, event.y)
                     && pressed <= 1 && std::isfinite(event.x) && std::isfinite(event.y);
                event.pressed = pressed != 0;
                break;
            }
            case InputEventType::MouseScroll:
                valid = payloadSize == 8
                     && detail::readFloat(message.payload, offset, event.deltaX)
                     && detail::readFloat(message.payload, offset, event.deltaY)
                     && std::isfinite(event.deltaX) && std::isfinite(event.deltaY);
                break;
            case InputEventType::Focus: {
                std::uint8_t focused{};
                valid = payloadSize == 1
                     && detail::readU8(message.payload, offset, focused)
                     && focused <= 1;
                event.focused = focused != 0;
                break;
            }
            default:
                offset = end;
                continue;
        }
        if (!valid || offset != end) {
            error = "Input event has an invalid payload.";
            return false;
        }
        events.push_back(event);
    }
    if (offset != message.payload.size()) {
        error = "Frame payload contains trailing bytes.";
        return false;
    }
    return true;
}
} // namespace

int Widget::run(const LoopFunction& function) {
    if (!function) {
        std::cerr << "WidgiesSDK: Widget::run requires a valid callback.\n";
        return 2;
    }

    Message message;
    std::string error;
    if (!detail::readMessage(std::cin, message, error)) {
        if (!error.empty()) std::cerr << "WidgiesSDK: " << error << '\n';
        return 1;
    }
    if (message.type != MessageType::Initialize) {
        sendError(1, "Expected Initialize as the first message.");
        return 1;
    }
    if (!parseInitialize(message, _width, _height, error)) {
        sendError(2, error);
        std::cerr << "WidgiesSDK: " << error << '\n';
        return 1;
    }
    if (!detail::writeMessage(std::cout, MessageType::Ready, {}, error)) {
        std::cerr << "WidgiesSDK: " << error << '\n';
        return 1;
    }

    while (true) {
        if (!detail::readMessage(std::cin, message, error)) {
            if (error.empty()) return 0; // Host closed stdin: clean shutdown.
            std::cerr << "WidgiesSDK: " << error << '\n';
            return 1;
        }
        if (message.type == MessageType::Shutdown) {
            if (!message.payload.empty()) {
                sendError(3, "Shutdown must have an empty payload.");
                return 1;
            }
            return 0;
        }
        if (message.type != MessageType::Frame) {
            sendError(4, "Expected Frame or Shutdown.");
            return 1;
        }
        if (!parseFrame(message, _dt, _width, _height, _events, error)) {
            sendError(5, error);
            std::cerr << "WidgiesSDK: " << error << '\n';
            return 1;
        }

        _renderer.reset();
        try {
            function(*this);
        } catch (const std::exception& exception) {
            sendError(6, exception.what());
            std::cerr << "WidgiesSDK: callback exception: " << exception.what() << '\n';
            return 1;
        } catch (...) {
            sendError(7, "Widget callback threw an unknown exception.");
            std::cerr << "WidgiesSDK: widget callback threw an unknown exception.\n";
            return 1;
        }

        std::vector<std::byte> payload;
        detail::appendU32(payload, static_cast<std::uint32_t>(_renderer.commandCount()));
        const auto& commands = _renderer._commands;
        payload.insert(payload.end(), commands.begin(), commands.end());
        if (!detail::writeMessage(std::cout, MessageType::FrameResult, payload, error)) {
            std::cerr << "WidgiesSDK: " << error << '\n';
            return 1;
        }
        ++_frameNumber;
    }
}
} // namespace WidgiesSDK
