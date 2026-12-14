#include "Widget.h"

#include <Helpers.h>
#include <algorithm>
#include <array>
#include <cstdint>
#include <cerrno>
#include <csignal>
#include <cmath>
#include <cstring>
#include <fstream>
#include <functional>
#include <fcntl.h>
#include <initializer_list>
#include <iomanip>
#include <iostream>
#include <limits>
#include <optional>
#include <spawn.h>
#include <sstream>
#include <sys/wait.h>
#include <thread>
#include <utility>
#include <unistd.h>

#import <Cocoa/Cocoa.h>

#include <CommonCrypto/CommonDigest.h>

extern "C" char **environ;

namespace {

constexpr double DefaultWidgetWidth = 220.0;
constexpr double DefaultWidgetHeight = 100.0;

bool hasParentTraversal(const fs::path& path) {
    for (const auto& part : path) {
        if (part == "..") return true;
    }
    return false;
}

bool makeCloseOnExecPipe(int descriptors[2]) {
    descriptors[0] = -1;
    descriptors[1] = -1;
    if (::pipe(descriptors) != 0)
        return false;

    // Keep every child pipe descriptor above stdin/stdout/stderr so the
    // spawn dup2 actions cannot accidentally close a newly installed stream.
    for (int index = 0; index < 2; ++index) {
        if (descriptors[index] < 3) {
            const int replacement = ::fcntl(descriptors[index], F_DUPFD_CLOEXEC, 3);
            if (replacement < 0) {
                const int savedError = errno;
                ::close(descriptors[0]);
                ::close(descriptors[1]);
                descriptors[0] = -1;
                descriptors[1] = -1;
                errno = savedError;
                return false;
            }
            ::close(descriptors[index]);
            descriptors[index] = replacement;
        }
    }

    for (int fd : {descriptors[0], descriptors[1]}) {
        const int flags = ::fcntl(fd, F_GETFD);
        if (flags < 0 || ::fcntl(fd, F_SETFD, flags | FD_CLOEXEC) < 0) {
            const int savedError = errno;
            ::close(descriptors[0]);
            ::close(descriptors[1]);
            descriptors[0] = -1;
            descriptors[1] = -1;
            errno = savedError;
            return false;
        }
    }
    return true;
}

template <typename NodeView>
std::optional<double> optionalTomlNumber(const NodeView& node) {
    if (const auto value = node.template value<double>()) return *value;
    if (const auto value = node.template value<std::int64_t>()) return static_cast<double>(*value);
    return std::nullopt;
}

bool runBuildCommand(const std::vector<std::string>& arguments,
                     const fs::path& workingDirectory) {
    if (arguments.empty()) return false;

    int outputPipe[2]{-1, -1};
    if (!makeCloseOnExecPipe(outputPipe)) {
        std::cerr << "Widgies: failed to create CMake output pipe: "
                  << std::strerror(errno) << '\n';
        return false;
    }

    posix_spawn_file_actions_t actions;
    int spawnError = ::posix_spawn_file_actions_init(&actions);
    if (spawnError != 0) {
        std::cerr << "Widgies: could not initialize CMake process actions: "
                  << std::strerror(spawnError) << '\n';
        ::close(outputPipe[0]);
        ::close(outputPipe[1]);
        return false;
    }

    auto addAction = [&](int result) {
        if (result != 0 && spawnError == 0)
            spawnError = result;
    };

    addAction(::posix_spawn_file_actions_adddup2(&actions, outputPipe[1], STDOUT_FILENO));
    addAction(::posix_spawn_file_actions_adddup2(&actions, outputPipe[1], STDERR_FILENO));
    addAction(::posix_spawn_file_actions_addclose(&actions, outputPipe[0]));
    addAction(::posix_spawn_file_actions_addclose(&actions, outputPipe[1]));
    addAction(::posix_spawn_file_actions_addchdir_np(&actions, workingDirectory.c_str()));

    std::vector<char*> childArguments;
    childArguments.reserve(arguments.size() + 1);
    for (const auto& argument : arguments)
        childArguments.push_back(const_cast<char*>(argument.c_str()));
    childArguments.push_back(nullptr);

    pid_t child = -1;
    if (spawnError == 0) {
        spawnError = ::posix_spawnp(&child, childArguments.front(), &actions, nullptr,
                                    childArguments.data(), environ);
    }
    ::posix_spawn_file_actions_destroy(&actions);

    ::close(outputPipe[1]);
    outputPipe[1] = -1;

    if (spawnError != 0) {
        std::cerr << "Widgies: could not start CMake command: "
                  << std::strerror(spawnError) << '\n';
        ::close(outputPipe[0]);
        return false;
    }

    std::cout << "Widgies:";
    for (const auto& argument : arguments)
        std::cout << ' ' << argument;
    std::cout << '\n';

    bool outputReadSucceeded = true;
    char buffer[4096];
    while (true) {
        const ssize_t count = ::read(outputPipe[0], buffer, sizeof(buffer));
        if (count > 0) {
            std::cout.write(buffer, count);
            std::cout.flush();
            continue;
        }
        if (count == 0) break;
        if (errno == EINTR) continue;

        std::cerr << "Widgies: failed to read CMake output: "
                  << std::strerror(errno) << '\n';
        outputReadSucceeded = false;
        break;
    }
    ::close(outputPipe[0]);

    int status = 0;
    pid_t waitResult;
    do {
        waitResult = ::waitpid(child, &status, 0);
    } while (waitResult < 0 && errno == EINTR);

    if (waitResult < 0) {
        std::cerr << "Widgies: failed to wait for CMake: "
                  << std::strerror(errno) << '\n';
        return false;
    }

    if (!outputReadSucceeded) return false;
    if (!WIFEXITED(status)) {
        std::cerr << "Widgies: CMake terminated unexpectedly.\n";
        return false;
    }
    if (WEXITSTATUS(status) != 0) {
        std::cerr << "Widgies: CMake exited with status "
                  << WEXITSTATUS(status) << ".\n";
        return false;
    }
    return true;
}

void expandBounds(const WidgetIPC::DrawCommand& command,
                  double& maxX, double& maxY,
                  double fallbackWidth, double fallbackHeight) {
    switch (command.type) {
        case WidgetIPC::DrawType::Clear:
            maxX = std::max(maxX, fallbackWidth);
            maxY = std::max(maxY, fallbackHeight);
            break;
        case WidgetIPC::DrawType::FillRect:
        case WidgetIPC::DrawType::DrawRect:
            maxX = std::max(maxX, static_cast<double>(command.x + command.width));
            maxY = std::max(maxY, static_cast<double>(command.y + command.height));
            break;
        case WidgetIPC::DrawType::DrawLine:
            maxX = std::max({maxX, static_cast<double>(command.x), static_cast<double>(command.x2)});
            maxY = std::max({maxY, static_cast<double>(command.y), static_cast<double>(command.y2)});
            break;
        case WidgetIPC::DrawType::FillCircle:
        case WidgetIPC::DrawType::DrawCircle:
            maxX = std::max(maxX, static_cast<double>(command.x + command.value));
            maxY = std::max(maxY, static_cast<double>(command.y + command.value));
            break;
        case WidgetIPC::DrawType::DrawText:
            maxX = std::max(maxX, static_cast<double>(command.x)
                + static_cast<double>(command.text.size()) * command.value * 0.62);
            maxY = std::max(maxY, static_cast<double>(command.y + command.value * 1.4F));
            break;
        case WidgetIPC::DrawType::DrawImage:
            maxX = std::max(maxX, static_cast<double>(command.x + command.width));
            maxY = std::max(maxY, static_cast<double>(command.y + command.height));
            break;
    }
}

std::vector<WidgetIPC::InputEvent> convertInputEvents(const std::vector<ViewInputEvent>& input) {
    std::vector<WidgetIPC::InputEvent> result;
    result.reserve(input.size());
    for (const auto& event : input) {
        WidgetIPC::InputEvent converted{};
        converted.type = static_cast<WidgetIPC::InputType>(event.type);
        converted.keyCode = event.keyCode;
        converted.pressed = event.pressed;
        converted.repeat = event.repeat;
        converted.button = event.button;
        converted.x = event.x;
        converted.y = event.y;
        converted.deltaX = event.deltaX;
        converted.deltaY = event.deltaY;
        converted.focused = event.focused;
        result.push_back(converted);
    }
    return result;
}


std::string computeWidgetBuildHash(const fs::path& widgetRoot,
                                   const std::string& cmakeExecutable,
                                   const std::string& target) {
    CC_SHA256_CTX context{};
    if (CC_SHA256_Init(&context) != 1) {
        std::cerr << "Widgies: could not initialize the widget build hash.\\n";
        return {};
    }

    const auto update = [&context](const void* data, std::size_t size) {
        auto* bytes = static_cast<const unsigned char*>(data);
        while (size > 0) {
            const auto chunk = static_cast<CC_LONG>(
                std::min(size, static_cast<std::size_t>(
                    std::numeric_limits<CC_LONG>::max())));
            if (CC_SHA256_Update(&context, bytes, chunk) != 1)
                return false;
            bytes += chunk;
            size -= chunk;
        }
        return true;
    };

    const auto updateLength = [&update](std::uint64_t value) {
        unsigned char encoded[8]{};
        for (unsigned int index = 0; index < 8; ++index)
            encoded[index] = static_cast<unsigned char>((value >> (index * 8)) & 0xFF);
        return update(encoded, sizeof(encoded));
    };

    const auto updateString = [&updateLength, &update](const std::string& value) {
        return updateLength(static_cast<std::uint64_t>(value.size()))
            && update(value.data(), value.size());
    };

    // Version the cache format so changing the fingerprint inputs invalidates old caches.
    if (!updateString("Widgies CMake build cache v1")
        || !updateString(cmakeExecutable)
        || !updateString(target)
        || !updateString("Release")) {
        std::cerr << "Widgies: could not update the widget build hash.\\n";
        return {};
    }

    std::vector<fs::path> files;
    std::error_code iteratorError;
    fs::recursive_directory_iterator iterator(widgetRoot, iteratorError);
    const fs::recursive_directory_iterator end;
    if (iteratorError) {
        std::cerr << "Widgies: could not scan widget files in " << widgetRoot
                  << ": " << iteratorError.message() << '\\n';
        return {};
    }

    while (iterator != end) {
        const fs::path relative = iterator->path().lexically_relative(widgetRoot);
        if (relative.empty()) {
            std::cerr << "Widgies: could not make a widget path relative to "
                      << widgetRoot << '\\n';
            return {};
        }

        std::error_code statusError;
        const bool isDirectory = iterator->is_directory(statusError);
        if (statusError) {
            std::cerr << "Widgies: could not inspect " << iterator->path()
                      << ": " << statusError.message() << '\\n';
            return {};
        }

        if (relative == fs::path("build") && isDirectory) {
            // CMake's generated files and outputs must never invalidate their own cache.
            iterator.disable_recursion_pending();
        } else if (relative != fs::path(".buildhash")
                   && relative != fs::path(".buildhash.tmp")) {
            const bool isRegularFile = iterator->is_regular_file(statusError);
            if (statusError) {
                std::cerr << "Widgies: could not inspect " << iterator->path()
                          << ": " << statusError.message() << '\\n';
                return {};
            }
            if (isRegularFile)
                files.push_back(iterator->path());
        }

        iterator.increment(iteratorError);
        if (iteratorError) {
            std::cerr << "Widgies: could not finish scanning widget files in "
                      << widgetRoot << ": " << iteratorError.message() << '\\n';
            return {};
        }
    }

    std::sort(files.begin(), files.end(), [&widgetRoot](const fs::path& left,
                                                        const fs::path& right) {
        return left.lexically_relative(widgetRoot).generic_string()
             < right.lexically_relative(widgetRoot).generic_string();
    });

    if (!updateLength(static_cast<std::uint64_t>(files.size()))) {
        std::cerr << "Widgies: could not update the widget build hash.\\n";
        return {};
    }

    std::array<char, 16 * 1024> buffer{};
    for (const fs::path& path : files) {
        const std::string relative = path.lexically_relative(widgetRoot).generic_string();

        std::error_code sizeError;
        const std::uintmax_t rawSize = fs::file_size(path, sizeError);
        if (sizeError || rawSize > std::numeric_limits<std::uint64_t>::max()) {
            std::cerr << "Widgies: could not read the size of widget file " << path
                      << (sizeError ? ": " + sizeError.message() : std::string{}) << '\\n';
            return {};
        }

        const std::uint64_t fileSize = static_cast<std::uint64_t>(rawSize);
        if (!updateString(relative) || !updateLength(fileSize)) {
            std::cerr << "Widgies: could not update the widget build hash.\\n";
            return {};
        }

        std::ifstream input(path, std::ios::binary);
        if (!input) {
            std::cerr << "Widgies: could not open widget file for hashing: "
                      << path << '\\n';
            return {};
        }

        std::uint64_t remaining = fileSize;
        while (remaining > 0) {
            const auto amount = static_cast<std::streamsize>(
                std::min<std::uint64_t>(remaining, buffer.size()));
            input.read(buffer.data(), amount);
            const std::streamsize bytesRead = input.gcount();
            if (bytesRead <= 0
                || !update(buffer.data(), static_cast<std::size_t>(bytesRead))) {
                std::cerr << "Widgies: failed while hashing widget file: "
                          << path << '\\n';
                return {};
            }
            remaining -= static_cast<std::uint64_t>(bytesRead);
        }

        char extraByte = 0;
        if (input.get(extraByte) || !input.eof()) {
            std::cerr << "Widgies: widget file changed while being hashed: "
                      << path << '\\n';
            return {};
        }
    }

    unsigned char digest[CC_SHA256_DIGEST_LENGTH]{};
    if (CC_SHA256_Final(digest, &context) != 1) {
        std::cerr << "Widgies: could not finalize the widget build hash.\\n";
        return {};
    }

    std::ostringstream result;
    result << std::hex << std::setfill('0');
    for (const unsigned char byte : digest)
        result << std::setw(2) << static_cast<unsigned int>(byte);
    return result.str();
}

void writeWidgetBuildHash(const fs::path& hashFile, const std::string& hash) {
    const fs::path temporaryFile = hashFile.string() + ".tmp";
    {
        std::ofstream output(temporaryFile, std::ios::binary | std::ios::trunc);
        if (!output) {
            std::cerr << "Widgies: could not write widget build hash: "
                      << temporaryFile << '\\n';
            return;
        }
        output << hash << '\\n';
        output.flush();
        if (!output) {
            std::cerr << "Widgies: failed to write widget build hash: "
                      << temporaryFile << '\\n';
            output.close();
            std::error_code ignored;
            fs::remove(temporaryFile, ignored);
            return;
        }
    }

    // Rename within the same directory so readers never observe a partial hash file.
    std::error_code renameError;
    fs::rename(temporaryFile, hashFile, renameError);
    if (renameError) {
        std::cerr << "Widgies: could not replace widget build hash " << hashFile
                  << ": " << renameError.message() << '\\n';
        std::error_code ignored;
        fs::remove(temporaryFile, ignored);
    }
}

} // namespace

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
      displayQueue(other.displayQueue),
      displayRunning(other.displayRunning.load()),
      frameQueued(other.frameQueued.load()),
      running(other.running),
      usesSDKProtocol(other.usesSDKProtocol),
      hasInitialFrame(other.hasInitialFrame),
      toEXE(other.toEXE),
      fromEXE(other.fromEXE),
      ipcInput(other.ipcInput),
      ipcOutput(other.ipcOutput),
      pid(other.pid),
      lastFrameTime(other.lastFrameTime),
      initialFrame(std::move(other.initialFrame)),
      _manifest(std::move(other._manifest)),
      computedManifest(other.computedManifest) {
    other.displayTimer = nullptr;
    other.displayQueue = nullptr;
    other.displayRunning = false;
    other.frameQueued = false;
    other.running = false;
    other.toEXE = nullptr;
    other.fromEXE = nullptr;
    other.ipcInput = -1;
    other.ipcOutput = -1;
    other.pid = -1;
    other.hasInitialFrame = false;
    other.computedManifest = false;
}

