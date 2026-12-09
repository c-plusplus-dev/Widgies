//
// Created by Ayaan Banday on 2026-07-24.
//

#ifndef WIDGIES_RAMMONITOR_HPP
#define WIDGIES_RAMMONITOR_HPP

constexpr int ramUsagesCount = 60;

extern int ramUsage;
extern int ramUsages[ramUsagesCount];

extern unsigned long long ramUsedBytes;
extern unsigned long long ramTotalBytes;

int getRamUsage();

void calculateRamUsage();

#endif // WIDGIES_RAMMONITOR_HPP
