#import "Render.h"
#import <Cocoa/Cocoa.h>
#include <cmath>
#include <utility>
#include <clipper2/clipper.h>

using namespace Clipper2Lib;

static void CollectPoints(void *info, const CGPathElement *element)
{
    auto *path = static_cast<PathD *>(info);

    switch (element->type)
    {
        case kCGPathElementMoveToPoint:
        case kCGPathElementAddLineToPoint:
            path->emplace_back(element->points[0].x, element->points[0].y);
            break;

        default:
            break;
    }
}

static PathD CGPathToPathD(CGPathRef path)
{
    PathD result;
    CGPathApply(path, &result, CollectPoints);
    return result;
}

static CGMutablePathRef PathsDToCGPath(const PathsD &paths)
{
    CGMutablePathRef cg = CGPathCreateMutable();

    for (const PathD &poly : paths)
    {
        if (poly.empty())
            continue;

        CGPathMoveToPoint(cg, nullptr, poly[0].x, poly[0].y);

        for (size_t i = 1; i < poly.size(); ++i)
        {
            CGPathAddLineToPoint(cg, nullptr, poly[i].x, poly[i].y);
        }

        CGPathCloseSubpath(cg);
    }

    return cg;
}

CGPathRef UnionPaths(std::initializer_list<CGPathRef> paths)
{
    PathsD input;

    for (CGPathRef p : paths)
        input.push_back(CGPathToPathD(p));

    PathsD output = Union(input, FillRule::NonZero);

    return PathsDToCGPath(output);
}

CGPathRef CreateSquirclePath(CGRect rect, CGFloat cornerRadius, CGFloat n = 5.0) {
    if (rect.size.width > rect.size.height) {
        CGFloat d = rect.size.height; // cap size: capped by two d×d circles, left and right
        CGFloat ratio = 2;
        CGRect r1 = {rect.origin, {d, d}};
        CGRect r2 = {{rect.origin.x + rect.size.width - d, rect.origin.y}, {d, d}};
        CGPathRef p1 = CreateSquirclePath(r1, cornerRadius, n);
        CGPathRef p2 = CreateSquirclePath(r2, cornerRadius, n);

        CGMutablePathRef rectPath = CGPathCreateMutable();
        CGPathMoveToPoint(rectPath, nullptr, rect.origin.x + d - cornerRadius*ratio, rect.origin.y);
        CGPathAddLineToPoint(rectPath, nullptr, rect.origin.x + rect.size.width - d + cornerRadius*ratio, rect.origin.y);
        CGPathAddLineToPoint(rectPath, nullptr, rect.origin.x + rect.size.width - d + cornerRadius*ratio, rect.origin.y + rect.size.height);
        CGPathAddLineToPoint(rectPath, nullptr, rect.origin.x + d - cornerRadius*ratio, rect.origin.y + rect.size.height);
        CGPathCloseSubpath(rectPath);

        CGPathRef finalPath = UnionPaths({
            rectPath,
            p1,
            p2
        });

        CGPathRelease(rectPath);
        CGPathRelease(p1);
        CGPathRelease(p2);

        return finalPath;
    }

    if (rect.size.height > rect.size.width) {
        CGFloat d = rect.size.width; // cap size: capped by two d×d circles, top and bottom
        CGFloat ratio = 2;
        CGRect r1 = {rect.origin, {d, d}};
        CGRect r2 = {{rect.origin.x, rect.origin.y + rect.size.height - d}, {d, d}};
        CGPathRef p1 = CreateSquirclePath(r1, cornerRadius, n);
        CGPathRef p2 = CreateSquirclePath(r2, cornerRadius, n);

        CGMutablePathRef rectPath = CGPathCreateMutable();
        CGPathMoveToPoint(rectPath, nullptr, rect.origin.x, rect.origin.y + d - cornerRadius*ratio);
        CGPathAddLineToPoint(rectPath, nullptr, rect.origin.x + rect.size.width, rect.origin.y + d - cornerRadius*ratio);
        CGPathAddLineToPoint(rectPath, nullptr, rect.origin.x + rect.size.width, rect.origin.y + rect.size.height - d + cornerRadius*ratio);
        CGPathAddLineToPoint(rectPath, nullptr, rect.origin.x, rect.origin.y + rect.size.height - d + cornerRadius*ratio);
        CGPathCloseSubpath(rectPath);

        CGPathRef finalPath = UnionPaths({
            rectPath,
            p1,
            p2
        });

        CGPathRelease(rectPath);
        CGPathRelease(p1);
        CGPathRelease(p2);

        return finalPath;
    }
    CGMutablePathRef path = CGPathCreateMutable();

    int points = 64; // more points = smoother curve
    for (int i = 0; i <= points; i++) {
        double t = (double)i / points * 2 * M_PI;

        double cos_t = cos(t);
        double sin_t = sin(t);

        // Superellipse formula: (|x/a|)^n + (|y/b|)^n = 1
        double x = pow(fabs(cos_t), 2.0 / n) * (cos_t < 0 ? -1 : 1);
        double y = pow(fabs(sin_t), 2.0 / n) * (sin_t < 0 ? -1 : 1);

        CGFloat px = rect.origin.x + rect.size.width / 2 * (1 + x);
        CGFloat py = rect.origin.y + rect.size.height / 2 * (1 + y);

        if (i == 0) {
            CGPathMoveToPoint(path, nullptr, px, py);
        } else {
            CGPathAddLineToPoint(path, nullptr, px, py);
        }
    }
    CGPathCloseSubpath(path);
    return path;
}

