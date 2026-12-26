// Run against synthetic, local images only. No live desktop capture.
#import "../native/markup.m"
#import "../native/capture.m"
#import "../native/pins.m"
extern NSString *rk_next_event(void);
extern void rk_toast(NSString *);
extern NSString *rk_excluded_source(NSPasteboard *, NSString *);
static RKMark *mark(RKTool tool) {
    RKMark *m = [RKMark new];
    m.tool = tool;
    m.color = NSColor.redColor;
    m.start = NSMakePoint(20, 30);
    m.end = NSMakePoint(120, 90);
    m.text = @"Sample";
    m.points = [@[ [NSValue valueWithPoint:NSMakePoint(35, 18)] ] mutableCopy];
    return m;
}
// Optional end-to-end screenshot. Target only this test process's own
// fixture window, never the display or a window owned by another process.
static void checkPinCapture(RKPin *pin, NSString *path) {
    CGWindowID expected = (CGWindowID)pin.windowNumber;
    [pin displayIfNeeded];
    [NSApp updateWindows];
    [SCShareableContent getCurrentProcessShareableContentWithCompletionHandler:^(
                            SCShareableContent *content, NSError *error) {
      dispatch_async(dispatch_get_main_queue(), ^{
        for (SCWindow *w in content.windows) {
            if (w.windowID == expected && pin.isVisible && pin.windowNumber == expected) {
                shoot(content, nil, w, CGRectZero, path);
                return;
            }
        }
        RKPost(@"unavailable", nil);
      });
    }];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:12];
    while (deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.04]];
        NSString *event = rk_next_event();
        if (!event)
            continue;
        NSCAssert([event hasPrefix:@"capture\n"] && sourceImage(path).size.width >= pin.frame.size.width &&
                      sourceImage(path).size.height >= pin.frame.size.height,
                  @"Own window capture failed: %@", event);
        puts("ScreenCaptureKit captured the test pin and exported a readable PNG");
        return;
    }
    NSCAssert(NO, @"Own window capture timed out");
}
int main(int argc, const char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *input = [NSString stringWithUTF8String:argv[1]],
                 *output = [NSString stringWithUTF8String:argv[2]];
        NSData *before = [NSData dataWithContentsOfFile:input];
        NSCAssert(rk_annotate(input, output, NO), @"open editor");
        RKMarkup *canvas = (RKMarkup *)editor.delegate;
        NSCAssert(canvas.source.size.width > 120, @"image source");
        for (int i = 0; i <= RKCrop; i++) {
            canvas.pending = mark(i);
            [canvas commitMark];
        }
        [canvas undo:nil];
        NSCAssert(canvas.marks.count == 5 && NSEqualRects(canvas.crop, canvas.imageRect), @"undo");
        [canvas redo:nil];
        NSCAssert(canvas.crop.size.width == 100 && canvas.pixelated, @"redo");
        [canvas done:nil];
        NSString *event = rk_next_event();
        NSCAssert([event hasPrefix:@"edited\n"] && !editor, @"editor completion");
        NSImage *result = sourceImage(output);
        NSCAssert(result.size.width == 100 && result.size.height == 60, @"crop pixel size");
        NSCAssert([before isEqual:[NSData dataWithContentsOfFile:input]], @"modified input");
        NSCAssert(rk_annotate(input, output, YES), @"reopen");
        [editor close];
        NSCAssert([rk_next_event() hasPrefix:@"editorClosed\n"], @"cancel");
        NSCAssert(rk_pin(input, NO, NO) > 0, @"pin");
        RKPin *pin = pins.lastObject;
        if (argc == 4)
            checkPinCapture(pin, [NSString stringWithUTF8String:argv[3]]);
        rk_pins(3, 0, .4);
        rk_pins(4, 0, 0);
        NSCAssert(pin.ignoresMouseEvents && fabs(pin.alphaValue - .4) < .01, @"pass-through");
        rk_pins(1, 0, 0);
        NSCAssert(!pin.ignoresMouseEvents, @"unlock");
        rk_pins(2, 0, 0);
        NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
        [board setString:@"org.example.Secret" forType:@"org.nspasteboard.source"];
        NSCAssert(rk_excluded_source(board, @"Example.Secret"), @"app exclusion");
        [board clearContents];
        [board setData:NSData.data forType:@"org.nspasteboard.ConcealedType"];
        NSCAssert(rk_excluded_source(board, @""), @"concealed marker");
        [board releaseGlobally];
        RKSelectionView *v = [[RKSelectionView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
        v.anchor = NSMakePoint(100, 100);
        v.tracking = YES;
        NSEvent *move = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged
                                           location:NSMakePoint(25, 15)
                                      modifierFlags:0
                                          timestamp:0
                                       windowNumber:0
                                            context:nil
                                        eventNumber:1
                                         clickCount:1
                                           pressure:1];
        [v mouseDragged:move];
        NSCAssert(v.selection.size.width == 75 && v.selection.size.height == 85, @"area selection");
        RKSelectionPanel *selector = [[RKSelectionPanel alloc] initWithContentRect:v.frame];
        selector.contentView = v;
        NSCAssert((selector.styleMask & NSWindowStyleMaskNonactivatingPanel) && selector.canBecomeKeyWindow,
                  @"selector must accept keys without activating the host app");
        [selector sendEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown
                                                   location:NSZeroPoint
                                              modifierFlags:0
                                                  timestamp:0
                                               windowNumber:selector.windowNumber
                                                    context:nil
                                                 characters:@"\e"
                                charactersIgnoringModifiers:@"\e"
                                                  isARepeat:NO
                                                    keyCode:53]];
        NSCAssert([rk_next_event() hasPrefix:@"cancel\n"], @"capture cancellation");
        NSWindow *key = NSApp.keyWindow;
        rk_toast(@"Test");
        NSPanel *hud = nil;
        for (NSWindow *window in NSApp.windows) {
            if (window.isVisible && window.ignoresMouseEvents && window.level == NSStatusWindowLevel &&
                [window isKindOfClass:NSPanel.class])
                hud = (NSPanel *)window;
        }
        NSCAssert(hud && NSApp.keyWindow == key && !hud.isKeyWindow, @"non-activating feedback");
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.6]];
        NSCAssert(!hud.isVisible, @"feedback should disappear automatically");
        puts("Non-activating feedback and automatic dismissal passed");
        puts("Markup tools, crop, undo/redo, window lifecycle, capture selection and exclusion markers "
             "passed");
    }
    return 0;
}
