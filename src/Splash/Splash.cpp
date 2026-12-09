//
// Created by Ayaan Banday on 2026-07-19.
//

#include "Splash.h"

#include <csignal>

Splash::~Splash() {
    stop();
}

bool Splash::start(const std::filesystem::path& executable) {
    int fds[2];

    if (pipe(fds) == -1)
        return false;

    pid = fork();

    if (pid == 0) {
        // Child

        dup2(fds[0], STDIN_FILENO);

        close(fds[0]);
        close(fds[1]);

        execl(executable.c_str(), executable.c_str(), nullptr);

        _exit(1);
    }

    // Parent

    close(fds[0]);

    writeFd = fds[1];

    return true;
}

void Splash::progress(const int value) const {
    dprintf(writeFd, "PROGRESS %d\n", value);
}

void Splash::status(const int value) const {
    dprintf(writeFd, "STATUS %d\n", value);
}

void Splash::stop() {
    if (writeFd != -1) {
        close(writeFd);
        writeFd = -1;
    }

    if (pid <= 0)
        return;

    // Ask nicely first.
    if (kill(pid, SIGTERM) == -1 && errno != ESRCH) {
        pid = -1;
        return;
    }

    // Give it a moment to exit on its own before escalating.
    for (int i = 0; i < 50; ++i) { // ~500ms
        int status;
        const pid_t result = waitpid(pid, &status, WNOHANG);
        if (result == pid) {
            pid = -1;
            return;
        }
        if (result == -1) {
            pid = -1;
            return;
        }
        usleep(10000); // 10ms
    }

    // Still alive — force it.
    kill(pid, SIGKILL);
    int status;
    waitpid(pid, &status, 0);

    pid = -1;
}
