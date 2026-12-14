#ifndef WIDGIES_WIDGET_H
#define WIDGIES_WIDGET_H

#include <atomic>
#include <chrono>
#include <cstdio>
#include <filesystem>
#include <string>
#include <vector>
#include <sys/types.h>
#include <toml++/toml.hpp>

#include "Render/Render.h"
#include "Window/Window.h"
#include "Widget/WidgetProtocol.h"

#ifndef WIDGIES_CMAKE_EXECUTABLE
#define WIDGIES_CMAKE_EXECUTABLE "/opt/homebrew/bin/cmake"
#endif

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

    void setDraw(const fs::path& pathToWidget);
    void setMainDirectory(const fs::path& mainDirectory);

    // SDK widgets either build with CMake or use the prebuilt executable from [build].executable.
    // Older manifests without that key keep using the Gum compiler.
    [[nodiscard]] bool build(const fs::path& gumCompiler);

    // Performs the initial widget frame and determines a content-based size
    // for SDK widgets unless explicit dimensions are present in the manifest.
    void computeBounds();

    void createWindow(CGFloat screenHeight);
    [[nodiscard]] MyView view() const;

    void render(MyView view, Font font);
    void render(const std::vector<std::string>& lines, MyView view, Font font) const;
    void render(const WidgetIPC::FrameResult& frame, MyView view, Font font) const;

    void startDisplayLink(double frameInterval, Font font);
    void stopDisplayLink();

    [[nodiscard]] double targetFrameMS();
    toml::parse_result& manifest();
    void saveManifest();

private:
    [[nodiscard]] std::vector<std::string> executeLegacy();
    [[nodiscard]] bool executeFrame(WidgetIPC::FrameResult& frame,
                                    const std::vector<ViewInputEvent>& events);

    [[nodiscard]] std::string computeSourceHash(const fs::path& path) const;
    void writeSourceHash(const fs::path& hashFile, const fs::path& path) const;

    [[nodiscard]] fs::path sdkExecutablePath() const;
    bool startExecutable();
    bool startLegacyExecutable();
    bool startSDKExecutable();
    void stopExecutable();
    bool writeToExecutable(const std::string& data);

    void stopDisplayQueue();

    WindowHandler window;

    void* displayTimer = nullptr;
    void* displayQueue = nullptr;
    std::atomic<bool> displayRunning{false};
    std::atomic<bool> frameQueued{false};

    bool running = false;
    bool usesSDKProtocol = false;
    bool hasInitialFrame = false;
    FILE* toEXE = nullptr;
    FILE* fromEXE = nullptr;
    int ipcInput = -1;
    int ipcOutput = -1;
    pid_t pid = -1;

    std::chrono::steady_clock::time_point lastFrameTime{};
    WidgetIPC::FrameResult initialFrame;

    toml::parse_result _manifest;
    bool computedManifest = false;
};

#endif // WIDGIES_WIDGET_H
