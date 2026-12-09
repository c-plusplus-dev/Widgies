//
// Created by Ayaan Banday on 2025-11-29.
//

#ifndef WIDGIES_HELPERS_H
#define WIDGIES_HELPERS_H
#include <cstdlib>

inline const char* getUserHome() {
    const char* home = std::getenv("HOME");
    if (!home) {
        home = std::getenv("USERPROFILE"); // Windows fallback
    }
    if (!home) {
        home = ""; // ultimate fallback
    }
    return home;
}

inline std::string fmt(const char* fmt_str, ...) {
    char buf[1024];  // temporary stack buffer

    va_list args;
    va_start(args, fmt_str);
    vsnprintf(buf, sizeof(buf), fmt_str, args);
    va_end(args);

    return {buf};  // copy into std::string
}

inline std::vector<std::string> split(const std::string& s, char delimiter) {
    std::vector<std::string> result;
    std::string current;

    for (char c : s) {
        if (c == delimiter) {
            result.push_back(current);
            current.clear();
        } else {
            current += c;
        }
    }

    result.push_back(current); // last part
    return result;
}

#endif // WIDGIES_HELPERS_H