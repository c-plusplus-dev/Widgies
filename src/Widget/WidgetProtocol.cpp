#include "WidgetProtocol.h"

#include <bit>
#include <cstddef>
#include <cerrno>
#include <cmath>
#include <cstring>
#include <limits>
#include <poll.h>
#include <unistd.h>
#include <utility>

namespace WidgetIPC {
namespace {

enum class MessageType : std::uint16_t {
    Initialize = 1,
    Ready = 2,
    Frame = 3,
    FrameResult = 4,
    Shutdown = 5,
    Error = 6
};

struct Message {
    MessageType type{};
    std::vector<std::uint8_t> payload;
};

void appendU16(std::vector<std::uint8_t>& out, std::uint16_t value) {
    out.push_back(static_cast<std::uint8_t>(value & 0xFFU));
    out.push_back(static_cast<std::uint8_t>((value >> 8U) & 0xFFU));
}

void appendU32(std::vector<std::uint8_t>& out, std::uint32_t value) {
    for (unsigned int shift = 0; shift < 32; shift += 8)
        out.push_back(static_cast<std::uint8_t>((value >> shift) & 0xFFU));
}

void appendFloat(std::vector<std::uint8_t>& out, float value) {
    static_assert(sizeof(float) == sizeof(std::uint32_t));
    appendU32(out, std::bit_cast<std::uint32_t>(value));
}

void appendColor(std::vector<std::uint8_t>& out, const Color& color) {
    out.push_back(color.r);
    out.push_back(color.g);
    out.push_back(color.b);
    out.push_back(color.a);
}

bool readU8(const std::vector<std::uint8_t>& data, std::size_t& offset, std::uint8_t& value) {
    if (offset >= data.size()) return false;
    value = data[offset++];
    return true;
}

bool readU16(const std::vector<std::uint8_t>& data, std::size_t& offset, std::uint16_t& value) {
    std::uint8_t a{}, b{};
    if (!readU8(data, offset, a) || !readU8(data, offset, b)) return false;
    value = static_cast<std::uint16_t>(a | (static_cast<std::uint16_t>(b) << 8U));
    return true;
}

bool readU32(const std::vector<std::uint8_t>& data, std::size_t& offset, std::uint32_t& value) {
    std::uint8_t b[4]{};
    for (auto& byte : b) if (!readU8(data, offset, byte)) return false;
    value = static_cast<std::uint32_t>(b[0])
          | (static_cast<std::uint32_t>(b[1]) << 8U)
          | (static_cast<std::uint32_t>(b[2]) << 16U)
          | (static_cast<std::uint32_t>(b[3]) << 24U);
    return true;
}

bool readFloat(const std::vector<std::uint8_t>& data, std::size_t& offset, float& value) {
    std::uint32_t bits{};
    if (!readU32(data, offset, bits)) return false;
    value = std::bit_cast<float>(bits);
    return std::isfinite(value);
}

bool readColor(const std::vector<std::uint8_t>& data, std::size_t& offset, Color& color) {
    return readU8(data, offset, color.r)
        && readU8(data, offset, color.g)
        && readU8(data, offset, color.b)
        && readU8(data, offset, color.a);
}

bool readBool(const std::vector<std::uint8_t>& data, std::size_t& offset, bool& value) {
    std::uint8_t raw{};
    if (!readU8(data, offset, raw) || raw > 1) return false;
    value = raw != 0;
    return true;
}

bool writeAll(int fd, const std::uint8_t* data, std::size_t size, std::string& error) {
    std::size_t written = 0;
    while (written < size) {
        const ssize_t count = ::write(fd, data + written, size - written);
        if (count > 0) {
            written += static_cast<std::size_t>(count);
            continue;
        }
        if (count < 0 && errno == EINTR) continue;
        error = count == 0 ? "Pipe closed while writing." : std::string("Pipe write failed: ") + std::strerror(errno);
        return false;
    }
    return true;
}

bool readExact(int fd, std::uint8_t* data, std::size_t size, std::string& error) {
    std::size_t received = 0;
    while (received < size) {
        const ssize_t count = ::read(fd, data + received, size - received);
        if (count > 0) {
            received += static_cast<std::size_t>(count);
            continue;
        }
        if (count == 0) {
            error = received == 0 ? "Widget process closed its output pipe." : "Widget process closed its output pipe mid-message.";
            return false;
        }
        if (errno == EINTR) continue;
        error = std::string("Pipe read failed: ") + std::strerror(errno);
        return false;
    }
    return true;
}

bool sendMessage(int fd, MessageType type, const std::vector<std::uint8_t>& payload, std::string& error) {
    if (payload.size() > MaximumMessageSize
        || payload.size() > std::numeric_limits<std::uint32_t>::max()) {
        error = "Outgoing IPC message exceeds the 16 MiB limit.";
        return false;
    }

    std::vector<std::uint8_t> packet;
    packet.reserve(6 + payload.size());
    appendU16(packet, static_cast<std::uint16_t>(type));
    appendU32(packet, static_cast<std::uint32_t>(payload.size()));
    packet.insert(packet.end(), payload.begin(), payload.end());

    return writeAll(fd, packet.data(), packet.size(), error);
}

bool receiveMessage(int fd, Message& message, std::string& error) {
    std::uint8_t header[6]{};
    if (!readExact(fd, header, sizeof(header), error)) return false;

    const std::uint16_t type = static_cast<std::uint16_t>(
        header[0] | (static_cast<std::uint16_t>(header[1]) << 8U));
    const std::uint32_t payloadSize =
        static_cast<std::uint32_t>(header[2])
      | (static_cast<std::uint32_t>(header[3]) << 8U)
      | (static_cast<std::uint32_t>(header[4]) << 16U)
      | (static_cast<std::uint32_t>(header[5]) << 24U);

    if (payloadSize > MaximumMessageSize) {
        error = "Widget sent an IPC message exceeding the 16 MiB limit (payload size "
              + std::to_string(payloadSize) + " bytes).";
        return false;
    }

    message.type = static_cast<MessageType>(type);
    message.payload.resize(payloadSize);
    if (payloadSize != 0 && !readExact(fd, message.payload.data(), payloadSize, error))
        return false;

    error.clear();
    return true;
}

bool decodeError(const Message& message, std::string& error) {
    if (message.payload.size() < 6) {
        error = "Widget returned a malformed Error message.";
        return false;
    }

    std::size_t offset = 2;
    std::uint32_t length{};
    if (!readU32(message.payload, offset, length)
        || length != message.payload.size() - offset) {
        error = "Widget returned a malformed Error message.";
        return false;
    }

    error = "Widget error " + std::to_string(
        static_cast<unsigned int>(message.payload[0])
        | (static_cast<unsigned int>(message.payload[1]) << 8U))
        + ": " + std::string(message.payload.begin() + static_cast<std::ptrdiff_t>(offset),
                              message.payload.end());
    return true;
}

bool expectEmptyMessage(int fd, MessageType expected, std::string& error) {
    Message message;
    if (!receiveMessage(fd, message, error)) return false;
    if (message.type == MessageType::Error) {
        decodeError(message, error);
        return false;
    }
    if (message.type != expected || !message.payload.empty()) {
        error = "Widget sent an unexpected message during the IPC handshake.";
        return false;
    }
    return true;
}

bool parseDrawCommand(const std::vector<std::uint8_t>& payload,
                      std::size_t& offset, DrawCommand& command,
                      std::string& error) {
    std::uint16_t rawType{};
    std::uint32_t payloadSize{};
    if (!readU16(payload, offset, rawType) || !readU32(payload, offset, payloadSize)
        || payloadSize > payload.size() - offset) {
        error = "Malformed drawing command header.";
        return false;
    }

    const std::size_t end = offset + payloadSize;
    command = {};
    command.type = static_cast<DrawType>(rawType);
    bool valid = true;

    switch (command.type) {
        case DrawType::Clear:
            valid = payloadSize == 4 && readColor(payload, offset, command.color);
            break;
        case DrawType::FillRect:
            valid = payloadSize == 21
                 && readFloat(payload, offset, command.x)
                 && readFloat(payload, offset, command.y)
                 && readFloat(payload, offset, command.width)
                 && readFloat(payload, offset, command.height)
                 && readColor(payload, offset, command.color)
                 && readBool (payload, offset, command.squircle);
            break;
        case DrawType::DrawRect:
            valid = payloadSize == 25
                 && readFloat(payload, offset, command.x)
                 && readFloat(payload, offset, command.y)
                 && readFloat(payload, offset, command.width)
                 && readFloat(payload, offset, command.height)
                 && readColor(payload, offset, command.color)
                 && readFloat(payload, offset, command.thickness)
                 && readBool (payload, offset, command.squircle);
            break;
        case DrawType::DrawLine:
            valid = payloadSize == 24
                 && readFloat(payload, offset, command.x)
                 && readFloat(payload, offset, command.y)
                 && readFloat(payload, offset, command.x2)
                 && readFloat(payload, offset, command.y2)
                 && readColor(payload, offset, command.color)
                 && readFloat(payload, offset, command.thickness);
            break;
        case DrawType::FillCircle:
            valid = payloadSize == 16
                 && readFloat(payload, offset, command.x)
                 && readFloat(payload, offset, command.y)
                 && readFloat(payload, offset, command.value)
                 && readColor(payload, offset, command.color);
            break;
        case DrawType::DrawCircle:
            valid = payloadSize == 20
                 && readFloat(payload, offset, command.x)
                 && readFloat(payload, offset, command.y)
                 && readFloat(payload, offset, command.value)
                 && readColor(payload, offset, command.color);
            if (valid) valid = readFloat(payload, offset, command.thickness);
            break;
        case DrawType::DrawText: {
            std::uint32_t textLength{};
            valid = payloadSize >= 20
                 && readFloat(payload, offset, command.x)
                 && readFloat(payload, offset, command.y)
                 && readFloat(payload, offset, command.value)
                 && readColor(payload, offset, command.color)
                 && readU32(payload, offset, textLength)
                 && textLength == end - offset;
            if (valid) {
                command.text.assign(
                    reinterpret_cast<const char*>(payload.data() + offset), textLength);
                offset += textLength;
            }
            break;
        }
        case DrawType::DrawImage: {
            std::uint32_t pathLength{};
            valid = payloadSize >= 21
                 && readFloat(payload, offset, command.x)
                 && readFloat(payload, offset, command.y)
                 && readFloat(payload, offset, command.width)
                 && readFloat(payload, offset, command.height)
                 && readBool(payload, offset, command.squircle)
                 && readU32(payload, offset, pathLength)
                 && pathLength > 0
                 && pathLength == end - offset;
            if (valid) {
                command.text.assign(
                    reinterpret_cast<const char*>(payload.data() + offset), pathLength);
                offset += pathLength;
            }
            break;
        }
        default:
            // Length-prefixed commands added by a later protocol revision can be skipped.
            offset = end;
            return true;
    }

    if (!valid || offset != end) {
        error = "Drawing command has an invalid payload.";
        return false;
    }
    return true;
}

} // namespace

bool sendInitialize(int fd, float width, float height, std::string& error) {
    if (!std::isfinite(width) || !std::isfinite(height) || width <= 0.0F || height <= 0.0F) {
        error = "Initial widget dimensions must be finite and greater than zero.";
        return false;
    }
    std::vector<std::uint8_t> payload;
    appendU16(payload, ProtocolVersion);
    appendFloat(payload, width);
    appendFloat(payload, height);
    return sendMessage(fd, MessageType::Initialize, payload, error);
}

bool receiveReady(int fd, std::string& error) {
    pollfd descriptor{};
    descriptor.fd = fd;
    descriptor.events = POLLIN;

    int result = 0;
    do {
        result = ::poll(&descriptor, 1, 10000);
    } while (result < 0 && errno == EINTR);

    if (result == 0) {
        error = "Timed out waiting for the widget's Ready message.";
        return false;
    }
    if (result < 0) {
        error = std::string("IPC handshake poll failed: ") + std::strerror(errno);
        return false;
    }

    return expectEmptyMessage(fd, MessageType::Ready, error);
}

bool sendFrame(int fd, float dt, float width, float height,
               const std::vector<InputEvent>& events, std::string& error) {
    if (!std::isfinite(dt) || dt < 0.0F
        || !std::isfinite(width) || !std::isfinite(height)
        || width <= 0.0F || height <= 0.0F) {
        error = "Frame timing and dimensions must be finite and valid.";
        return false;
    }
    if (events.size() > 100000U) {
        error = "Too many input events in one frame.";
        return false;
    }

    std::vector<std::uint8_t> payload;
    appendFloat(payload, dt);
    appendFloat(payload, width);
    appendFloat(payload, height);
    appendU32(payload, static_cast<std::uint32_t>(events.size()));

    for (const auto& event : events) {
        std::vector<std::uint8_t> record;
        switch (event.type) {
            case InputType::Key:
                appendU32(record, event.keyCode);
                record.push_back(static_cast<std::uint8_t>(event.pressed ? 1 : 0));
                record.push_back(static_cast<std::uint8_t>(event.repeat ? 1 : 0));
                break;
            case InputType::MouseMove:
                if (!std::isfinite(event.x) || !std::isfinite(event.y)) {
                    error = "Mouse movement event contains non-finite coordinates.";
                    return false;
                }
                appendFloat(record, event.x);
                appendFloat(record, event.y);
                break;
            case InputType::MouseButton:
                if (!std::isfinite(event.x) || !std::isfinite(event.y)) {
                    error = "Mouse button event contains non-finite coordinates.";
                    return false;
                }
                record.push_back(event.button);
                record.push_back(event.pressed ? 1U : 0U);
                appendFloat(record, event.x);
                appendFloat(record, event.y);
                break;
            case InputType::MouseScroll:
                if (!std::isfinite(event.deltaX) || !std::isfinite(event.deltaY)) {
                    error = "Mouse scroll event contains non-finite deltas.";
                    return false;
                }
                appendFloat(record, event.deltaX);
                appendFloat(record, event.deltaY);
                break;
            case InputType::Focus:
                record.push_back(static_cast<std::uint8_t>(event.focused ? 1 : 0));
                break;
        }
        appendU16(payload, static_cast<std::uint16_t>(event.type));
        appendU32(payload, static_cast<std::uint32_t>(record.size()));
        payload.insert(payload.end(), record.begin(), record.end());
        if (payload.size() > MaximumMessageSize) {
            error = "Frame input exceeds the 16 MiB protocol limit.";
            return false;
        }
    }

    return sendMessage(fd, MessageType::Frame, payload, error);
}

bool receiveFrameResult(int fd, FrameResult& result, std::string& error) {
    Message message;
    if (!receiveMessage(fd, message, error)) return false;
    if (message.type == MessageType::Error) {
        decodeError(message, error);
        return false;
    }
    if (message.type != MessageType::FrameResult || message.payload.size() < 4) {
        error = "Widget did not return a valid FrameResult message.";
        return false;
    }

    std::size_t offset = 0;
    std::uint32_t commandCount{};
    if (!readU32(message.payload, offset, commandCount)
        || commandCount > (message.payload.size() - offset) / 6U) {
        error = "FrameResult contains an impossible command count.";
        return false;
    }

    result.commands.clear();
    result.commands.reserve(commandCount);
    for (std::uint32_t i = 0; i < commandCount; ++i) {
        DrawCommand command;
        if (!parseDrawCommand(message.payload, offset, command, error)) return false;
        if (static_cast<std::uint16_t>(command.type) >= static_cast<std::uint16_t>(DrawType::Clear)
            && static_cast<std::uint16_t>(command.type) <= static_cast<std::uint16_t>(DrawType::DrawImage))
            result.commands.push_back(std::move(command));
    }
    if (offset != message.payload.size()) {
        error = "FrameResult contains trailing bytes.";
        return false;
    }
    error.clear();
    return true;
}

bool sendShutdown(int fd, std::string& error) {
    return sendMessage(fd, MessageType::Shutdown, {}, error);
}

} // namespace WidgetIPC
