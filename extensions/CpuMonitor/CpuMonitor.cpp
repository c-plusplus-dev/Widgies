#include "CpuMonitor.hpp"

#include <algorithm>
#include <chrono>

#include <mach/mach.h>
#include <mach/host_info.h>

int cpuUsage = 0;
int cpuUsages[cpuUsagesCount] = {};

static auto lastCpuUpdate =
    std::chrono::steady_clock::now() - std::chrono::seconds(10);

static constexpr auto cpuUpdateInterval =
    std::chrono::seconds(0);

static uint64_t previousTotalTicks = 0;
static uint64_t previousIdleTicks = 0;
static mach_port_t host = mach_host_self();
int getCpuUsage() {
    host_cpu_load_info_data_t cpuInfo;
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;

    if (host_statistics(
            host,
            HOST_CPU_LOAD_INFO,
            reinterpret_cast<host_info_t>(&cpuInfo),
            &count
        ) != KERN_SUCCESS)
    {
        return 0;
    }

    uint64_t user   = cpuInfo.cpu_ticks[CPU_STATE_USER];
    uint64_t system = cpuInfo.cpu_ticks[CPU_STATE_SYSTEM];
    uint64_t idle   = cpuInfo.cpu_ticks[CPU_STATE_IDLE];
    uint64_t nice   = cpuInfo.cpu_ticks[CPU_STATE_NICE];

    uint64_t total = user + system + idle + nice;

    if (previousTotalTicks == 0) {
        previousTotalTicks = total;
        previousIdleTicks = idle;
        return 0;
    }

    uint64_t totalDiff = total - previousTotalTicks;
    uint64_t idleDiff = idle - previousIdleTicks;

    previousTotalTicks = total;
    previousIdleTicks = idle;

    if (totalDiff == 0)
        return 0;

    double usage = 100.0 * (1.0 - (double)idleDiff / (double)totalDiff);

    return std::clamp(
        static_cast<int>(usage + 0.5),
        0,
        100
    );
}

void calculateCpuUsage() {
    auto now = std::chrono::steady_clock::now();

    if (now - lastCpuUpdate < cpuUpdateInterval) {
        cpuUsage = cpuUsages[cpuUsagesCount - 1];
        return;
    }

    lastCpuUpdate = now;

    cpuUsage = getCpuUsage();

    for (int i = 0; i < cpuUsagesCount - 1; i++) {
        cpuUsages[i] = cpuUsages[i + 1];
    }

    cpuUsages[cpuUsagesCount - 1] = cpuUsage;
}