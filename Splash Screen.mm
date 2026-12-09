#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

#include <thread>
#include <atomic>
#include <iostream>
#include <string>


@interface SplashView : NSView

@property float progress;
@property int statusIndex;
@property(retain) NSString* statusText;

@end


@implementation SplashView


- (void)drawRect:(NSRect)dirtyRect
{
    CGContextRef ctx =
        [[NSGraphicsContext currentContext] CGContext];

    // Card

    CGRect card =
    CGRectMake(
        60,
        30,
        300,
        440
    );


    CGPathRef cardPath =
        CGPathCreateWithRoundedRect(
            card,
            28,
            28,
            nullptr
        );


    CGContextSetRGBFillColor(
        ctx,
        0.12,
        0.12,
        0.13,
        1
    );


    CGContextAddPath(
        ctx,
        cardPath
    );

    CGContextFillPath(ctx);

    CGPathRelease(cardPath);



    auto text =
    [&](NSString* value,
        float x,
        float y,
        float size,
        float alpha)
    {
        NSDictionary* attributes =
        @{
            NSFontAttributeName:
                [NSFont systemFontOfSize:size],

            NSForegroundColorAttributeName:
                [NSColor colorWithWhite:1 alpha:alpha]
        };


        [value drawAtPoint:
            NSMakePoint(x,y)
            withAttributes:attributes];
    };

    auto symbol =
    [&](NSString* symbolName,
        float x,
        float y,
        float max_size, // Changed to max_size to respect aspect ratio
        float alpha)
    {
        // 1. Create a configuration for a flat white color palette
        NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPaletteColors:@[[NSColor whiteColor]]];

        // 2. Load the symbol applied with the white configuration
        NSImage *rawImage = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
        NSImage *symbolImage = [rawImage imageWithSymbolConfiguration:config];

        if (symbolImage) {
            [symbolImage setTemplate:YES];

            // 1. Calculate the proportional size to prevent stretching
            NSSize originalSize = [symbolImage size];
            float aspectRatio = originalSize.width / originalSize.height;

            float targetWidth = max_size;
            float targetHeight = max_size;

            if (aspectRatio > 1.0f) {
                // Image is wider than it is tall
                targetHeight = max_size / aspectRatio;
            } else {
                // Image is taller than it is wide
                targetWidth = max_size * aspectRatio;
            }

            [NSGraphicsContext saveGraphicsState];

            // 2. Center using the newly calculated proportional dimensions
            float centerX = x + (targetWidth / 2.0f);
            float centerY = y + (targetHeight / 2.0f);

            NSAffineTransform *transform = [NSAffineTransform transform];
            [transform translateXBy:centerX yBy:centerY];
            [transform rotateByDegrees:45.0f];
            [transform concat];

            // 3. Draw using proportional sizes centered at (0,0)
            NSRect centeredRect = NSMakeRect(-targetWidth / 2.0f, -targetHeight / 2.0f, targetWidth, targetHeight);

            [symbolImage drawInRect:centeredRect
                           fromRect:NSZeroRect
                          operation:NSCompositingOperationSourceOver
                           fraction:alpha];

            [NSGraphicsContext restoreGraphicsState];
        }
    };

    // Icon

    CGRect icon =
    CGRectMake(
        178,
        360,
        64,
        64
    );


    CGPathRef iconPath =
        CGPathCreateWithRoundedRect(
            icon,
            16,
            16,
            nullptr
        );


    CGContextSetRGBFillColor(
        ctx,
        0.15,
        0.35,
        0.8,
        1
    );


    CGContextAddPath(
        ctx,
        iconPath
    );

    CGContextFillPath(ctx);

    CGPathRelease(iconPath);



    symbol(
        @"puzzlepiece.fill",
        178,
        371,
        64,
        1
    );



    // Title

    text(
        @"Compiling your widgets",
        105,
        310,
        16,
        1
    );


    text(
        self.statusText ?: @"Starting...",
        105,
        285,
        13,
        0.7
    );



    // Progress background

    CGRect bar =
    CGRectMake(
        90,
        240,
        240,
        6
    );


    CGPathRef barPath =
        CGPathCreateWithRoundedRect(
            bar,
            5,
            5,
            nullptr
        );


    CGContextSetRGBFillColor(
        ctx,
        0.25,
        0.25,
        0.27,
        1
    );


    CGContextAddPath(
        ctx,
        barPath
    );

    CGContextFillPath(ctx);

    CGPathRelease(barPath);



    // Progress fill

    CGRect fill =
    CGRectMake(
        90,
        240,
        240 * self.progress,
        6
    );


    CGPathRef fillPath =
        CGPathCreateWithRoundedRect(
            fill,
            5,
            5,
            nullptr
        );


    CGContextSetRGBFillColor(
        ctx,
        0.35,
        0.65,
        1,
        1
    );


    CGContextAddPath(
        ctx,
        fillPath
    );

    CGContextFillPath(ctx);

    CGPathRelease(fillPath);



    NSString* percent =
    [NSString stringWithFormat:
        @"%.0f%%",
        self.progress * 100
    ];


    text(
        percent,
        200,
        205,
        13,
        0.7
    );



    NSArray* steps =
    @[
        @"Reading widget definitions",
        @"Compiling Widgets",
        @"Computing Widget Layout",
        @"Starting Widgets"
    ];



    int active = self.statusIndex;



    for(int i = 0; i < (int)steps.count; i++)
    {
        NSString* symbolString;


        if (i < active)
            symbolString = @"✓";
        else if (i == active)
            symbolString = @"●";
        else
            symbolString = @"○";


        float alpha =
            i <= active ? 1.0 : 0.4;


        text(
            [NSString stringWithFormat:
                @"%@  %@",
                symbolString,
                steps[i]
            ],
            100,
            (float)(165 - i * 28),
            13,
            alpha
        );
    }
}


@end



void stdinThread(SplashView* view)
{
    std::string line;

    while(std::getline(std::cin, line))
    {
        if(line.rfind("PROGRESS ", 0) == 0)
        {
            float value =
                std::stof(line.substr(9));

            dispatch_async(
                dispatch_get_main_queue(),
                ^{
                    view.progress = value / 100.0f;
                    [view setNeedsDisplay:YES];
                }
            );
        }

        else if(line.rfind("STATUS ", 0) == 0)
        {
            int state =
                std::stoi(line.substr(7));


            dispatch_async(
                dispatch_get_main_queue(),
                ^{
                    view.statusIndex = state;
                    [view setNeedsDisplay:YES];
                }
            );
        }
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        [NSApp terminate:nil];
    });
}




int main()
{
    @autoreleasepool
    {

        NSApplication* app =
            [NSApplication sharedApplication];

        [app setActivationPolicy:
            NSApplicationActivationPolicyAccessory];

        NSRect rect =
            NSMakeRect(
                0,
                0,
                420,
                520
            );

        NSWindow* window =
        [[NSWindow alloc]
            initWithContentRect:
                rect

            styleMask:
                NSWindowStyleMaskBorderless

            backing:
                NSBackingStoreBuffered

            defer:
                NO
        ];

        [window setOpaque:NO];

        [window setBackgroundColor:
            [NSColor colorWithWhite: 1.0 alpha: 0.0]
        ];

        SplashView* view =
        [[SplashView alloc]
            initWithFrame:
                rect
        ];

        [window setContentView:view];

        [window center];

        [window makeKeyAndOrderFront:nil];

        [app activateIgnoringOtherApps:YES];

        std::thread reader(
            stdinThread,
            view
        );

        reader.detach();

        [app run];
    }


    return 0;
}