// A retained window per canvas. Desktop coordinates are in points, with Y
// increasing down from the top of the primary screen, even on other displays.
#import <AppKit/AppKit.h>

@interface RKStageWindow : NSWindow <NSWindowDelegate>
@property BOOL closed;
@end
@implementation RKStageWindow
- (void)windowWillClose:(NSNotification *)notification {
    self.closed = YES;
}
- (BOOL)canBecomeKeyWindow {
    return !self.ignoresMouseEvents;
}
@end

static NSRect flip(NSRect rect) {
    rect.origin.y = NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(rect);
    return rect;
}
NSRect rk_visible_area(void) { return flip(NSScreen.mainScreen.visibleFrame); }
NSRect rk_visible_area_at(NSPoint point) {
    for (NSScreen *screen in NSScreen.screens) {
        if (NSPointInRect(point, flip(screen.frame)))
            return flip(screen.visibleFrame);
    }
    return rk_visible_area();
}
NSRect rk_window_bounds(NSWindow *window) {
    return flip([window convertRectToScreen:window.contentView.bounds]);
}
void rk_place_window(NSWindow *window, NSRect bounds) {
    [window setFrame:[window frameRectForContentRect:flip(bounds)] display:NO];
}
BOOL rk_closed(RKStageWindow *window) { return window.closed; }
void *rk_make_window(NSView *view, NSString *title, NSRect bounds, BOOL overlay) {
    NSWindowStyleMask mask = overlay ? NSWindowStyleMaskBorderless
                                     : NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                           NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
    RKStageWindow *window = [[RKStageWindow alloc] initWithContentRect:flip(bounds)
                                                             styleMask:mask
                                                               backing:NSBackingStoreBuffered
                                                                 defer:NO];
    if (!window)
        return NULL;
    window.releasedWhenClosed = NO;
    window.delegate = window;
    window.tabbingMode = NSWindowTabbingModeDisallowed;
    window.animationBehavior = NSWindowAnimationBehaviorNone;
    window.collectionBehavior = NSWindowCollectionBehaviorFullScreenNone;
    window.contentView = view;
    window.title = title;
    if (overlay) {
        window.opaque = NO;
        window.backgroundColor = NSColor.clearColor;
        window.ignoresMouseEvents = YES;
        window.hasShadow = NO;
        window.hidesOnDeactivate = YES;
        window.level = NSFloatingWindowLevel;
        window.excludedFromWindowsMenu = YES;
    } else {
        window.acceptsMouseMovedEvents = YES;
        [window standardWindowButton:NSWindowZoomButton].enabled = NO;
        [window makeFirstResponder:view];
    }
    return (__bridge_retained void *)window;
}
void rk_free_window(void *ptr) {
    RKStageWindow *window = CFBridgingRelease(ptr);
    window.delegate = nil;
    if (!window.closed)
        [window close];
}
