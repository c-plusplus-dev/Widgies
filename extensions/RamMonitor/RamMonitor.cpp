#include "RamMonitor.hpp"

#include <algorithm>
#include <chrono>

#include <mach/mach.h>
#include <mach/host_info.h>
#include <sys/sysctl.h>

int ramUsage = 0;
int ramUsages[ramUsagesCount] = {};

unsigned long long ramUsedBytes = 0;
unsigned long long ramTotalBytes = 0;

static auto lastRamUpdate =
    std::chrono::steady_clock::now() - std::chrono::seconds(10);

static constexpr auto ramUpdateInterval =
    std::chrono::seconds(0);

static void loadTotalRam() {
    size_t size = sizeof(ramTotalBytes);
    sysctlbyname("hw.memsize", &ramTotalBytes, &size, nullptr, 0);
}

int getRamUsage() {
    static bool initialized = false;

    if (!initialized) {
        loadTotalRam();
        initialized = true;
    }

    vm_statistics64_data_t vmStats;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;

    if (host_statistics64(
            mach_host_self(),
            HOST_VM_INFO64,
            reinterpret_cast<host_info64_t>(&vmStats),
            &count
        ) != KERN_SUCCESS)
    {
        return 0;
    }

    vm_size_t pageSize;
    host_page_size(mach_host_self(), &pageSize);

    uint64_t used =
        (
            vmStats.active_count +
            vmStats.inactive_count +
            vmStats.wire_count +
            vmStats.compressor_page_count
        ) * pageSize;

    ramUsedBytes = used;

    double usage = 100.0 * (double)ramUsedBytes / (double)ramTotalBytes;

    return std::clamp(
        static_cast<int>(usage + 0.5),
        0,
        100
    );
}

void calculateRamUsage() {
    auto now = std::chrono::steady_clock::now();

    if (now - lastRamUpdate < ramUpdateInterval) {
        ramUsage = ramUsages[ramUsagesCount - 1];
        return;
    }

    lastRamUpdate = now;

    ramUsage = getRamUsage();

    for (int i = 0; i < ramUsagesCount - 1; i++) {
        ramUsages[i] = ramUsages[i + 1];
    }

    ramUsages[ramUsagesCount - 1] = ramUsage;
}