struct FontKey {
    std::string path;
    CGFloat size;

    bool operator==(const FontKey &other) const {
        return path == other.path && size == other.size;
    }
};

struct FontKeyHash {
    size_t operator()(const FontKey &k) const {
        size_t h1 = std::hash<std::string>{}(k.path);
        size_t h2 = std::hash<double>{}(k.size);
        return h1 ^ (h2 << 1);
    }
};

static std::unordered_map<FontKey, NSFont *, FontKeyHash> gFontCache;

NSFont *LoadFontFromFile_(std::string &filePath, CGFloat fontSize) {
    FontKey key{filePath, fontSize};

    auto it = gFontCache.find(key);
    if (it != gFontCache.end())
        return it->second;

    NSString *fontFilePath = [NSString stringWithUTF8String:filePath.c_str()];
    NSURL *fontURL = [NSURL fileURLWithPath:fontFilePath];
    if (!fontURL) {
        NSLog(@"Invalid font file path: %@", fontFilePath);
        return nil;
    }

    CFErrorRef error = nullptr;
    bool registered = CTFontManagerRegisterFontsForURL((__bridge CFURLRef)fontURL,
                                                      kCTFontManagerScopeProcess,
                                                      &error);
    if (!registered) {
        if (error) {
            CFStringRef errorDesc = CFErrorCopyDescription(error);
            NSLog(@"Failed to register font: %@", errorDesc);
            CFRelease(errorDesc);
            CFRelease(error);
        }
    }

    NSData *fontData = [NSData dataWithContentsOfURL:fontURL];
    if (!fontData) {
        NSLog(@"Failed to read font data at %@", fontFilePath);
        return nil;
    }

    CTFontDescriptorRef descriptor = CTFontManagerCreateFontDescriptorFromData((__bridge CFDataRef)fontData);
    if (!descriptor) {
        NSLog(@"Failed to create font descriptor");
        return nil;
    }

    // Try to create CTFont directly
    CTFontRef ctFont = CTFontCreateWithFontDescriptor(descriptor, fontSize, nullptr);
    if (!ctFont) {
        NSLog(@"Failed to create CTFont from descriptor");
        CFRelease(descriptor);
        return nil;
    }

    auto *font = (__bridge_transfer NSFont *)ctFont;

    gFontCache.emplace(key, font);

    return font;
}

@interface TextObject : NSObject {
@public
    Text text;
    __strong NSFont *strongFont;
}

- (instancetype)initWithText:(const Text &)t;

@end

@implementation TextObject

- (instancetype)initWithText:(const Text &)t {
    self = [super init];
    if (self) {
        text = t;    // std::string copy constructor
        strongFont = (__bridge NSFont *)t.font;
    }
    return self;
}

@end

@interface ImageObject : NSObject {
@public
    Image image;
}

- (instancetype)initWithImage:(const Image &)i;

@end

@implementation ImageObject