Widget& Widget::operator=(Widget&& other) noexcept {
    if (this != &other) {
        stopDisplayLink();
        stopExecutable();
        saveManifest();

        pathToWidget = std::move(other.pathToWidget);
        mainDirectory = std::move(other.mainDirectory);
        x = other.x;
        y = other.y;
        width = other.width;
        height = other.height;
        window = std::move(other.window);

        displayTimer = other.displayTimer;
        displayQueue = other.displayQueue;
        displayRunning = other.displayRunning.load();
        frameQueued = other.frameQueued.load();
        running = other.running;
        usesSDKProtocol = other.usesSDKProtocol;
        hasInitialFrame = other.hasInitialFrame;
        toEXE = other.toEXE;
        fromEXE = other.fromEXE;
        ipcInput = other.ipcInput;
        ipcOutput = other.ipcOutput;
        pid = other.pid;
        lastFrameTime = other.lastFrameTime;
        initialFrame = std::move(other.initialFrame);
        _manifest = std::move(other._manifest);
        computedManifest = other.computedManifest;

        other.displayTimer = nullptr;
        other.displayQueue = nullptr;
        other.displayRunning = false;
        other.frameQueued = false;
        other.running = false;
        other.toEXE = nullptr;
        other.fromEXE = nullptr;
        other.ipcInput = -1;
        other.ipcOutput = -1;
        other.pid = -1;
        other.hasInitialFrame = false;
        other.computedManifest = false;
    }
    return *this;
}

