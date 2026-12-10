#include "Protocol.h"

#include <bit>
#include <cstring>
#include <istream>
#include <limits>
#include <ostream>

namespace WidgiesSDK::detail {

namespace {

bool readExact(std::istream& input, void* destination, std::size_t size) {
    if (size == 0) return true;
    input.read(static_cast<char*>(destination), static_cast<std::streamsize>(size));
    return input.gcount() == static_cast<std::streamsize>(size);
}

bool readHeader(std::istream& input, std::uint16_t& type, std::uint32_t& size, bool& cleanEof) {
    std::byte header[6]{};
    input.read(reinterpret_cast<char*>(header), 6);
    const auto count = input.gcount();
    if (count == 0 && input.eof()) {
        cleanEof = true;
        return false;
    }
    if (count != 6) return false;

    const auto* bytes = reinterpret_cast<const std::uint8_t*>(header);
    type = static_cast<std::uint16_t>(bytes[0] | (static_cast<std::uint16_t>(bytes[1]) << 8U));
    size = static_cast<std::uint32_t>(bytes[2])
         | (static_cast<std::uint32_t>(bytes[3]) << 8U)
         | (static_cast<std::uint32_t>(bytes[4]) << 16U)
         | (static_cast<std::uint32_t>(bytes[5]) << 24U);
    return true;
}

} // namespace

void appendU16(std::vector<std::byte>& out, std::uint16_t value) {
    out.push_back(static_cast<std::byte>(value & 0xFFU));
    out.push_back(static_cast<std::byte>((value >> 8U) & 0xFFU));
}

void appendU32(std::vector<std::byte>& out, std::uint32_t value) {
    for (unsigned int shift = 0; shift < 32; shift += 8)
        out.push_back(static_cast<std::byte>((value >> shift) & 0xFFU));
}

void appendFloat(std::vector<std::byte>& out, float value) {
    static_assert(sizeof(float) == sizeof(std::uint32_t));
    appendU32(out, std::bit_cast<std::uint32_t>(value));
}

void appendBytes(std::vector<std::byte>& out, const void* data, std::size_t size) {
    if (size == 0) return;
    const auto* first = static_cast<const std::byte*>(data);
    out.insert(out.end(), first, first + size);
}

bool readU8(const std::vector<std::byte>& data, std::size_t& offset, std::uint8_t& value) {
    if (offset >= data.size()) return false;
    value = std::to_integer<std::uint8_t>(data[offset++]);
    return true;
}

bool readU16(const std::vector<std::byte>& data, std::size_t& offset, std::uint16_t& value) {
    std::uint8_t a{}, b{};
    if (!readU8(data, offset, a) || !readU8(data, offset, b)) return false;
    value = static_cast<std::uint16_t>(a | (static_cast<std::uint16_t>(b) << 8U));
    return true;
}

bool readU32(const std::vector<std::byte>& data, std::size_t& offset, std::uint32_t& value) {
    std::uint8_t bytes[4]{};
    for (auto& byte : bytes) if (!readU8(data, offset, byte)) return false;
    value = static_cast<std::uint32_t>(bytes[0])
          | (static_cast<std::uint32_t>(bytes[1]) << 8U)
          | (static_cast<std::uint32_t>(bytes[2]) << 16U)
          | (static_cast<std::uint32_t>(bytes[3]) << 24U);
    return true;
}

bool readFloat(const std::vector<std::byte>& data, std::size_t& offset, float& value) {
    std::uint32_t bits{};
    if (!readU32(data, offset, bits)) return false;
    value = std::bit_cast<float>(bits);
    return true;
}

bool readMessage(std::istream& input, Message& message, std::string& error) {
    std::uint16_t type{};
    std::uint32_t size{};
    bool cleanEof = false;
    if (!readHeader(input, type, size, cleanEof)) {
        if (cleanEof) {
            error.clear();
            return false;
        }
        error = "Unexpected EOF while reading a message header.";
        return false;
    }
    if (size > MaximumMessageSize) {
        error = "Incoming message exceeds the 16 MiB limit.";
        return false;
    }

    message.type = static_cast<MessageType>(type);
    message.payload.resize(size);
    if (!readExact(input, message.payload.data(), size)) {
        error = "Unexpected EOF while reading a message payload.";
        return false;
    }
    error.clear();
    return true;
}

bool writeMessage(std::ostream& output, MessageType type, const std::vector<std::byte>& payload, std::string& error) {
    if (payload.size() > MaximumMessageSize || payload.size() > std::numeric_limits<std::uint32_t>::max()) {
        error = "Outgoing message exceeds the 16 MiB limit.";
        return false;
    }

    std::vector<std::byte> packet;
    packet.reserve(6 + payload.size());
    appendU16(packet, static_cast<std::uint16_t>(type));
    appendU32(packet, static_cast<std::uint32_t>(payload.size()));
    packet.insert(packet.end(), payload.begin(), payload.end());

    output.write(reinterpret_cast<const char*>(packet.data()), static_cast<std::streamsize>(packet.size()));
    output.flush();
    if (!output) {
        error = "Failed to write to the host pipe.";
        return false;
    }
    error.clear();
    return true;
}

} // namespace WidgiesSDK::detail
