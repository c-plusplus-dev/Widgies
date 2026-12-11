#pragma once

#include <array>
#include <cstddef>
#include <cstdint>

#include <mach/mach.h>

class CpuMonitor {
public:
    static constexpr std::size_t HistorySize = 60;

    CpuMonitor();
    ~CpuMonitor();

    CpuMonitor(const CpuMonitor&) = delete;
    CpuMonitor& operator=(const CpuMonitor&) = delete;

    [[nodiscard]] bool update();

    [[nodiscard]] int usage() const noexcept {
        return _usage;
    }

    [[nodiscard]] const std::array<int, HistorySize>& history() const noexcept {
        return _usages;
    }

private:
    mach_port_t _host = MACH_PORT_NULL;

    int _usage = 0;
    std::array<int, HistorySize> _usages{};

    std::uint64_t _previousTotalTicks = 0;
    std::uint64_t _previousIdleTicks = 0;

    bool _hasPreviousSample = false;
};