void Widget::setDraw(const fs::path& pathToWidget_) {
    pathToWidget = pathToWidget_;
}

void Widget::setMainDirectory(const fs::path& mainDirectory_) {
    mainDirectory = mainDirectory_;
}

fs::path Widget::sdkExecutablePath() const {
    auto config = toml::parse_file((mainDirectory / "manifest.toml").string());
    if (config.empty()) return {};
    const auto executable = config["build"]["executable"].value<std::string>();
    if (!executable) return {};

    const fs::path relative(*executable);
    if (relative.empty() || relative.is_absolute() || hasParentTraversal(relative))
        return {};

    return fs::absolute(mainDirectory / "build" / relative).lexically_normal();
}

bool Widget::build(const fs::path& gumCompiler) {
    auto& config = manifest();
    if (config.empty()) {
        std::cerr << "Widgies: invalid manifest: " << (mainDirectory / "manifest.toml") << std::endl;
        return false;
    }

    const auto cmakeNode = config["build"]["cmake"];
    const auto cmakeOption = cmakeNode.value<bool>();
    if (cmakeNode && !cmakeOption) {
        std::cerr << "Widgies: [build].cmake must be a boolean in "
                  << (mainDirectory / "manifest.toml") << '\n';
        return false;
    }
    const bool useCMake = cmakeOption.value_or(false);

    const auto executableNode = config["build"]["executable"];
    const auto executable = executableNode.value<std::string>();
    if (executableNode && !executable) {
        std::cerr << "Widgies: [build].executable must be a string in "
                  << (mainDirectory / "manifest.toml") << '\n';
        return false;
    }

    if (useCMake && !executable) {
        std::cerr << "Widgies: [build].cmake requires [build].executable in "
                  << (mainDirectory / "manifest.toml") << '\n';
        return false;
    }

    if (executable) {
        usesSDKProtocol = true;
        const fs::path relative(*executable);
        if (relative.empty() || relative.is_absolute() || hasParentTraversal(relative)) {
            std::cerr << "Widgies: invalid [build].executable path in "
                      << (mainDirectory / "manifest.toml") << '\n';
            return false;
        }

        const fs::path buildDirectory = mainDirectory / "build";
        const fs::path binary = (buildDirectory / relative).lexically_normal();

        std::string cmakeBuildHash;
        fs::path cmakeBuildHashFile;

        if (useCMake) {
            const fs::path cmakeLists = mainDirectory / "CMakeLists.txt";
            if (!fs::is_regular_file(cmakeLists)) {
                std::cerr << "Widgies: CMake builds require a CMakeLists.txt at "
                          << mainDirectory << '\n';
                return false;
            }

            const std::string target = relative.filename().stem().string();
            if (target.empty()) {
                std::cerr << "Widgies: could not infer the CMake target from [build].executable: "
                          << relative << '\n';
                return false;
            }

            std::error_code filesystemError;
            fs::create_directories(buildDirectory, filesystemError);
            if (filesystemError) {
                std::cerr << "Widgies: could not create widget build directory "
                          << buildDirectory << ": " << filesystemError.message() << '\n';
                return false;
            }

            const std::string outputDirectory =
                fs::absolute(binary.parent_path()).lexically_normal().string();

            cmakeBuildHashFile = mainDirectory / ".buildhash";
            cmakeBuildHash = computeWidgetBuildHash(
                mainDirectory, WIDGIES_CMAKE_EXECUTABLE, target);
            if (cmakeBuildHash.empty()) {
                std::cerr << "Widgies: could not calculate the build hash for "
                          << mainDirectory.filename() << '\\n';
                return false;
            }

            std::error_code cacheError;
            if (fs::is_regular_file(binary, cacheError)
                && !cacheError
                && ::access(binary.c_str(), X_OK) == 0
                && fs::is_regular_file(cmakeBuildHashFile, cacheError)
                && !cacheError) {
                std::ifstream cachedHashFile(cmakeBuildHashFile);
                std::string cachedHash;
                if (cachedHashFile >> cachedHash && cachedHash == cmakeBuildHash) {
                    std::cout << "Widgies: " << mainDirectory.filename()
                              << " is up to date; skipping CMake build.\\n";
                    return true;
                }
            }

            std::cout << "Widgies: changes detected in "
                      << mainDirectory.filename() << "; rebuilding.\\n";

            if (!runBuildCommand({
                    WIDGIES_CMAKE_EXECUTABLE, "-S", ".", "-B", "build",
                    "-DCMAKE_BUILD_TYPE=Release",
                    "-DCMAKE_RUNTIME_OUTPUT_DIRECTORY=" + outputDirectory,
                    "-DCMAKE_RUNTIME_OUTPUT_DIRECTORY_RELEASE=" + outputDirectory
                }, mainDirectory)) {
                std::cerr << "Widgies: CMake configuration failed for "
                          << mainDirectory.filename() << '\n';
                return false;
            }

            if (!runBuildCommand({
                    WIDGIES_CMAKE_EXECUTABLE, "--build", "build",
                    "--config", "Release",
                    "--target", target
                }, mainDirectory)) {
                std::cerr << "Widgies: CMake build failed for target "
                          << target << " in " << mainDirectory.filename() << '\n';
                return false;
            }
        }

        if (!fs::is_regular_file(binary)) {
            std::cerr << "Widgies: widget executable does not exist: " << binary << '\n';
            return false;
        }
        if (::access(binary.c_str(), X_OK) != 0) {
            std::cerr << "Widgies: widget executable is not executable: " << binary
                      << " (" << std::strerror(errno) << ")\n";
            return false;
        }
        if (useCMake)
            writeWidgetBuildHash(cmakeBuildHashFile, cmakeBuildHash);
        return true;
    }

    usesSDKProtocol = false;

    const fs::path hashFile = mainDirectory / ".sourcehash";
    const fs::path binary = mainDirectory / "build" / "main";
    const fs::path widgetPacketHashFile = gumCompiler.parent_path() / ".widgetPacketHash";
    const std::string currentHash = computeSourceHash(pathToWidget);
    const std::string currentWidgetPacketHash = computeSourceHash(gumCompiler.parent_path() / "WidgetPacket.gum");

    if (fs::exists(binary) && fs::exists(hashFile) && fs::exists(widgetPacketHashFile)) {
        std::ifstream in(hashFile);
        std::string storedHash;
        in >> storedHash;

        std::ifstream in2(widgetPacketHashFile);
        std::string widgetPacketStoredHash;
        in2 >> widgetPacketStoredHash;
        if (storedHash == currentHash && widgetPacketStoredHash == currentWidgetPacketHash)
            return true;
    }

    fs::create_directories(mainDirectory / "build");

    const std::string formatted = fmt(
        R"(cd "%s"; "%s" -c "%s" -o "%s" --cppoutput "%s")",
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
    while (fgets(buffer, sizeof(buffer), fp))
        std::cout << buffer;

    const int status = pclose(fp);
    if (status == -1) {
        perror("pclose failed");
        return false;
    }
    if (WIFEXITED(status)) {
        if (WEXITSTATUS(status) == 0) {
            writeSourceHash(hashFile, pathToWidget);
            writeSourceHash(widgetPacketHashFile, gumCompiler.parent_path() / "WidgetPacket.gum");
            return true;
        }
        return false;
    }
    if (WIFSIGNALED(status)) return false;

    writeSourceHash(hashFile, pathToWidget);
    writeSourceHash(widgetPacketHashFile, gumCompiler.parent_path() / "WidgetPacket.gum");
    return true;
}

std::vector<std::string> Widget::executeLegacy() {
    if (!startExecutable()) return {};

    std::vector<std::string> lines;
    if (!writeToExecutable("RENDER\n")) return lines;

    char buffer[512];
    while (fgets(buffer, sizeof(buffer), fromEXE) != nullptr) {
        lines.emplace_back(buffer);
        if (lines.back() == "END\n") {
            lines.pop_back();
            break;
        }
    }
    return lines;
}

bool Widget::executeFrame(WidgetIPC::FrameResult& frame,
                          const std::vector<ViewInputEvent>& events) {
    if (!usesSDKProtocol || !running || ipcInput < 0 || ipcOutput < 0)
        return false;

    const auto now = std::chrono::steady_clock::now();
    float deltaTime = 0.0F;
    if (lastFrameTime.time_since_epoch().count() != 0) {
        deltaTime = std::chrono::duration<float>(now - lastFrameTime).count();
        if (!std::isfinite(deltaTime) || deltaTime < 0.0F) deltaTime = 0.0F;
    }
    lastFrameTime = now;

    const auto inputEvents = convertInputEvents(events);
    std::string error;
    if (!WidgetIPC::sendFrame(ipcInput, deltaTime,
                              static_cast<float>(width), static_cast<float>(height),
                              inputEvents, error)) {
        std::cerr << "Widgies: failed to send frame to " << mainDirectory.filename()
                  << ": " << error << '\n';
        return false;
    }
    if (!WidgetIPC::receiveFrameResult(ipcOutput, frame, error)) {
        std::cerr << "Widgies: failed to receive frame from " << mainDirectory.filename()
                  << ": " << error << '\n';
        return false;
    }
    return true;
}

void Widget::computeBounds() {
    if (usesSDKProtocol) {
        auto config = toml::parse_file((mainDirectory / "manifest.toml").string());
        if (config.empty()) {
            width = DefaultWidgetWidth;
            height = DefaultWidgetHeight;
            return;
        }
        const auto configuredWidth = optionalTomlNumber(config["widget"]["width"]);
        const auto configuredHeight = optionalTomlNumber(config["widget"]["height"]);
        const bool fixedSize = configuredWidth.has_value() && configuredHeight.has_value();

        width = fixedSize ? *configuredWidth : DefaultWidgetWidth;
        height = fixedSize ? *configuredHeight : DefaultWidgetHeight;
        if (!std::isfinite(width) || !std::isfinite(height)
            || width <= 0.0 || height <= 0.0) {
            std::cerr << "Widgies: widget dimensions in manifest must be positive finite values: "
                      << mainDirectory << '\n';
            width = DefaultWidgetWidth;
            height = DefaultWidgetHeight;
        }

        if (!startExecutable()) {
            width = DefaultWidgetWidth;
            height = DefaultWidgetHeight;
            return;
        }

        WidgetIPC::FrameResult frame;
        if (!executeFrame(frame, {})) {
            stopExecutable();
            width = DefaultWidgetWidth;
            height = DefaultWidgetHeight;
            return;
        }

        initialFrame = std::move(frame);
        hasInitialFrame = true;

        if (!fixedSize) {
            double maxX = 0.0;
            double maxY = 0.0;
            for (const auto& command : initialFrame.commands)
                expandBounds(command, maxX, maxY, width, height);

            if (maxX > 0.0) width = maxX;
            if (maxY > 0.0) height = maxY;
            width = std::max(1.0, width);
            height = std::max(1.0, height);
        }
        return;
    }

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

    for (const auto& line : executeLegacy()) {
        const std::vector<std::string> parts = split(line, '\x1F');
        if (parts.empty()) continue;

        if (parts[0] == "RECT" && parts.size() >= 5) {
            const double rx = std::stof(parts[1]), ry = std::stof(parts[2]);
            const double rw = std::stof(parts[3]), rh = std::stof(parts[4]);
            expand(rx, ry);
            expand(rx + rw, ry + rh);
        } else if (parts[0] == "LINE" && parts.size() >= 5) {
            expand(std::stof(parts[1]), std::stof(parts[2]));
            expand(std::stof(parts[3]), std::stof(parts[4]));
        } else if (parts[0] == "TEXT" && parts.size() >= 3) {
            expand(std::stof(parts[1]), std::stof(parts[2]));
        } else if (parts[0] == "CIRCLE" && parts.size() >= 4) {
            const float cx = std::stof(parts[1]);
            const float cy = std::stof(parts[2]);
            const float radius = std::stof(parts[3]);
            expand(cx - radius, cy - radius);
            expand(cx + radius, cy + radius);
        }
    }

    if (minX <= maxX && minY <= maxY) {
        width = maxX - minX;
        height = maxY - minY;
    }
}

void Widget::createWindow(CGFloat screenHeight) {
    if (width <= 0.0) width = DefaultWidgetWidth;
    if (height <= 0.0) height = DefaultWidgetHeight;
    const CGRect frame = CGRectMake(x, screenHeight - y - height, width, height);
    window.create(frame);
}

MyView Widget::view() const {
    return window.view();
}

void Widget::render(const std::vector<std::string>& lines, MyView targetView, Font font) const {
    for (const auto& line : lines) {
        const std::vector<std::string> parts = split(line, '\x1F');
        if (parts.empty()) continue;

        if (parts[0] == "RECT" && parts.size() >= 10) {
            ColorRect rect{
                CGRectMake(std::stof(parts[1]), std::stof(parts[2]),
                           std::stof(parts[3]), std::stof(parts[4])),
                {
                    static_cast<unsigned char>(std::stoi(parts[5])),
                    static_cast<unsigned char>(std::stoi(parts[6])),
                    static_cast<unsigned char>(std::stoi(parts[7])),
                    static_cast<unsigned char>(std::stoi(parts[8]))
                },
                std::stoi(parts[9]) == 1
            };
            addRectToDraw(targetView, rect);
        } else if (parts[0] == "LINE" && parts.size() >= 10) {
            Line line_{
                {std::stof(parts[1]), std::stof(parts[2])},
                {std::stof(parts[3]), std::stof(parts[4])},
                {
                    static_cast<unsigned char>(std::stoi(parts[6])),
                    static_cast<unsigned char>(std::stoi(parts[7])),
                    static_cast<unsigned char>(std::stoi(parts[8])),
                    static_cast<unsigned char>(std::stoi(parts[9]))
                },
                std::stof(parts[5])
            };
            addLineToDraw(targetView, line_);
        } else if (parts[0] == "TEXT" && parts.size() >= 9) {
            Text text{
                parts[3],
                {
                    static_cast<unsigned char>(std::stoi(parts[4])),
                    static_cast<unsigned char>(std::stoi(parts[5])),
                    static_cast<unsigned char>(std::stoi(parts[6])),
                    static_cast<unsigned char>(std::stoi(parts[7]))
                },
                {std::stof(parts[1]), std::stof(parts[2])},
                font,
                std::stoi(parts[8]) == 1
            };
            addTextToDraw(targetView, text);
        } else if (parts[0] == "CIRCLE" && parts.size() >= 8) {
            Circle circle{
                {std::stof(parts[1]), std::stof(parts[2])},
                std::stof(parts[3]),
                {
                    static_cast<unsigned char>(std::stoi(parts[4])),
                    static_cast<unsigned char>(std::stoi(parts[5])),
                    static_cast<unsigned char>(std::stoi(parts[6])),
                    static_cast<unsigned char>(std::stoi(parts[7]))
                }
            };
            addCircleToDraw(targetView, circle);
        } else if (parts[0] == "IMAGE" && parts.size() >= 7) {
            fs::path imagePath = mainDirectory / "resources" / parts[1];
            Image image{
                imagePath.string(),
                CGRectMake(std::stof(parts[2]), std::stof(parts[3]),
                           std::stof(parts[4]), std::stof(parts[5])),
                std::stoi(parts[6]) == 1
            };
            addImageToDraw(targetView, image);
        }
    }
}

void Widget::render(const WidgetIPC::FrameResult& frame, MyView targetView, Font font) const {
    for (const auto& command : frame.commands) {
        switch (command.type) {
            case WidgetIPC::DrawType::Clear: {
                ColorRect rect{
                    CGRectMake(0.0, 0.0, width, height),
                    command.color,
                    false
                };
                addRectToDraw(targetView, rect);
                break;
            }
            case WidgetIPC::DrawType::FillRect: {
                ColorRect rect{
                    CGRectMake(command.x, command.y, command.width, command.height),
                    command.color,
                    command.squircle
                };
                addRectToDraw(targetView, rect);
                break;
            }
            case WidgetIPC::DrawType::DrawRect: {
                OutlineRect rect{
                    CGRectMake(command.x, command.y, command.width, command.height),
                    command.color,
                    command.thickness,
                    command.squircle
                };
                addOutlineRectToDraw(targetView, rect);
                break;
            }
            case WidgetIPC::DrawType::DrawLine: {
                Line line{
                    {command.x, command.y},
                    {command.x2, command.y2},
                    command.color,
                    command.thickness
                };
                addLineToDraw(targetView, line);
                break;
            }
            case WidgetIPC::DrawType::FillCircle: {
                Circle circle{
                    {command.x, command.y},
                    command.value,
                    command.color,
                    true,
                    1.0
                };
                addCircleToDraw(targetView, circle);
                break;
            }
            case WidgetIPC::DrawType::DrawCircle: {
                Circle circle{
                    {command.x, command.y},
                    command.value,
                    command.color,
                    false,
                    command.thickness
                };
                addCircleToDraw(targetView, circle);
                break;
            }
            case WidgetIPC::DrawType::DrawText: {
                Text text{
                    command.text,
                    command.color,
                    {command.x, command.y},
                    FontWithSize(font, command.value),
                    false
                };
                addTextToDraw(targetView, text);
                break;
            }
            case WidgetIPC::DrawType::DrawImage: {
                const fs::path relativePath(command.text);
                if (relativePath.empty() || relativePath.is_absolute()
                    || hasParentTraversal(relativePath))
                    break;

                std::error_code pathError;
                const fs::path resourcesRoot =
                    fs::weakly_canonical(mainDirectory / "resources", pathError);
                if (pathError) break;

                const fs::path imagePath =
                    fs::weakly_canonical(resourcesRoot / relativePath, pathError);
                if (pathError) break;

                const fs::path relativeToRoot = imagePath.lexically_relative(resourcesRoot);
                if (relativeToRoot.empty() || relativeToRoot.is_absolute()
                    || hasParentTraversal(relativeToRoot))
                    break;

                if (!fs::is_regular_file(imagePath, pathError) || pathError)
                    break;

                Image image{
                    imagePath.string(),
                    CGRectMake(command.x, command.y, command.width, command.height),
                    command.squircle
                };
                addImageToDraw(targetView, std::move(image));
                break;
            }
        }
    }
}

void Widget::render(MyView targetView, Font font) {
    if (usesSDKProtocol) {
        if (hasInitialFrame) {
            render(initialFrame, targetView, font);
            hasInitialFrame = false;
            return;
        }

        WidgetIPC::FrameResult frame;
        if (executeFrame(frame, takeInputEvents(targetView))) {
            render(frame, targetView, font);
        }
        return;
    }
    render(executeLegacy(), targetView, font);
}

std::string Widget::computeSourceHash(const fs::path& path) const {
    std::ifstream file(path, std::ios::binary);
    std::ostringstream stream;
    stream << file.rdbuf();
    const std::string contents = stream.str();

    // This hash only detects local source changes; it is not a security primitive.
    const std::size_t hash = std::hash<std::string>{}(contents);

    std::ostringstream hex;
    hex << std::hex << hash;
    return hex.str();
}

void Widget::writeSourceHash(const fs::path& hashFile, const fs::path& path) const {
    std::ofstream file(hashFile);
    file << computeSourceHash(path);
}

void Widget::startDisplayLink(double frameInterval, Font font) {
    if (displayRunning) return;
    displayRunning = true;

    if (usesSDKProtocol && hasInitialFrame) {
        render(initialFrame, view(), font);
        hasInitialFrame = false;
    } else {
        render(view(), font);
    }

    if (!std::isfinite(frameInterval) || frameInterval <= 0.0)
        frameInterval = 16.66666667;

    const NSTimeInterval interval = std::max(1.0, frameInterval) / 1000.0;
    Widget* widget = this;

    dispatch_queue_t queue = dispatch_queue_create(
        ("widgies.render." + mainDirectory.filename().string()).c_str(),
        DISPATCH_QUEUE_SERIAL);
    displayQueue = (__bridge_retained void*)queue;

    NSTimer* timer = [NSTimer scheduledTimerWithTimeInterval:interval
                                                      repeats:YES
                                                        block:^(NSTimer* t) {
        if (!widget->displayRunning) {
            [t invalidate];
            return;
        }
        if ([NSApp isHidden] || widget->frameQueued.exchange(true))
            return;

        if (widget->usesSDKProtocol) {
            const auto events = takeInputEvents(widget->view());
            dispatch_async(queue, ^{
                if (!widget->displayRunning) {
                    widget->frameQueued = false;
                    return;
                }

                WidgetIPC::FrameResult frame;
                const bool success = widget->executeFrame(frame, events);
                widget->frameQueued = false;
                if (!success) {
                    widget->displayRunning = false;
                    widget->stopExecutable();
                    return;
                }

                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!widget->displayRunning) return;
                    widget->render(frame, widget->view(), font);
                    widget->window.displayNow();
                });
            });
        } else {
            dispatch_async(queue, ^{
                if (!widget->displayRunning) {
                    widget->frameQueued = false;
                    return;
                }

                auto lines = widget->executeLegacy();
                widget->frameQueued = false;
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!widget->displayRunning) return;
                    widget->render(lines, widget->view(), font);
                    widget->window.displayNow();
                });
            });
        }
    }];

    displayTimer = (__bridge_retained void*)timer;
}

