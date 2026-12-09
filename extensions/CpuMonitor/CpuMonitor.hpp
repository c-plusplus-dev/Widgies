#pragma once

constexpr int cpuUsagesCount = 60;

extern int cpuUsage;
extern int cpuUsages[cpuUsagesCount];

int getCpuUsage();

void calculateCpuUsage();