- (instancetype)initWithImage:(const Image &)i {
    self = [super init];
    if (self) {
        image = i;    // std::string copy constructor
    }
    return self;
}

@end

@implementation NSValue (WidgiesExtension)

+ (NSValue *)valueWithColorRect:(ColorRect)rect {
    return [NSValue valueWithBytes:&rect objCType:@encode(ColorRect)];
}

- (ColorRect)colorRectValue {
    ColorRect rect;
    [self getValue:&rect];
    return rect;
}

+ (NSValue *)valueWithLine:(Line)line {
    return [NSValue valueWithBytes:&line objCType:@encode(Line)];
}

- (Line)lineValue {
    Line line;
    [self getValue:&line];
    return line;
}

+ (NSValue *)valueWithCircle:(Circle)circle {
    return [NSValue valueWithBytes:&circle objCType:@encode(Circle)];
}

- (Circle)circleValue {
    Circle circle;
    [self getValue:&circle];
    return circle;
}

@end

static DragCallback gDragCallback = nullptr;
static NSMutableDictionary<NSString *, NSImage *> *gImageCache;

@interface MyViewOBJC : NSView {
    std::vector<ViewInputEvent> _inputEvents;
}
@property (nonatomic, strong) NSMutableArray *objectsToDraw;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *objectTypes;
@property (nonatomic, assign) CGPoint dragOffset; // mouse-click point relative to the window's origin, captured on mouseDown
- (void)addRectToDraw:(ColorRect)rect;
- (void)addOutlineRectToDraw:(OutlineRect)rect;
- (void)addTextToDraw:(Text)text;
- (void)addLineToDraw:(Line)line;
- (void)addCircleToDraw:(Circle)circle;
- (void)addImageToDraw:(Image)image;
- (void)appendInputEventBytes:(const void *)event;
- (void)takeInputEventsInto:(void *)destination;
@end

@implementation MyViewOBJC

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _objectsToDraw = [NSMutableArray array];
        _objectTypes   = [NSMutableArray array];
    }
    return self;
}

- (void)addRectToDraw:(ColorRect)rect {
    [self.objectsToDraw addObject:[NSValue valueWithColorRect:rect]];
    [self.objectTypes addObject:[NSNumber numberWithInt:OBJTYPE_RECT]];
    [self setNeedsDisplay:YES];
}

- (void)addOutlineRectToDraw:(OutlineRect)rect {
    [self.objectsToDraw addObject:[NSValue valueWithBytes:&rect objCType:@encode(OutlineRect)]];
    [self.objectTypes addObject:[NSNumber numberWithInt:OBJTYPE_OUTLINE_RECT]];
    [self setNeedsDisplay:YES];
}

- (void)addTextToDraw:(Text)text {
    [self.objectsToDraw addObject:[[TextObject alloc] initWithText:text]];
    [self.objectTypes addObject:[NSNumber numberWithInt:OBJTYPE_TEXT]];
    [self setNeedsDisplay:YES];
}

- (void)addLineToDraw:(Line)line {
    [self.objectsToDraw addObject:[NSValue valueWithLine:line]];
    [self.objectTypes addObject:[NSNumber numberWithInt:OBJTYPE_LINE]];
    [self setNeedsDisplay:YES];
}

- (void)addCircleToDraw:(Circle)circle {
    [self.objectsToDraw addObject:[NSValue valueWithCircle:circle]];
    [self.objectTypes addObject:[NSNumber numberWithInt:OBJTYPE_CIRCLE]];
    [self setNeedsDisplay:YES];
}

- (void)addImageToDraw:(Image)image {
    [self.objectsToDraw addObject:[[ImageObject alloc] initWithImage:image]];
    [self.objectTypes addObject:[NSNumber numberWithInt:OBJTYPE_IMAGE]];
    [self setNeedsDisplay:YES];
}

- (void)appendInputEventBytes:(const void *)eventBytes {
    const auto& event = *static_cast<const ViewInputEvent *>(eventBytes);
    _inputEvents.push_back(event);
}

- (void)takeInputEventsInto:(void *)destination {
    auto& result = *static_cast<std::vector<ViewInputEvent> *>(destination);
    result.swap(_inputEvents);
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (self.window) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(widgetWindowDidBecomeKey:)
                                                     name:NSWindowDidBecomeKeyNotification
                                                   object:self.window];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(widgetWindowDidResignKey:)
                                                     name:NSWindowDidResignKeyNotification
                                                   object:self.window];
    }
}

