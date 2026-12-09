//
// Created by Ayaan Banday on 2025-11-15.
//

#include "Widget.h"
#include <Helpers.h>
#include <cstdio>
#include <iostream>
#include <limits>
#include <algorithm>
#include <fstream>
#include <sstream>
#import <Cocoa/Cocoa.h>

Widget::Widget() = default;

Widget::~Widget() {
    stopDisplayLink();
    stopExecutable();
    saveManifest();
}


Widget::Widget(Widget&& other) noexcept
    : pathToWidget(std::move(other.pathToWidget)),
      mainDirectory(std::move(other.mainDirectory)),
      x(other.x),
      y(other.y),
      width(other.width),
      height(other.height),
      window(std::move(other.window)),
      displayTimer(other.displayTimer),
      displayRunning(other.displayRunning.load())
{
    other.displayTimer = nullptr;
    other.displayRunning = false;
}


Widget& Widget::operator=(Widget&& other) noexcept {
    if (this != &other) {
        stopDisplayLink();

        pathToWidget = std::move(other.pathToWidget);
        mainDirectory = std::move(other.mainDirectory);

        x = other.x;
        y = other.y;
        width = other.width;
        height = other.height;

        window = std::move(other.window);

        displayTimer = other.displayTimer;
        displayRunning = other.displayRunning.load();

        other.displayTimer = nullptr;
        other.displayRunning = false;
    }

    return *this;
}

void Widget::setDraw(const fs::path& pathToWidget_) {
    pathToWidget = pathToWidget_;
}

void Widget::setMainDirectory(const fs::path& mainDirectory_) {
    mainDirectory = mainDirectory_;
}

bool Widget::build(const fs::path &gumCompiler) const {
    fs::path hashFile = mainDirectory / ".sourcehash";
    fs::path binary = mainDirectory / "build" / "main";
    fs::path widgetPacketHashFile = gumCompiler.parent_path() / ".widgetPacketHash";
    std::string currentHash = computeSourceHash(pathToWidget);
    std::string currentWidgetPacketHash = computeSourceHash(gumCompiler.parent_path() / "WidgetPacket.gum");

    if (fs::exists(binary) && fs::exists(hashFile) && fs::exists(widgetPacketHashFile)) {
        std::ifstream in(hashFile);
        std::string storedHash;
        in >> storedHash;

        std::ifstream in2(widgetPacketHashFile);
        std::string widgetPacketStoredHash;
        in2 >> widgetPacketStoredHash;
        if (storedHash == currentHash && widgetPacketStoredHash == currentWidgetPacketHash) {
            return true; // nothing changed, skip the compile
        }
    }

    if (!fs::exists(mainDirectory / "build")) {
        fs::create_directory(mainDirectory / "build");
    }

    std::string formatted = fmt(R"(cd "%s"; "%s" -c "%s" -o "%s" --cppoutput "%s")",
        gumCompiler.parent_path().c_str(),
        gumCompiler.c_str(),
        pathToWidget.c_str(),
        (mainDirectory / "build" / "main").c_str(),
        (mainDirectory / "build" / "main.cpp").c_str());

    FILE* fp = popen(formatted.c_str(), "r");
    if (!fp) {
        perror("popen failed");
        return false;
    }

    char buffer[4096];
    while (fgets(buffer, sizeof(buffer), fp)) {
        std::cout << buffer;
    }
    int status = pclose(fp);
    if (status == -1) {
        perror("pclose failed");
        return false;
    }
    if (WIFEXITED(status)) {
        int exitCode = WEXITSTATUS(status);

        if (exitCode == 0) {
            writeSourceHash(hashFile, pathToWidget);
            writeSourceHash(widgetPacketHashFile, gumCompiler.parent_path() / "WidgetPacket.gum");
            return true;
        }
        return false;
    }
    if (WIFSIGNALED(status)) {
        return false;
    }
    writeSourceHash(hashFile, pathToWidget);
    writeSourceHash(widgetPacketHashFile, gumCompiler.parent_path() / "WidgetPacket.gum");
    return true;
}

std::vector<std::string> Widget::execute() {
    startExecutable();

    std::vector<std::string> lines;

    writeToExecutable("RENDER\n");
    char buffer[512];
    while (fgets(buffer, sizeof(buffer), fromEXE) != nullptr) {
        lines.emplace_back(buffer);
        if (lines.back() == "END\n") { lines.pop_back(); break; };
    }

    return lines;
}