void Widget::stopDisplayQueue() {
    if (!displayQueue) return;
    auto queue = (__bridge dispatch_queue_t)displayQueue;
    dispatch_sync(queue, ^{});
    CFBridgingRelease(displayQueue);
    displayQueue = nullptr;
}

void Widget::stopDisplayLink() {
    displayRunning = false;

    if (displayTimer) {
        auto timer = (__bridge NSTimer*)displayTimer;
        [timer invalidate];
        CFBridgingRelease(displayTimer);
        displayTimer = nullptr;
    }

    stopDisplayQueue();
}

bool Widget::startExecutable() {
    return usesSDKProtocol ? startSDKExecutable() : startLegacyExecutable();
}

bool Widget::startLegacyExecutable() {
    if (running) return true;

    int stdinPipe[2]{-1, -1};
    int stdoutPipe[2]{-1, -1};
    if (!makeCloseOnExecPipe(stdinPipe) || !makeCloseOnExecPipe(stdoutPipe)) {
        std::cerr << "Widgies: failed to create widget pipes: " << std::strerror(errno) << '\n';
        if (stdinPipe[0] >= 0) ::close(stdinPipe[0]);
        if (stdinPipe[1] >= 0) ::close(stdinPipe[1]);
        if (stdoutPipe[0] >= 0) ::close(stdoutPipe[0]);
        if (stdoutPipe[1] >= 0) ::close(stdoutPipe[1]);
        return false;
    }

    std::signal(SIGPIPE, SIG_IGN);
    pid = ::fork();
    if (pid < 0) {
        std::cerr << "Widgies: fork failed: " << std::strerror(errno) << '\n';
        for (int fd : stdinPipe) ::close(fd);
        for (int fd : stdoutPipe) ::close(fd);
        pid = -1;
        return false;
    }

    if (pid == 0) {
        ::dup2(stdinPipe[0], STDIN_FILENO);
        ::dup2(stdoutPipe[1], STDOUT_FILENO);
        for (int fd : stdinPipe) ::close(fd);
        for (int fd : stdoutPipe) ::close(fd);
        const fs::path executable = mainDirectory / "build" / "main";
        ::execl(executable.c_str(), executable.filename().c_str(), nullptr);
        ::dprintf(STDERR_FILENO, "Widgies: unable to launch legacy widget %s: %s\n",
                  executable.c_str(), std::strerror(errno));
        _exit(127);
    }

    ::close(stdinPipe[0]);
    ::close(stdoutPipe[1]);
    toEXE = ::fdopen(stdinPipe[1], "w");
    fromEXE = ::fdopen(stdoutPipe[0], "r");
    if (!toEXE || !fromEXE) {
        std::cerr << "Widgies: fdopen failed while connecting legacy widget pipes.\n";
        if (toEXE) std::fclose(toEXE); else ::close(stdinPipe[1]);
        if (fromEXE) std::fclose(fromEXE); else ::close(stdoutPipe[0]);
        toEXE = nullptr;
        fromEXE = nullptr;
        ::kill(pid, SIGTERM);
        ::waitpid(pid, nullptr, 0);
        pid = -1;
        return false;
    }

    std::setvbuf(toEXE, nullptr, _IOLBF, 0);
    running = true;
    return true;
}

