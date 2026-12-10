#import "Window.h"
#import <Cocoa/Cocoa.h>

@interface WidgetWindow : NSWindow
@end

@implementation WidgetWindow

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (BOOL)canBecomeMainWindow {
    return NO;
}

@end

WindowHandler::WindowHandler() = default;

WindowHandler::~WindowHandler() {
    if (nsWindow) {
        NSWindow *window = CFBridgingRelease(nsWindow);
        [window close];
    }
}

WindowHandler::WindowHandler(WindowHandler&& other) noexcept
    : nsWindow(other.nsWindow), myView(other.myView) {
    other.nsWindow = nullptr;
    other.myView = nullptr;
}

WindowHandler& WindowHandler::operator=(WindowHandler&& other) noexcept {
    if (this != &other) {
        if (nsWindow) {
            NSWindow *window = CFBridgingRelease(nsWindow);
            [window close];
        }
        nsWindow = other.nsWindow;
        myView = other.myView;
        other.nsWindow = nullptr;
        other.myView = nullptr;
    }
    return *this;
}

void WindowHandler::create(CGRect frame, bool floating) {
    NSWindow *window = [[WidgetWindow alloc] initWithContentRect:frame
                                                     styleMask:NSWindowStyleMaskBorderless
                                                       backing:NSBackingStoreBuffered
                                                         defer:NO];

    [window setBackgroundColor:[NSColor colorWithCalibratedWhite:1.0 alpha:0.0]];
    [window setOpaque:NO];
    [window setLevel:floating ? NSFloatingWindowLevel : (CGWindowLevelForKey(kCGDesktopIconWindowLevelKey) + 1)];
    [window setHasShadow:floating];
    [window setIgnoresMouseEvents:floating];
    [window setAcceptsMouseMovedEvents:YES];

    myView = createView(frame);
    [window setContentView:(__bridge NSView *)myView];
    [window makeKeyAndOrderFront:nil];

    // Hand ownership of the NSWindow to the C++ side, matching the
    // CFBridgingRetain/__bridge pattern used for MyView in Render.mm.
    nsWindow = (__bridge_retained void *)window;
}

MyView WindowHandler::view() const {
    return myView;
}

void WindowHandler::setOrigin(CGPoint origin) {
    if (!nsWindow) return;
    NSWindow *window = (__bridge NSWindow *)nsWindow;
    [window setFrameOrigin:origin];
}

void WindowHandler::show() const {
    if (!nsWindow) return;
    NSWindow *window = (__bridge NSWindow *)nsWindow;
    [window makeKeyAndOrderFront:nil];
}

void WindowHandler::displayNow() const {
    if (!nsWindow) return;
    NSWindow *window = (__bridge NSWindow *)nsWindow;
    [window displayIfNeeded];
}