- (void)widgetWindowDidBecomeKey:(NSNotification *)notification {
    (void)notification;
    ViewInputEvent event{};
    event.type = ViewInputType::Focus;
    event.focused = true;
    [self appendInputEventBytes:&event];
}

- (void)widgetWindowDidResignKey:(NSNotification *)notification {
    (void)notification;
    ViewInputEvent event{};
    event.type = ViewInputType::Focus;
    event.focused = false;
    [self appendInputEventBytes:&event];
}

- (CGPoint)widgetPointForEvent:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    return CGPointMake(point.x, NSHeight(self.bounds) - point.y);
}

- (void)appendMouseButton:(NSEvent *)event pressed:(BOOL)pressed {
    const CGPoint point = [self widgetPointForEvent:event];
    ViewInputEvent input{};
    input.type = ViewInputType::MouseButton;
    input.button = static_cast<std::uint8_t>(event.buttonNumber);
    input.pressed = pressed;
    input.x = static_cast<float>(point.x);
    input.y = static_cast<float>(point.y);
    [self appendInputEventBytes:&input];
}

- (void)appendMouseMove:(NSEvent *)event {
    const CGPoint point = [self widgetPointForEvent:event];
    ViewInputEvent input{};
    input.type = ViewInputType::MouseMove;
    input.x = static_cast<float>(point.x);
    input.y = static_cast<float>(point.y);
    [self appendInputEventBytes:&input];
}

- (void)keyDown:(NSEvent *)event {
    ViewInputEvent input{};
    input.type = ViewInputType::Key;
    input.keyCode = static_cast<std::uint32_t>(event.keyCode);
    input.pressed = true;
    input.repeat = event.isARepeat;
    [self appendInputEventBytes:&input];
}

- (void)keyUp:(NSEvent *)event {
    ViewInputEvent input{};
    input.type = ViewInputType::Key;
    input.keyCode = static_cast<std::uint32_t>(event.keyCode);
    input.pressed = false;
    [self appendInputEventBytes:&input];
}

- (void)mouseMoved:(NSEvent *)event {
    [self appendMouseMove:event];
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

- (void)mouseDown:(NSEvent *)event {
    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:self];
    [self appendMouseButton:event pressed:YES];
    NSPoint mouseScreenLocation = [NSEvent mouseLocation];
    NSPoint windowOrigin = self.window.frame.origin;
    self.dragOffset = NSMakePoint(mouseScreenLocation.x - windowOrigin.x,
                                   mouseScreenLocation.y - windowOrigin.y);
}

- (void)mouseUp:(NSEvent *)event {
    [self appendMouseButton:event pressed:NO];
}

- (void)rightMouseDown:(NSEvent *)event {
    [self appendMouseButton:event pressed:YES];
}

- (void)rightMouseUp:(NSEvent *)event {
    [self appendMouseButton:event pressed:NO];
}

- (void)otherMouseDown:(NSEvent *)event {
    [self appendMouseButton:event pressed:YES];
}

- (void)otherMouseUp:(NSEvent *)event {
    [self appendMouseButton:event pressed:NO];
}

- (void)mouseDragged:(NSEvent *)event {
    [self appendMouseMove:event];
    NSPoint mouseScreenLocation = [NSEvent mouseLocation];
    CGPoint proposedOrigin = CGPointMake(mouseScreenLocation.x - self.dragOffset.x,
                                          mouseScreenLocation.y - self.dragOffset.y);

    CGPoint finalOrigin = proposedOrigin;
    if (gDragCallback) {
        finalOrigin = gDragCallback((__bridge MyView)self, proposedOrigin, (unsigned long)event.modifierFlags);
    }

    [self.window setFrameOrigin:finalOrigin];
}

- (void)rightMouseDragged:(NSEvent *)event {
    [self appendMouseMove:event];
}

- (void)otherMouseDragged:(NSEvent *)event {
    [self appendMouseMove:event];
}

