#include <objc/runtime.h>
#include <objc/message.h>
#include <objc/objc.h>
#include <CoreGraphics/CoreGraphics.h>
#include <CoreVideo/CoreVideo.h>
#include <filesystem>
#include <vector>
#include <algorithm>
#include <string>
#include <toml++/toml.hpp>
#include <TargetConditionals.h>

#include <Widget/Widget.h>
#include <Render/Render.h>
#include <Helpers.h>
#include <thread>
#include <Cocoa/Cocoa.h>

#include "Splash/Splash.h"
using namespace std;
namespace fs = filesystem;

#define cls objc_getClass
#define sel sel_getUid
#define msg ((id (*)(id, SEL, ...))objc_msgSend)

#if defined(__i386__)
// 32-bit Intel ALWAYS requires indirect structure pointers (_stret)
#define msgRect(target, selector, ...) \
        ({ \
            CGRect _stret_buffer; \
            ((void (*)(CGRect*, id, SEL, ...))objc_msgSend_stret)(&_stret_buffer, (target), (selector), ##__VA_ARGS__); \
            _stret_buffer; \
        })
#elif defined(__x86_64__)
// 64-bit Intel allows vector optimization, but forces _stret for 32-byte structs if optimized out
#define msgRect(target, selector, ...) \
        ({ \
            CGRect _stret_buffer; \
            ((void (*)(CGRect*, id, SEL, ...))objc_msgSend_stret)(&_stret_buffer, (target), (selector), ##__VA_ARGS__); \
            _stret_buffer; \
        })
#else
// Apple Silicon (ARM64) never uses _stret. Regular message passing handles it cleanly.
#define msgRect(target, selector, ...) \
        ((CGRect (*)(id, SEL, ...))objc_msgSend)((target), (selector), ##__VA_ARGS__)
#endif

#if defined(__i386__)
// 32-bit Intel requires legacy x87 FPU-stack routing via objc_msgSend_fpret
#define msgFp ((CGFloat (*)(id, SEL, ...))objc_msgSend_fpret)

#elif defined(__x86_64__)
// 64-bit Intel uses standard objc_msgSend since CGFloat maps to a standard 64-bit double
#define msgFp ((CGFloat (*)(id, SEL, ...))objc_msgSend)

#else
// Apple Silicon (ARM64) never uses _fpret. Regular message passing handles it cleanly.
#define msgFp ((CGFloat (*)(id, SEL, ...))objc_msgSend)
#endif

#define msgPoint ((CGPoint (*)(id, SEL, ...))objc_msgSend)
#define cls_msg ((id (*)(Class, SEL, ...))objc_msgSend)
#define cls_msgPoint ((CGPoint (*)(Class, SEL, ...))objc_msgSend)
namespace {
    struct AABB { double x, y, w, h; };
}

static Font font;

static std::vector<std::unique_ptr<Widget>> widgets;
static fs::path gum;
static fs::path resources;
static double screenHeight = 0;
static double screenWidth = 0;

static Widget* findWidgetByView(MyView view) {
    for (const auto &widget : widgets) {
        if (widget->view() == view) return widget.get();
    }
    return nullptr;
}

static bool aabbOverlap(AABB a, AABB b) {
    return a.x < b.x + b.w && a.x + a.w > b.x &&
           a.y < b.y + b.h && a.y + a.h > b.y;
}

static CGPoint resolveDragPosition(MyView view, CGPoint proposedOrigin, unsigned long modifierFlags) {
    Widget *widget = findWidgetByView(view);
    if (!widget) return proposedOrigin;
    if (modifierFlags & (1 << 18)) return proposedOrigin; // 1 << 18 is ctrl

    constexpr double padding = 10.0;
    constexpr double snapDistance = padding * 2.0;

    double prevX = widget->x;
    double prevY = widget->y;
    double proposedX = proposedOrigin.x;
    double proposedY = screenHeight - proposedOrigin.y - widget->height;

    std::vector<AABB> obstacles;
    for (auto &o : widgets) {
        auto other = o.get();
        if (other == widget) continue;
        obstacles.push_back({
            .x = static_cast<double>(other->x),
            .y = static_cast<double>(other->y),
            .w = other->width,
            .h = other->height
        });
    }

    // ------------------------------------------------------------
    // Pass 1: Resolve X collisions.
    // ------------------------------------------------------------
    double resolvedX = proposedX;
    for (const auto &o : obstacles) {
        AABB moved{
            resolvedX - padding,
            prevY - padding,
            widget->width + padding * 2,
            widget->height + padding * 2
        };

        if (!aabbOverlap(moved, o))
            continue;

        if (proposedX > prevX)
            resolvedX = std::min(resolvedX, o.x - widget->width - padding);
        else if (proposedX < prevX)
            resolvedX = std::max(resolvedX, o.x + o.w + padding);
    }

    // ------------------------------------------------------------
    // Pass 2: Resolve Y collisions.
    // ------------------------------------------------------------
    double resolvedY = proposedY;
    for (const auto &o : obstacles) {
        AABB moved{
            resolvedX - padding,
            resolvedY - padding,
            widget->width + padding * 2,
            widget->height + padding * 2
        };

        if (!aabbOverlap(moved, o))
            continue;

        if (proposedY > prevY)
            resolvedY = std::min(resolvedY, o.y - widget->height - padding);
        else if (proposedY < prevY)
            resolvedY = std::max(resolvedY, o.y + o.h + padding);
    }

    // ------------------------------------------------------------
    // Shift = edge snapping
    // ------------------------------------------------------------
    if (modifierFlags & (1 << 17)) { // 1 << 17 is shift

        for (const auto &o : obstacles) {

            double left   = resolvedX;
            double right  = resolvedX + widget->width;
            double top    = resolvedY;
            double bottom = resolvedY + widget->height;

            double oLeft   = o.x;
            double oRight  = o.x + o.w;
            double oTop    = o.y;
            double oBottom = o.y + o.h;

            bool verticalOverlap =
                std::max(top, oTop) <= std::min(bottom, oBottom);

            bool horizontalOverlap =
                std::max(left, oLeft) <= std::min(right, oRight);

            // Snap X edges
            if (verticalOverlap) {

                // left -> left
                if (std::abs(left - oLeft) <= snapDistance)
                    resolvedX = oLeft - padding;

                // left -> right
                if (std::abs(left - oRight) <= snapDistance)
                    resolvedX = oRight + padding;

                // right -> left
                if (std::abs(right - oLeft) <= snapDistance)
                    resolvedX = oLeft - widget->width - padding;

                // right -> right
                if (std::abs(right - oRight) <= snapDistance)
                    resolvedX = oRight - widget->width + padding;
            }

            // Snap Y edges
            if (horizontalOverlap) {

                // top -> top
                if (std::abs(top - oTop) <= snapDistance)
                    resolvedY = oTop - padding;

                // top -> bottom
                if (std::abs(top - oBottom) <= snapDistance)
                    resolvedY = oBottom + padding;

                // bottom -> top
                if (std::abs(bottom - oTop) <= snapDistance)
                    resolvedY = oTop - widget->height - padding;

                // bottom -> bottom
                if (std::abs(bottom - oBottom) <= snapDistance)
                    resolvedY = oBottom - widget->height + padding;
            }
        }

        // Optional screen edge snapping
        if (std::abs(resolvedX) <= snapDistance)
            resolvedX = padding;

        if (std::abs(resolvedY) <= snapDistance)
            resolvedY = padding;

        if (std::abs((resolvedX + widget->width) - screenWidth) <= snapDistance)
            resolvedX = screenWidth - widget->width - padding;

        if (std::abs((resolvedY + widget->height) - screenHeight) <= snapDistance)
            resolvedY = screenHeight - widget->height - padding;
    }

    widget->x = static_cast<int>(resolvedX);
    widget->y = static_cast<int>(resolvedY);

    return CGPointMake(
        resolvedX,
        screenHeight - resolvedY - widget->height
    );
}

static void applicationDidBecomeActive(id, SEL, id) {
    //[[NSApplication sharedApplication] unhide:nil];
    [[NSWorkspace sharedWorkspace] hideOtherApplications];
}

static void applicationDidResignActive(id, SEL, id) {
    //[[NSApplication sharedApplication] hide:nil];
}

static void applicationWillTerminate(id, SEL, id) {
    // cleanup
}

static id createDelegate() {
    static Class delegateClass = nil;

    if (!delegateClass) {
        // Create new class at runtime inheriting from NSObject
        delegateClass = objc_allocateClassPair(cls("NSObject"), "MyAppDelegate", 0);

        // Add delegate methods as C function implementations
        class_addMethod(delegateClass, sel("applicationDidBecomeActive:"), reinterpret_cast<IMP>(applicationDidBecomeActive), "v@:@");
        class_addMethod(delegateClass, sel("applicationDidResignActive:"), reinterpret_cast<IMP>(applicationDidResignActive), "v@:@");
        class_addMethod(delegateClass, sel("applicationWillTerminate:"), reinterpret_cast<IMP>(applicationWillTerminate), "v@:@");

        objc_registerClassPair(delegateClass);
    }

    // Create and return an instance of the delegate class
    id delegate = ((id (*)(id, SEL))objc_msgSend)(
    (id)delegateClass,
    sel("new"));

    return delegate;
}

static void placeWidget(Widget& widget, const std::vector<Widget*>& placedWidgets) {
    constexpr double padding = 10;

    widget.x = padding;
    widget.y = padding;

    bool changed;

    do {
        changed = false;

        AABB current{
            static_cast<double>(widget.x),
            static_cast<double>(widget.y),
            widget.width,
            widget.height
        };

        for (const auto& otherPtr : placedWidgets) {
            Widget* other = otherPtr;

            // Ignore itself
            if (other == &widget)
                continue;

            AABB obstacle{
                static_cast<double>(other->x),
                static_cast<double>(other->y),
                other->width,
                other->height
            };

            if (!aabbOverlap(current, obstacle))
                continue;

            /*
             * Try moving right first.
             *
             * Example:
             *
             * ┌────┐ ┌────┐
             * │ A  │ │ B  │
             * └────┘ └────┘
             *
             * Put B after A.
             */
            double rightX = other->x + other->width + padding;

            if (rightX + widget.width <= screenWidth) {
                widget.x = static_cast<int>(rightX);
            } else {
                /*
                 * No room right.
                 *
                 * Put it below:
                 *
                 * ┌────┐
                 * │ A  │
                 * └────┘
                 *
                 * ┌────┐
                 * │ B  │
                 * └────┘
                 */
                widget.x = padding;
                widget.y = static_cast<int>(
                    other->y + other->height + padding
                );
            }

            changed = true;

            current = {
                static_cast<double>(widget.x),
                static_cast<double>(widget.y),
                widget.width,
                widget.height
            };
        }

    } while (changed);
}

int main(int argc, const char* argv[]) {
    resources = fs::path{argv[0]}.parent_path().parent_path() / "Resources";
    string fontPath = resources / "JetBrainsMono-Regular.ttf";
    gum = resources / "gumc";
    string widgetDirectory = fs::path{getUserHome()} / "Library" / "Application Support" / "Widgies" / "widgets";

    font = LoadFontFromFile(fontPath, 13);

    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];

    // --- GET SCREEN SIZE --- (moved up: each widget needs this to place its own window)
    NSScreen *screen = [NSScreen mainScreen];
    CGRect screenFrame = [screen frame];

    // On macOS Retina screens, frame.size is in points.
    screenWidth  = screenFrame.size.width;
    screenHeight = screenFrame.size.height;

    CGFloat menuBarHeight = [[NSStatusBar systemStatusBar] thickness];
    screenHeight -= menuBarHeight;

    setDragCallback(&resolveDragPosition);

    Splash splash;
    splash.start(resources / "SplashScreen");
    splash.progress(0);
    splash.status(0);

    vector<fs::path> widgetDirs;
    for (const auto& entry : fs::directory_iterator(widgetDirectory)) {
        if (entry.is_directory()) widgetDirs.push_back(entry.path());
    }

    for (int i = 0; i < widgetDirs.size(); i++) {
        int percent = static_cast<int>(static_cast<float>(i+1) / static_cast<float>(widgetDirs.size()) * 100);
        splash.progress(percent);
    }

    splash.progress(0);
    splash.status(1);

    size_t compiled = 0;
    for (const auto& dir : widgetDirs) {
        std::string name = dir.filename().string();
        double fraction = static_cast<double>(compiled+1) / static_cast<double>(std::max<size_t>(1, widgetDirs.size()));

        auto widget = std::make_unique<Widget>();
        widget->setDraw(dir / "src" / "main.cpp");
        widget->setMainDirectory(dir);
        if (!widget->build(gum)) {
            splash.stop();

            auto& widgetManifest = widget->manifest();
            const bool cmakeBuild = !widgetManifest.empty()
                && widgetManifest["build"]["cmake"].value<bool>().value_or(false);
            fs::path fileToReveal = cmakeBuild
                ? widget->mainDirectory / "CMakeLists.txt"
                : widget->mainDirectory / "build" / "main.cpp";
            if (!fs::exists(fileToReveal))
                fileToReveal = widget->mainDirectory / "manifest.toml";

            NSString* nsString = [NSString stringWithUTF8String:fileToReveal.string().c_str()];
            NSURL* fileURL = [NSURL fileURLWithPath:nsString];
            [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[fileURL]];
            return 1;
        }

        // Dry-run once against zeroed sample data purely to measure the
        // widget's footprint, used to size its window below.
        widget->computeBounds();

        widgets.push_back(std::move(widget));

        splash.progress(static_cast<int>(fraction * 100));

        compiled++;
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(250));

    splash.progress(0);
    splash.status(2);

    std::vector<Widget*> placedWidgets;

    size_t placed = 0;

    for (auto& widget : widgets) {
        placeWidget(*widget, placedWidgets);

        placedWidgets.push_back(widget.get());

        double fraction =
            static_cast<double>(placed + 1) /
            static_cast<double>(std::max<size_t>(1, widgets.size()));

        splash.progress(static_cast<int>(fraction * 100));
        placed++;
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(250));

    splash.progress(0);
    splash.status(3);
    size_t started = 0;
    for (auto &widget : widgets) {
        double fraction = static_cast<double>(started+1) / static_cast<double>(std::max<size_t>(1, widgets.size()));
        widget->createWindow(screenHeight);
        widget->startDisplayLink(widget->targetFrameMS(), font); // targetFrameMS is a host-side frame interval
        splash.progress(static_cast<int>(fraction * 100));
        started++;
    }

    std::this_thread::sleep_for(std::chrono::milliseconds(250));

    splash.stop();

    static id delegate = createDelegate();
    printf("delegate = %p\n", delegate);

    [app setDelegate:delegate];
    [app run];
    return 0;
}
