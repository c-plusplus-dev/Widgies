#include "RamMonitor.hpp"

#include <algorithm>
#include <utility>

#include <mach/host_info.h>
#include <sys/sysctl.h>

RamMonitor::RamMonitor()
    : _host(mach_host_self()) {
    std::size_t size = sizeof(_totalBytes);
    if (sysctlbyname("hw.memsize", &_totalBytes, &size, nullptr, 0) != 0)
        _totalBytes = 0;

    if (_host != MACH_PORT_NULL && host_page_size(_host, &_pageSize) != KERN_SUCCESS)
        _pageSize = 0;
}

RamMonitor::~RamMonitor() {
    if (_host != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), _host);
        _host = MACH_PORT_NULL;
    }
}

bool RamMonitor::update() {
    const auto now = std::chrono::steady_clock::now();
    constexpr auto SampleInterval = std::chrono::milliseconds(2500);

    if (_lastSample.time_since_epoch().count() != 0
        && now - _lastSample < SampleInterval)
        return false;

    _lastSample = now;

    if (_host == MACH_PORT_NULL || _pageSize == 0 || _totalBytes == 0)
        return false;

    vm_statistics64_data_t statistics{};
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(
            _host,
            HOST_VM_INFO64,
            reinterpret_cast<host_info64_t>(&statistics),
            &count) != KERN_SUCCESS)
        return false;

    const std::uint64_t usedPages =
        static_cast<std::uint64_t>(statistics.active_count)
        + static_cast<std::uint64_t>(statistics.inactive_count)
        + static_cast<std::uint64_t>(statistics.wire_count)
        + static_cast<std::uint64_t>(statistics.compressor_page_count);

    _usedBytes = usedPages * static_cast<std::uint64_t>(_pageSize);

    const double ratio = static_cast<double>(_usedBytes)
        / static_cast<double>(_totalBytes);
    _usage = std::clamp(static_cast<int>(ratio * 100.0 + 0.5), 0, 100);

    std::move(_history.begin() + 1, _history.end(), _history.begin());
    _history.back() = _usage;

    return true;
}