void Widget::computeBounds() {
    double minX = std::numeric_limits<double>::max();
    double minY = std::numeric_limits<double>::max();
    double maxX = std::numeric_limits<double>::lowest();
    double maxY = std::numeric_limits<double>::lowest();

    auto expand = [&](double px, double py) {
        minX = std::min(minX, px);
        maxX = std::max(maxX, px);
        minY = std::min(minY, py);
        maxY = std::max(maxY, py);
    };

    for (const auto &line : execute()) {
        std::vector<std::string> parts = split(line, '\x1F');
        if (parts.empty()) continue;
        printf("%s\n", line.c_str());

        if (parts[0] == "RECT") {
            double rx = stof(parts[1]), ry = stof(parts[2]), rw = stof(parts[3]), rh = stof(parts[4]);
            expand(rx, ry);
            expand(rx + rw, ry + rh);
        } else if (parts[0] == "LINE") {
            expand(stof(parts[1]), stof(parts[2]));
            expand(stof(parts[3]), stof(parts[4]));
        } else if (parts[0] == "TEXT") {
            // We don't measure string width here (that needs the actual
            // font metrics, which we may not have loaded yet at this
            // point). Text almost always sits on top of a background
            // RECT anyway, so its origin is enough of a hint without
            // pulling in font measurement this early.
            expand(stof(parts[1]), stof(parts[2]));
        } else if (parts[0] == "CIRCLE") {
            float cx = stof(parts[1]);
            float cy = stof(parts[2]);
            float r = stof(parts[3]);

            float lx = cx - r;
            float ty = cy - r;
            expand(lx, ty);

            float rx = cx + r;
            float by = cy + r;
            expand(rx, by);
        }
    }

    if (minX <= maxX && minY <= maxY) {
        width = maxX - minX;
        height = maxY - minY;
    }
}

void Widget::createWindow(CGFloat screenHeight) {
    // x/y/width/height are in a top-left screen origin; Cocoa windows use
    // a bottom-left origin, so flip y here rather than making every other
    // widget concern (rendering, future drag math) think in Cocoa's
    // coordinate system.
    CGRect frame = CGRectMake(x, screenHeight - y - height, width, height);
    window.create(frame);
}

MyView Widget::view() const {
    return window.view();
}

void Widget::render(const std::vector<std::string>& lines, MyView view, Font font) const {
    for (const auto &line : lines) {
        std::vector<std::string> parts = split(line, '\x1F');
        if (parts.empty()) continue;

        if (parts[0] == "RECT") {
            ColorRect rect{
                stof(parts[1]),
                stof(parts[2]),
                stof(parts[3]),
                stof(parts[4]),
                {
                    static_cast<unsigned char>(stoi(parts[5])),
                    static_cast<unsigned char>(stoi(parts[6])),
                    static_cast<unsigned char>(stoi(parts[7])),
                    static_cast<unsigned char>(stoi(parts[8]))
                },
                stoi(parts[9]) == 1
            };
            addRectToDraw(view, rect);
        } else if (parts[0] == "LINE") {
            Line line_{
                stof(parts[1]),
                stof(parts[2]),
                stof(parts[3]),
                stof(parts[4]),
                {
                    static_cast<unsigned char>(stoi(parts[6])),
                    static_cast<unsigned char>(stoi(parts[7])),
                    static_cast<unsigned char>(stoi(parts[8])),
                    static_cast<unsigned char>(stoi(parts[9]))
                },
                stof(parts[5])
            };
            addLineToDraw(view, line_);
        } else if (parts[0] == "TEXT") {
            Text text{
                parts[3],
                {
                    static_cast<unsigned char>(stoi(parts[4])),
                    static_cast<unsigned char>(stoi(parts[5])),
                    static_cast<unsigned char>(stoi(parts[6])),
                    static_cast<unsigned char>(stoi(parts[7]))
                },
                stof(parts[1]),
                stof(parts[2]),
                font,
                stoi(parts[8]) == 1
            };
            addTextToDraw(view, text);
        } else if (parts[0] == "CIRCLE") {
            float cx = stof(parts[1]);
            float cy = stof(parts[2]);
            float r = stof(parts[3]);
            Circle circle{
                {cx, cy},
                r,
                {
                    static_cast<unsigned char>(stoi(parts[4])),
                    static_cast<unsigned char>(stoi(parts[5])),
                    static_cast<unsigned char>(stoi(parts[6])),
                    static_cast<unsigned char>(stoi(parts[7]))
                }
            };
            addCircleToDraw(view, circle);
        } else if (parts[0] == "IMAGE") {
            fs::path imagePath = parts[1];
            imagePath = mainDirectory / "resources" / imagePath; // in resources
            Image image{
                imagePath,
                stof(parts[2]),
                stof(parts[3]),
                stof(parts[4]),
                stof(parts[5]),
                stoi(parts[6]) == 1
            };
            addImageToDraw(view, image);
        } else {
            printf("%s", line.c_str());
        }
    }
}

