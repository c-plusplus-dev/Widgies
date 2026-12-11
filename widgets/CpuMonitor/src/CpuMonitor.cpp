#include "CpuMonitor.hpp"

#include <algorithm>
#include <cmath>

#include <mach/host_info.h>

CpuMonitor::CpuMonitor()
    : _host(mach_host_self()) {
}

CpuMonitor::~CpuMonitor() {
    if (_host != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), _host);
        _host = MACH_PORT_NULL;
    }
}

bool CpuMonitor::update() {
    if (_host == MACH_PORT_NULL)
        return false;

    host_cpu_load_info_data_t cpuInfo{};
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;

    if (host_statistics(
            _host,
            HOST_CPU_LOAD_INFO,
            reinterpret_cast<host_info_t>(&cpuInfo),
            &count
        ) != KERN_SUCCESS) {
        return false;
    }

    const std::uint64_t user =
        cpuInfo.cpu_ticks[CPU_STATE_USER];

    const std::uint64_t system =
        cpuInfo.cpu_ticks[CPU_STATE_SYSTEM];

    const std::uint64_t idle =
        cpuInfo.cpu_ticks[CPU_STATE_IDLE];

    const std::uint64_t nice =
        cpuInfo.cpu_ticks[CPU_STATE_NICE];

    const std::uint64_t total = user + system + idle + nice;

    // First sample only establishes our baseline.
    if (!_hasPreviousSample ||
        total < _previousTotalTicks ||
        idle < _previousIdleTicks) {

        _previousTotalTicks = total;
        _previousIdleTicks = idle;
        _hasPreviousSample = true;

        return false;
    }

    const std::uint64_t totalDiff =
        total - _previousTotalTicks;

    const std::uint64_t idleDiff =
        idle - _previousIdleTicks;

    _previousTotalTicks = total;
    _previousIdleTicks = idle;

    if (totalDiff == 0)
        return false;

    // Protect against unexpected counter differences.
    const std::uint64_t validIdleDiff =
        std::min(idleDiff, totalDiff);

    const double idleRatio =
        static_cast<double>(validIdleDiff) /
        static_cast<double>(totalDiff);

    const double calculatedUsage =
        100.0 * (1.0 - idleRatio);

    _usage = std::clamp(
        static_cast<int>(std::lround(calculatedUsage)),
        0,
        100
    );

    // Move the history one position to the left.
    std::move(
        _usages.begin() + 1,
        _usages.end(),
        _usages.begin()
    );

    // Store the newest measurement.
    _usages.back() = _usage;

    return true;
}