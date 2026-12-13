#ifndef WIDGIESSDK_PROTOCOL_H
#define WIDGIESSDK_PROTOCOL_H

#include <cstddef>
#include <cstdint>
#include <iosfwd>
#include <string>
#include <vector>

namespace WidgiesSDK::detail {

inline constexpr std::uint16_t ProtocolVersion = 1;
inline constexpr std::uint32_t MaximumMessageSize = 16U * 1024U * 1024U;

enum class MessageType : std::uint16_t {
    Initialize = 1,
    Ready = 2,
    Frame = 3,
    FrameResult = 4,
    Shutdown = 5,
    Error = 6
};

enum class DrawCommand : std::uint16_t {
    Clear = 1,
    FillRect = 2,
    DrawRect = 3,
    DrawLine = 4,
    FillCircle = 5,
    DrawCircle = 6,
    DrawText = 7,
    DrawImage = 8
};

struct Message {
    MessageType type{};
    std::vector<std::byte> payload;
};

bool readMessage(std::istream& input, Message& message, std::string& error);
bool writeMessage(std::ostream& output, MessageType type, const std::vector<std::byte>& payload, std::string& error);

void appendU16(std::vector<std::byte>& out, std::uint16_t value);
void appendU32(std::vector<std::byte>& out, std::uint32_t value);
void appendFloat(std::vector<std::byte>& out, float value);
void appendBytes(std::vector<std::byte>& out, const void* data, std::size_t size);

bool readU8(const std::vector<std::byte>& data, std::size_t& offset, std::uint8_t& value);
bool readU16(const std::vector<std::byte>& data, std::size_t& offset, std::uint16_t& value);
bool readU32(const std::vector<std::byte>& data, std::size_t& offset, std::uint32_t& value);
bool readFloat(const std::vector<std::byte>& data, std::size_t& offset, float& value);

} // namespace WidgiesSDK::detail

#endif
