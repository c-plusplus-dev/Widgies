#ifndef WIDGIES_RAMMONITOR_HPP
#define WIDGIES_RAMMONITOR_HPP

#include <array>
#include <chrono>
#include <cstddef>
#include <cstdint>

#include <mach/mach.h>

class RamMonitor {
public:
    static constexpr std::size_t HistorySize = 60;

    RamMonitor();
    ~RamMonitor();

    RamMonitor(const RamMonitor&) = delete;
    RamMonitor& operator=(const RamMonitor&) = delete;

    [[nodiscard]] bool update();

    [[nodiscard]] int usage() const noexcept { return _usage; }
    [[nodiscard]] std::uint64_t usedBytes() const noexcept { return _usedBytes; }
    [[nodiscard]] std::uint64_t totalBytes() const noexcept { return _totalBytes; }

    [[nodiscard]] const std::array<int, HistorySize>& history() const noexcept {
        return _history;
    }

private:
    mach_port_t _host{MACH_PORT_NULL};
    vm_size_t _pageSize{};
    std::uint64_t _totalBytes{};
    std::uint64_t _usedBytes{};
    int _usage{};
    std::array<int, HistorySize> _history{};
    std::chrono::steady_clock::time_point _lastSample{};
};

#endif
