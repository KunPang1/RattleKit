// A retained window per canvas. Desktop coordinates are in points, with Y
// increasing down from the top of the primary screen, even on other displays.
#import <AppKit/AppKit.h>

@interface RKStageWindow : NSWindow <NSWindowDelegate>
@property BOOL closed;
@property BOOL hideOnClose;
@property BOOL dismissed;
@end
@implementation RKStageWindow
- (BOOL)windowShouldClose:(NSWindow *)window {
    if (!self.hideOnClose)
        return YES;
    [self orderOut:nil];
    self.dismissed = YES;
    return NO;
}
- (void)windowWillClose:(NSNotification *)notification {
    self.closed = YES;
}
- (BOOL)canBecomeKeyWindow {
    return !self.ignoresMouseEvents;
}
@end

// Nonactivating overlays let a companion respond without taking keyboard
// focus away from the user's editor. Ordinary windows remain NSWindows.
@interface RKFloatingCanvas : NSPanel <NSWindowDelegate>
@property BOOL closed;
@end
@implementation RKFloatingCanvas
- (BOOL)canBecomeKeyWindow {
    return NO;
}
- (void)windowWillClose:(NSNotification *)notification {
    self.closed = YES;
}
@end

void rk_hide_on_close(RKStageWindow *window, BOOL enabled) { window.hideOnClose = enabled; }
BOOL rk_dismissed(RKStageWindow *window) {
    if (!window.dismissed)
        return NO;
    window.dismissed = NO;
    return YES;
}
void rk_overlay_spaces(NSWindow *window, BOOL all) {
    window.collectionBehavior =
        all ? (NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
               NSWindowCollectionBehaviorIgnoresCycle)
            : NSWindowCollectionBehaviorFullScreenNone;
}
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
    NSWindowStyleMask mask = overlay ? (NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                     : NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                           NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
    Class cls = overlay ? RKFloatingCanvas.class : RKStageWindow.class;
    NSWindow<NSWindowDelegate> *window = [[cls alloc] initWithContentRect:flip(bounds)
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

// Keep a non-interactive scene below floating panels but above normal
// application windows. It does not become key when the host deactivates.
void rk_backdrop(NSWindow *window, BOOL enabled) {
    window.ignoresMouseEvents = YES;
    window.hidesOnDeactivate = !enabled;
    window.level = enabled ? NSFloatingWindowLevel - 1 : NSFloatingWindowLevel;
}

// Same desktop coordinates as rk_window_bounds. No event tap or capture.
NSPoint rk_pointer_position(void) {
    return flip((NSRect){NSEvent.mouseLocation, NSZeroSize}).origin;
}
// Window Server reports global top-left coordinates. Only return geometry
// for the front application's first substantial, normal-level window.
BOOL rk_front_frame(NSRect *result) {
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!front || front.processIdentifier == NSRunningApplication.currentApplication.processIdentifier)
        return NO;
    NSArray *list = CFBridgingRelease(CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    for (NSDictionary *info in list) {
        if ([info[(id)kCGWindowOwnerPID] intValue] != front.processIdentifier ||
            [info[(id)kCGWindowLayer] intValue] != 0 || [info[(id)kCGWindowAlpha] doubleValue] <= 0)
            continue;
        CGRect frame;
        if (CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)info[(id)kCGWindowBounds], &frame)
            && frame.size.width >= 100 && frame.size.height >= 60) {
            *result = frame;
            return YES;
        }
    }
    return NO;
}