- (void)scrollWheel:(NSEvent *)event {
    ViewInputEvent input{};
    input.type = ViewInputType::MouseScroll;
    input.deltaX = static_cast<float>(event.scrollingDeltaX);
    input.deltaY = static_cast<float>(event.scrollingDeltaY);
    [self appendInputEventBytes:&input];
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    CGContextRef context = [[NSGraphicsContext currentContext] CGContext];

    for (NSInteger i = 0; i < self.objectsToDraw.count; i++) {
        NSNumber *type = self.objectTypes[i];
        if (type.intValue == OBJTYPE_RECT) {
            ColorRect rect = [self.objectsToDraw[i] colorRectValue];
            rect.rect.origin.y = dirtyRect.size.height - rect.rect.size.height - rect.rect.origin.y;
            CGContextSetRGBFillColor(context, static_cast<float>(rect.color.r) / 255.0f,
                                              static_cast<float>(rect.color.g) / 255.0f,
                                              static_cast<float>(rect.color.b) / 255.0f,
                                              static_cast<float>(rect.color.a) / 255.0f);
            if (rect.squircle) {
                CGPathRef squirclePath = CreateSquirclePath(rect.rect, 20, 5.5);
                CGContextAddPath(context, squirclePath);
                CGContextFillPath(context);
                CGPathRelease(squirclePath);
            } else CGContextFillRect(context, rect.rect);
        } else if (type.intValue == OBJTYPE_OUTLINE_RECT) {
            OutlineRect rect;
            [self.objectsToDraw[i] getValue:&rect];
            rect.rect.origin.y = dirtyRect.size.height - rect.rect.size.height - rect.rect.origin.y;
            CGContextSetStrokeColorWithColor(context,
                [NSColor colorWithCalibratedRed:rect.color.r / 255.0
                                         green:rect.color.g / 255.0
                                          blue:rect.color.b / 255.0
                                         alpha:rect.color.a / 255.0].CGColor);
            CGContextSetLineWidth(context, rect.thickness);
            if (rect.squircle) {
                CGPathRef squirclePath = CreateSquirclePath(rect.rect, 20, 5.5);
                CGContextAddPath(context, squirclePath);
                CGContextStrokePath(context);
                CGPathRelease(squirclePath);
            } else CGContextStrokeRect(context, rect.rect);
        } else if (type.intValue == OBJTYPE_TEXT) {
            TextObject *obj = (TextObject *)self.objectsToDraw[i];
            Text text = obj->text;
            NSString *str = [NSString stringWithUTF8String:text.text.c_str()];
            NSDictionary *attrs = @{
                NSFontAttributeName: obj->strongFont ?: (__bridge NSFont *)text.font,
                NSForegroundColorAttributeName: [NSColor colorWithCalibratedRed:text.color.r/255.0
                                                                          green:text.color.g/255.0
                                                                           blue:text.color.b/255.0
                                                                          alpha:text.color.a/255.0]
            };
            CGSize textSize = [str sizeWithAttributes:attrs];
            CGPoint pos = text.position;
            if (text.centered) {
                pos.x -= textSize.width / 2.0;
                pos.y -= textSize.height / 2.0;
            }
            pos.y = dirtyRect.size.height - textSize.height - pos.y;
            [str drawAtPoint:pos withAttributes:attrs];
        } else if (type.intValue == OBJTYPE_LINE) {
            Line line = [self.objectsToDraw[i] lineValue];

            CGContextSetLineWidth(context, line.thickness);
            CGContextSetLineCap(context, line.buttLinecap ? kCGLineCapRound : kCGLineCapButt);

            NSColor *strokeColor = [NSColor colorWithCalibratedRed:line.color.r / 255.0
                                                             green:line.color.g / 255.0
                                                              blue:line.color.b / 255.0
                                                             alpha:line.color.a / 255.0];
            CGContextSetStrokeColorWithColor(context, strokeColor.CGColor);

            CGContextMoveToPoint(context, line.start.x, dirtyRect.size.height - line.start.y);
            CGContextAddLineToPoint(context, line.end.x, dirtyRect.size.height - line.end.y);
            CGContextStrokePath(context);
        } else if (type.intValue == OBJTYPE_CIRCLE) {
            Circle circle = [self.objectsToDraw[i] circleValue];
            NSColor *fillColor = [NSColor colorWithCalibratedRed:circle.color.r / 255.0
                                                           green:circle.color.g / 255.0
                                                            blue:circle.color.b / 255.0
                                                           alpha:circle.color.a / 255.0];
            CGContextSetLineWidth(context, circle.thickness);
            CGContextSetStrokeColorWithColor(context, fillColor.CGColor);
            CGContextSetFillColorWithColor(context, fillColor.CGColor);

            CGRect rect = CGRectMake(circle.center.x - circle.radius,
                                     dirtyRect.size.height - circle.center.y - circle.radius,
                                     circle.radius * 2,
                                     circle.radius * 2);

            CGContextAddEllipseInRect(context, rect);

            if (circle.filled)
                CGContextFillPath(context);
            else
                CGContextStrokePath(context);
        } else if (type.intValue == OBJTYPE_IMAGE) {
            ImageObject *obj = (ImageObject *)self.objectsToDraw[i];

            NSString *path = [NSString stringWithUTF8String:obj->image.imagePath.c_str()];
            NSImage *image = gImageCache[path];

            if (!image) {
                image = [[NSImage alloc] initWithContentsOfFile:path];
                if (image)
                    gImageCache[path] = image;
            }

            if (image) {
                obj->image.rect.origin.y = dirtyRect.size.height - obj->image.rect.size.height - obj->image.rect.origin.y;
                if (obj->image.squircle) {
                    CGContextSaveGState(context);

                    CGPathRef squircle = CreateSquirclePath(obj->image.rect, 20, 5.5);
                    CGContextAddPath(context, squircle);
                    CGContextClip(context);

                    [image drawInRect:obj->image.rect
                             fromRect:NSZeroRect
                            operation:NSCompositingOperationSourceOver
                             fraction:1.0];

                    CGPathRelease(squircle);

                    CGContextRestoreGState(context);
                } else {
                    [image drawInRect:obj->image.rect
                             fromRect:NSZeroRect
                            operation:NSCompositingOperationSourceOver
                             fraction:1.0];
                }
            }
        }
    }

    [self.objectsToDraw removeAllObjects];
    [self.objectTypes removeAllObjects];
}

