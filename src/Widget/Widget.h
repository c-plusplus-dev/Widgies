//
// Created by Ayaan Banday on 2025-11-15.
//

#ifndef WIDGIES_WIDGET_H
#define WIDGIES_WIDGET_H

#include <filesystem>
#include <string>
#include <vector>
#include <toml++/toml.hpp>
#include "Render/Render.h"
#include "Window/Window.h"

namespace fs = std::filesystem;

class Widget {
public:
    fs::path pathToWidget;
    fs::path mainDirectory;
    int x = 10, y = 10;
    double width = 0, height = 0;

    Widget();
    ~Widget();

    Widget(const Widget&) = delete;
    Widget& operator=(const Widget&) = delete;

    Widget(Widget&& other) noexcept;
    Widget& operator=(Widget&& other) noexcept;

    void setDraw(const fs::path &pathToWidget);
    void setMainDirectory(const fs::path &mainDirectory);

    // Compiles the widget's .gum source via the gum compiler. Returns
    // false (and leaves an error on stderr/stdout) if compilation failed.
    [[nodiscard]] bool build(const fs::path &gumCompiler) const;

    // Runs the compiled widget once against sampleEncodedData and records
    // the bounding box of everything it draws into width/height. Meant to
    // be called once after build(), before createWindow().
    void computeBounds();

    // Creates this widget's own on-screen window, sized to width/height
    // and positioned at (x, y) using a top-left screen origin (y grows
    // downward, matching how the widget's own content is authored).
    // screenHeight converts that into Cocoa's native bottom-left window
    // coordinate system. Requires computeBounds() to have run first.
    void createWindow(CGFloat screenHeight);

    // This widget's own MyView, for use with render(). Null until
    // createWindow() has been called.
    [[nodiscard]] MyView view() const;

    // Runs the compiled widget against encodedData and forwards every
    // primitive it emits to the given view.
    void render(MyView view, Font font);
    void render(const std::vector<std::string>& lines, MyView view, Font font) const;

    void startDisplayLink(double frameInterval, Font font);
    void stopDisplayLink();

    toml::parse_result& manifest();
    void saveManifest();

private:
    // Runs the compiled widget binary with encodedData as its argument and
    // returns its stdout, one line per element.
    [[nodiscard]] std::vector<std::string> execute();

    [[nodiscard]] std::string computeSourceHash(const fs::path& path) const;
    void writeSourceHash(const fs::path& hashFile, const fs::path& path) const;

    bool startExecutable();
    void stopExecutable();

    bool writeToExecutable(const std::string& data);

    WindowHandler window;

    void* displayTimer = nullptr;
    std::atomic<bool> displayRunning = false;
    bool running = false;
    FILE* toEXE = nullptr;
    FILE* fromEXE = nullptr;
    pid_t pid = -1;

    toml::parse_result _manifest;
    bool computedManifest = false;
};


#endif //WIDGIES_WIDGET_H
