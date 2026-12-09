//
// Created by Ayaan Banday on 2026-07-19.
//

#ifndef WIDGIES_SPLASH_H
#define WIDGIES_SPLASH_H


#include <unistd.h>
#include <sys/types.h>
#include <cstdio>
#include <cstring>
#include <filesystem>

class Splash {
    int writeFd = -1;
    pid_t pid = -1;

public:
    ~Splash();

    bool start(const std::filesystem::path& executable);

    void progress(int value) const;

    void status(int value) const;

    void stop();
};


#endif //WIDGIES_SPLASH_H
