//
// WindowHandler wraps the raw Cocoa NSWindow calls needed to create and
// move a single borderless, desktop-level widget window, so callers never
// have to touch objc_msgSend / cls / sel directly.
//

#ifndef WIDGIES_WINDOW_H
#define WIDGIES_WINDOW_H

#include <CoreGraphics/CoreGraphics.h>
#include "Render/Render.h"

class WindowHandler {
public:
    WindowHandler();
    ~WindowHandler();

    WindowHandler(const WindowHandler&) = delete;
    WindowHandler& operator=(const WindowHandler&) = delete;

    // A WindowHandler owns a live NSWindow, so it can be moved (e.g. as
    // part of a Widget being moved into a vector) but not copied.
    WindowHandler(WindowHandler&& other) noexcept;
    WindowHandler& operator=(WindowHandler&& other) noexcept;

    // Creates a borderless, desktop-level window sized/positioned to
    // `frame` (in Cocoa's native bottom-left-origin screen coordinates),
    // with a MyView filling its content area. Safe to call once per
    // WindowHandler. Pass floating=true for transient UI (e.g. a splash
    // screen) that should sit above normal windows instead of at the
    // desktop-icon level widgets normally live at.
    void create(CGRect frame, bool floating = false);

    // The MyView for this window's content area, for use with the
    // existing addRectToDraw/addTextToDraw/addLineToDraw functions.
    // Null until create() has been called.
    [[nodiscard]] MyView view() const;

    // Moves the window on screen without touching its size. `origin` is
    // in Cocoa's native bottom-left-origin screen coordinates.
    void setOrigin(CGPoint origin);

    void show() const;

    // Forces a synchronous redraw right now, instead of waiting for the
    // normal deferred display cycle. Needed for UI (like a splash screen)
    // that must visibly update in between blocking calls made before the
    // app's run loop has started (e.g. popen() during widget compilation).
    void displayNow() const;

private:
    void* nsWindow = nullptr; // NSWindow*, kept opaque outside Window.mm
    MyView myView = nullptr;
};

#endif //WIDGIES_WINDOW_H