void Widget::render(MyView view, Font font) {
    render(execute(), view, font);
}

std::string Widget::computeSourceHash(const fs::path& path) const {
    std::ifstream file(path, std::ios::binary);
    std::ostringstream ss;
    ss << file.rdbuf();
    file.close();
    std::string contents = ss.str();

    // std::hash is fine here -- this only needs to detect "did the file
    // change since last build," not resist adversarial collisions.
    size_t h = std::hash<std::string>{}(contents);

    std::ostringstream hex;
    hex << std::hex << h;
    return hex.str();
}

void Widget::writeSourceHash(const fs::path& hashFile, const fs::path& path) const {
    std::ofstream file(hashFile);
    file << computeSourceHash(path);
    file.close();
}

void Widget::startDisplayLink(double frameInterval, Font font) {
    if (displayRunning) return;
    displayRunning = true;

    render(view(), font);

    NSTimeInterval interval = frameInterval / 1000.0;
    Widget *widget = this;

    // Each widget gets its own serial background queue so a slow widget
    // only serializes against itself, never against the others.
    dispatch_queue_t queue = dispatch_queue_create(
        ("widgies.render." + mainDirectory.filename().string()).c_str(),
        DISPATCH_QUEUE_SERIAL);

    NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:interval
                                                      repeats:YES
                                                        block:^(NSTimer *t) {
        if (!widget->displayRunning) {
            [t invalidate];
            return;
        }

        if ([NSApp isHidden]) return;

        dispatch_async(queue, ^{
            if (!widget->displayRunning) return;

            // The blocking fgets() round-trip now happens off the main thread.
            auto lines = widget->execute(); // renamed/exposed version of execute()

            dispatch_async(dispatch_get_main_queue(), ^{
                auto view = widget->view();

                widget->render(lines, view, font);
                widget->window.displayNow();
            });
        });
    }];

    displayTimer = (__bridge_retained void*)timer;
}

void Widget::stopDisplayLink() {
    displayRunning = false;

    if (displayTimer) {
        auto timer = (__bridge NSTimer *)displayTimer;
        [timer invalidate];

        CFBridgingRelease(displayTimer);
        displayTimer = nullptr;
    }
}

bool Widget::startExecutable() {
    if (running) return true;

    int stdinPipe[2], stdoutPipe[2];
    pipe(stdinPipe);
    pipe(stdoutPipe);

    pid = fork();

    if (pid == 0) {
        // --- child process ---
        dup2(stdinPipe[0], STDIN_FILENO);
        dup2(stdoutPipe[1], STDOUT_FILENO);

        close(stdinPipe[0]);
        close(stdinPipe[1]);
        close(stdoutPipe[0]);
        close(stdoutPipe[1]);

        execlp((mainDirectory / "build" / "main").c_str(), "main", nullptr);
        _exit(127); // only reached if execlp fails
    }

    // --- parent process ---
    close(stdinPipe[0]);
    close(stdoutPipe[1]);

    toEXE   = fdopen(stdinPipe[1], "w");
    fromEXE = fdopen(stdoutPipe[0], "r");
    running = true;
    return true;
}

void Widget::stopExecutable() {
    if (!running) return;
    fclose(toEXE);
    fclose(fromEXE);

    int status;
    waitpid(pid, &status, 0);

    if (WIFEXITED(status)) {
        int exitCode = WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
        int sig = WTERMSIG(status);
    }

    running = false;
}

bool Widget::writeToExecutable(const std::string& data) {
    if (!running || !toEXE) return false;

    if (fputs(data.c_str(), toEXE) == EOF) {
        return false; // write failed, e.g. child already died (SIGPIPE)
    }
    fflush(toEXE);
    return true;
}

toml::parse_result& Widget::manifest() {
    if (!computedManifest) {
        _manifest = toml::parse_file((mainDirectory / "manifest.toml").string());
        computedManifest = true;
    }

    return _manifest;
}

void Widget::saveManifest() {
    std::ofstream file(mainDirectory / "manifest.toml");
    file << _manifest;
}
