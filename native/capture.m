#import "services.h"
#import <ScreenCaptureKit/ScreenCaptureKit.h>

// Area selection stays on one screen so the scale is unambiguous. A full
// display capture uses the display under the pointer when the user starts.
@interface RKSelectionPanel : NSPanel
@end
@implementation RKSelectionPanel
// Accept clicks and Escape without activating the app that owns the overlay.
- (instancetype)initWithContentRect:(NSRect)frame {
    return [super initWithContentRect:frame
                            styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                              backing:NSBackingStoreBuffered
                                defer:NO];
}
- (BOOL)canBecomeKeyWindow {
    return YES;
}
- (void)sendEvent:(NSEvent *)event {
    if (event.type == NSEventTypeKeyDown && event.keyCode == 53) {
        [self.contentView cancelOperation:nil];
    } else
        [super sendEvent:event];
}
@end

@interface RKSelectionView : NSView
@property SCDisplay *display;
@property SCShareableContent *content;
@property SCWindow *target;
@property NSArray<SCWindow *> *windows;
@property BOOL pickWindow, tracking, zh;
@property NSPoint anchor;
@property NSRect selection;
@property NSString *output;
@end

static NSArray<RKSelectionPanel *> *panels;
static BOOL capturing;
static void dismissSelectors(void) {
    for (NSPanel *panel in panels)
        [panel orderOut:nil];
    panels = nil;
}
static void finishCapture(NSString *type, NSString *path) {
    dismissSelectors();
    capturing = NO;
    RKPost(type, path);
}
static void shoot(SCShareableContent *content, SCDisplay *display, SCWindow *window, CGRect area,
                  NSString *path) {
    dismissSelectors();
    SCContentFilter *filter;
    SCStreamConfiguration *config = [SCStreamConfiguration new];
    if (window) {
        filter = [[SCContentFilter alloc] initWithDesktopIndependentWindow:window];
        config.ignoreShadowsSingleWindow = YES;
        area = filter.contentRect;
        if (CGRectIsEmpty(area))
            area = window.frame;
        // Current-process shareable content can redact even our own window size.
        if (CGRectIsEmpty(area))
            area = [NSApp windowWithWindowNumber:window.windowID].frame;
    } else {
        NSMutableArray *excluded = [NSMutableArray array];
        for (SCWindow *w in content.windows)
            if (w.owningApplication.processID == NSProcessInfo.processInfo.processIdentifier)
                [excluded addObject:w];
        filter = [[SCContentFilter alloc] initWithDisplay:display excludingWindows:excluded];
        if (CGRectIsEmpty(area))
            area = CGRectMake(0, 0, display.width, display.height);
        config.sourceRect = area;
        filter.includeMenuBar = YES;
    }
    if (CGRectIsEmpty(area) || filter.pointPixelScale <= 0) {
        finishCapture(@"captureError", nil);
        return;
    }
    config.showsCursor = NO;
    config.width = MAX(1, lround(area.size.width * filter.pointPixelScale));
    config.height = MAX(1, lround(area.size.height * filter.pointPixelScale));
    // The overlays were created after the shareable-content snapshot.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
      [SCScreenshotManager captureImageWithFilter:filter
                                    configuration:config
                                completionHandler:^(CGImageRef image, NSError *error) {
                                  BOOL ok = !error && RKWriteImage(image, path);
                                  dispatch_async(dispatch_get_main_queue(), ^{
                                    finishCapture(ok ? @"capture" : @"captureError", path);
                                  });
                                }];
    });
}