bool Widget::startSDKExecutable() {
    if (running) return true;

    const fs::path executable = sdkExecutablePath();
    if (executable.empty() || !fs::is_regular_file(executable)
        || ::access(executable.c_str(), X_OK) != 0) {
        std::cerr << "Widgies: SDK widget executable is missing or not executable: "
                  << executable << '\n';
        return false;
    }

    int stdinPipe[2]{-1, -1};
    int stdoutPipe[2]{-1, -1};
    if (!makeCloseOnExecPipe(stdinPipe) || !makeCloseOnExecPipe(stdoutPipe)) {
        std::cerr << "Widgies: failed to create SDK widget pipes: " << std::strerror(errno) << '\n';
        if (stdinPipe[0] >= 0) ::close(stdinPipe[0]);
        if (stdinPipe[1] >= 0) ::close(stdinPipe[1]);
        if (stdoutPipe[0] >= 0) ::close(stdoutPipe[0]);
        if (stdoutPipe[1] >= 0) ::close(stdoutPipe[1]);
        return false;
    }

    std::signal(SIGPIPE, SIG_IGN);

    posix_spawn_file_actions_t actions;
    int spawnError = ::posix_spawn_file_actions_init(&actions);
    if (spawnError != 0) {
        std::cerr << "Widgies: could not initialize SDK process actions: "
                  << std::strerror(spawnError) << std::endl;
        for (int fd : stdinPipe) ::close(fd);
        for (int fd : stdoutPipe) ::close(fd);
        return false;
    }

    auto addAction = [&](int result) {
        if (result != 0 && spawnError == 0)
            spawnError = result;
    };

    addAction(::posix_spawn_file_actions_adddup2(&actions, stdinPipe[0], STDIN_FILENO));
    addAction(::posix_spawn_file_actions_adddup2(&actions, stdoutPipe[1], STDOUT_FILENO));

    for (int fd : stdinPipe) {
        if (fd != STDIN_FILENO && fd != STDOUT_FILENO)
            addAction(::posix_spawn_file_actions_addclose(&actions, fd));
    }
    for (int fd : stdoutPipe) {
        if (fd != STDIN_FILENO && fd != STDOUT_FILENO)
            addAction(::posix_spawn_file_actions_addclose(&actions, fd));
    }

    addAction(::posix_spawn_file_actions_addchdir_np(&actions, mainDirectory.c_str()));

    const std::string executableArgument = executable.string();
    char* childArguments[] = {
        const_cast<char*>(executableArgument.c_str()),
        nullptr
    };

    if (spawnError == 0) {
        spawnError = ::posix_spawn(&pid, executable.c_str(), &actions, nullptr,
                                   childArguments, environ);
    }
    ::posix_spawn_file_actions_destroy(&actions);

    if (spawnError != 0) {
        std::cerr << "Widgies: failed to spawn SDK widget " << executable
                  << ": " << std::strerror(spawnError) << std::endl;
        for (int fd : stdinPipe) ::close(fd);
        for (int fd : stdoutPipe) ::close(fd);
        pid = -1;
        return false;
    }

    ::close(stdinPipe[0]);
    ::close(stdoutPipe[1]);
    ipcInput = stdinPipe[1];
    ipcOutput = stdoutPipe[0];
    running = true;
    lastFrameTime = {};

    std::string error;
    if (!WidgetIPC::sendInitialize(ipcInput, static_cast<float>(width),
                                   static_cast<float>(height), error)
        || !WidgetIPC::receiveReady(ipcOutput, error)) {
        std::cerr << "Widgies: SDK widget failed to initialize (" << mainDirectory.filename()
                  << "): " << error << '\n';
        stopExecutable();
        return false;
    }
    return true;
}