@end

MyView createView(CGRect frame) {
    MyViewOBJC *view = [[MyViewOBJC alloc] initWithFrame:frame];
    return (MyView)CFBridgingRetain(view);
}

void addRectToDraw(MyView view, ColorRect rect) {
    auto myView = (__bridge MyViewOBJC *)view;
    [myView addRectToDraw:rect];
}

void addOutlineRectToDraw(MyView view, OutlineRect rect) {
    auto myView = (__bridge MyViewOBJC *)view;
    [myView addOutlineRectToDraw:rect];
}

void addTextToDraw(MyView view, Text text) {
    auto myView = (__bridge MyViewOBJC *)view;
    [myView addTextToDraw:std::move(text)];
}

void addLineToDraw(MyView view, Line line) {
    auto myView = (__bridge MyViewOBJC *)view;
    [myView addLineToDraw:line];
}

void addCircleToDraw(MyView view, Circle circle) {
    auto myView = (__bridge MyViewOBJC *)view;
    [myView addCircleToDraw:circle];
}

void addImageToDraw(MyView view, Image image) {
    auto myView = (__bridge MyViewOBJC *)view;
    [myView addImageToDraw:std::move(image)];
}

std::vector<ViewInputEvent> takeInputEvents(MyView view) {
    if (!view) return {};
    auto myView = (__bridge MyViewOBJC *)view;
    std::vector<ViewInputEvent> events;
    [myView takeInputEventsInto:&events];
    return events;
}

void setDragCallback(DragCallback callback) {
    gDragCallback = callback;
}

Font FontWithSize(Font baseFont, CGFloat fontSize) {
    if (!baseFont || !std::isfinite(fontSize) || fontSize <= 0.0)
        return baseFont;
    NSFont *font = (__bridge NSFont *)baseFont;
    NSFont *resized = [NSFont fontWithDescriptor:font.fontDescriptor size:fontSize];
    return resized ? (__bridge Font)resized : baseFont;
}

Font LoadFontFromFile(std::string &filePath, CGFloat fontSize) {
    return (__bridge Font)LoadFontFromFile_(filePath, fontSize);
}