@implementation RKSelectionView
- (BOOL)isFlipped {
    return YES;
}
- (BOOL)acceptsFirstResponder {
    return YES;
}
- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}
- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:NSCursor.crosshairCursor];
}
- (void)cancelOperation:(id)sender {
    finishCapture(@"cancel", nil);
}
- (void)rightMouseDown:(NSEvent *)event {
    [self cancelOperation:nil];
}
- (NSPoint)local:(NSEvent *)event {
    return [self convertPoint:event.locationInWindow fromView:nil];
}
- (void)mouseMoved:(NSEvent *)event {
    if (!_pickWindow)
        return;
    CGPoint origin = _display.frame.origin;
    NSPoint p = [self local:event];
    _target = nil;
    _selection = NSZeroRect;
    for (SCWindow *window in _windows) {
        if (window.windowLayer != 0 ||
            window.owningApplication.processID == NSProcessInfo.processInfo.processIdentifier)
            continue;
        NSRect r = NSOffsetRect(window.frame, -origin.x, -origin.y);
        if (NSPointInRect(p, r)) {
            _target = window;
            _selection = r;
            break;
        }
    }
    self.needsDisplay = YES;
}
- (void)mouseDown:(NSEvent *)event {
    [self.window makeKeyWindow];
    if (_pickWindow) {
        [self mouseMoved:event];
        if (_target)
            shoot(_content, _display, _target, CGRectZero, _output);
        return;
    }
    _tracking = YES;
    _anchor = [self local:event];
}
- (void)mouseDragged:(NSEvent *)event {
    if (!_tracking)
        return;
    NSPoint p = [self local:event];
    _selection = NSIntersectionRect(
        self.bounds, NSIntegralRect(NSMakeRect(MIN(p.x, _anchor.x), MIN(p.y, _anchor.y),
                                               fabs(p.x - _anchor.x), fabs(p.y - _anchor.y))));
    self.needsDisplay = YES;
}
- (void)mouseUp:(NSEvent *)event {
    if (!_tracking)
        return;
    [self mouseDragged:event];
    _tracking = NO;
    if (_selection.size.width >= 2 && _selection.size.height >= 2)
        shoot(_content, _display, nil, _selection, _output);
}
- (void)drawRect:(NSRect)dirty {
    [[NSColor colorWithWhite:0 alpha:0.30] setFill];
    NSRectFill(self.bounds);
    if (!NSIsEmptyRect(_selection)) {
        [NSColor.clearColor setFill];
        NSRectFillUsingOperation(_selection, NSCompositingOperationCopy);
        [NSColor.whiteColor setStroke];
        NSFrameRectWithWidth(_selection, 1.5);
    }
    NSString *hint = _pickWindow
                         ? RKLabel(_zh, @"Click a window   ·   Esc", @"点选窗口   ·   Esc 取消")
                         : RKLabel(_zh, @"Drag to capture   ·   Esc", @"拖动选择区域   ·   Esc 取消");
    if (_tracking)
        hint = [NSString stringWithFormat:@"%.0f × %.0f", _selection.size.width, _selection.size.height];
    NSDictionary *attrs = @{
        NSForegroundColorAttributeName : NSColor.whiteColor,
        NSFontAttributeName : [NSFont systemFontOfSize:14 weight:NSFontWeightMedium]
    };
    NSSize s = [hint sizeWithAttributes:attrs];
    NSRect badge = NSMakeRect(NSMidX(self.bounds) - s.width / 2 - 14, 55, s.width + 28, s.height + 14);
    [[NSColor colorWithWhite:.08 alpha:.86] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:badge xRadius:16 yRadius:16] fill];
    [hint drawAtPoint:NSMakePoint(badge.origin.x + 14, badge.origin.y + 7) withAttributes:attrs];
}
@end

// Use Window Server z-order to resolve overlapping shareable windows.
static NSArray<SCWindow *> *frontToBack(SCShareableContent *content) {
    NSMutableDictionary *byID = [NSMutableDictionary dictionary];
    for (SCWindow *window in content.windows)
        byID[@(window.windowID)] = window;
    NSArray *info = CFBridgingRelease(CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    NSMutableArray *ordered = [NSMutableArray array];
    for (NSDictionary *item in info) {
        SCWindow *window = byID[item[(__bridge NSString *)kCGWindowNumber]];
        if (window)
            [ordered addObject:window];
    }
    return ordered.count ? ordered : content.windows;
}

static void presentSelection(SCShareableContent *content, NSPoint pointer, NSString *output, NSInteger mode,
                             BOOL zh) {
    NSMutableArray *windows = [NSMutableArray array];
    NSArray *ordered = mode == 1 ? frontToBack(content) : nil;
    for (NSScreen *screen in NSScreen.screens) {
        CGDirectDisplayID number = [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        for (SCDisplay *display in content.displays) {
            if (display.displayID != number)
                continue;
            if (mode == 2) {
                if (NSPointInRect(pointer, screen.frame)) {
                    shoot(content, display, nil, CGRectZero, output);
                    return;
                }
                continue;
            }
            RKSelectionPanel *panel = [[RKSelectionPanel alloc] initWithContentRect:screen.frame];
            panel.level = NSStatusWindowLevel + 1;
            panel.opaque = NO;
            panel.backgroundColor = NSColor.clearColor;
            panel.hidesOnDeactivate = NO;
            panel.acceptsMouseMovedEvents = YES;
            panel.collectionBehavior =
                NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
            RKSelectionView *v = [[RKSelectionView alloc] initWithFrame:panel.contentView.bounds];
            v.zh = zh;
            v.output = output;
            v.content = content;
            v.windows = ordered;
            v.display = display;
            v.pickWindow = mode == 1;
            panel.contentView = v;
            [panel makeFirstResponder:v];
            [panel orderFrontRegardless];
            if (NSPointInRect(pointer, screen.frame))
                [panel makeKeyWindow];
            [windows addObject:panel];
        }
    }
    panels = windows;
    if (!panels.count)
        finishCapture(@"captureError", nil);
}

BOOL rk_screen_access(void) { return CGPreflightScreenCaptureAccess(); }
BOOL rk_capture(NSInteger mode, NSString *output, BOOL zh) {
    if (capturing || !output.length)
        return NO;
    capturing = YES;
    if (!rk_screen_access() && !CGRequestScreenCaptureAccess()) {
        finishCapture(@"permission", nil);
        return YES;
    }
    NSPoint pointer = NSEvent.mouseLocation;
    [SCShareableContent
        getShareableContentExcludingDesktopWindows:YES
                               onScreenWindowsOnly:YES
                                 completionHandler:^(SCShareableContent *content, NSError *error) {
                                   dispatch_async(dispatch_get_main_queue(), ^{
                                     if (error || !content) {
                                         finishCapture(@"captureError", nil);
                                         return;
                                     }
                                     presentSelection(content, pointer, output, mode, zh);
                                   });
                                 }];
    return YES;
}