void Widget::stopExecutable() {
    if (usesSDKProtocol && ipcInput >= 0) {
        std::string ignored;
        WidgetIPC::sendShutdown(ipcInput, ignored);
        ::close(ipcInput);
        ipcInput = -1;
    }

    if (ipcOutput >= 0) {
        ::close(ipcOutput);
        ipcOutput = -1;
    }

    if (toEXE) {
        std::fclose(toEXE);
        toEXE = nullptr;
    }
    if (fromEXE) {
        std::fclose(fromEXE);
        fromEXE = nullptr;
    }

    if (pid > 0) {
        int status = 0;
        bool exited = false;
        for (int attempt = 0; attempt < 25; ++attempt) {
            const pid_t result = ::waitpid(pid, &status, WNOHANG);
            if (result == pid) {
                exited = true;
                break;
            }
            if (result < 0 && errno != EINTR) {
                exited = true;
                break;
            }
            std::this_thread::sleep_for(std::chrono::milliseconds(20));
        }

        if (!exited) {
            ::kill(pid, SIGTERM);
            for (int attempt = 0; attempt < 25; ++attempt) {
                const pid_t result = ::waitpid(pid, &status, WNOHANG);
                if (result == pid) {
                    exited = true;
                    break;
                }
                if (result < 0 && errno != EINTR) {
                    exited = true;
                    break;
                }
                std::this_thread::sleep_for(std::chrono::milliseconds(20));
            }
        }

        if (!exited) {
            ::kill(pid, SIGKILL);
            while (::waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
        }
    }

    pid = -1;
    running = false;
}

bool Widget::writeToExecutable(const std::string& data) {
    if (!running || !toEXE) return false;
    if (std::fwrite(data.data(), 1, data.size(), toEXE) != data.size())
        return false;
    return std::fflush(toEXE) == 0;
}

double Widget::targetFrameMS() {
    auto& config = manifest();
    if (const auto value = optionalTomlNumber(config["runtime"]["targetFrameMS"]);
        value && std::isfinite(*value) && *value > 0.0)
        return *value;
    if (const auto value = optionalTomlNumber(config["targetFrameMS"]);
        value && std::isfinite(*value) && *value > 0.0)
        return *value;
    return 16.66666667;
}

toml::parse_result& Widget::manifest() {
    if (!computedManifest) {
        _manifest = toml::parse_file((mainDirectory / "manifest.toml").string());
        computedManifest = true;
    }
    return _manifest;
}

void Widget::saveManifest() {
    if (!computedManifest || _manifest.empty()) return;
    std::ofstream file(mainDirectory / "manifest.toml");
    if (file) file << _manifest;
}
