#import "services.h"

@interface RKPin : NSPanel
@property NSInteger identifierNumber;
@property NSImage *picture;
@property NSString *note;
@property BOOL chinese;
@end
static NSMutableArray<RKPin *> *pins;
static NSInteger nextID;
@interface RKPinView : NSView <NSDraggingSource>
@property NSVisualEffectView *tools;
@property NSPoint down;
@property NSTrackingArea *tracking;
@property NSSlider *opacity;
@end
@implementation RKPin
- (void)close {
    [super close];
    [pins removeObject:self];
}
@end

@implementation RKPinView
- (BOOL)isFlipped {
    return YES;
}
- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}
- (RKPin *)pin {
    return (RKPin *)self.window;
}
- (void)drawRect:(NSRect)dirty {
    RKPin *pin = self.pin;
    if (pin.picture) {
        NSSize size = pin.picture.size;
        CGFloat fit = MIN(NSWidth(self.bounds) / size.width, NSHeight(self.bounds) / size.height);
        NSRect area = NSMakeRect((NSWidth(self.bounds) - size.width * fit) / 2,
                                 (NSHeight(self.bounds) - size.height * fit) / 2, size.width * fit,
                                 size.height * fit);
        [pin.picture drawInRect:area
                       fromRect:NSZeroRect
                      operation:NSCompositingOperationSourceOver
                       fraction:1
                 respectFlipped:YES
                          hints:nil];
    } else {
        [[NSColor colorWithSRGBRed:1 green:.94 blue:.69 alpha:1] setFill];
        NSRectFill(self.bounds);
        [pin.note drawInRect:NSInsetRect(self.bounds, 16, 16)
              withAttributes:@{
                  NSFontAttributeName : [NSFont systemFontOfSize:MAX(12, self.bounds.size.width / 20)],
                  NSForegroundColorAttributeName : [NSColor colorWithWhite:.12 alpha:1]
              }];
    }
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_tracking)
        [self removeTrackingArea:_tracking];
    _tracking = [[NSTrackingArea alloc]
        initWithRect:NSZeroRect
             options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect
               owner:self
            userInfo:nil];
    [self addTrackingArea:_tracking];
}
- (void)mouseEntered:(NSEvent *)e {
    _tools.hidden = NO;
}
- (void)mouseExited:(NSEvent *)e {
    _tools.hidden = YES;
}
- (void)mouseDown:(NSEvent *)e {
    _down = e.locationInWindow;
}
- (void)mouseDragged:(NSEvent *)e {
    if (e.modifierFlags & NSEventModifierFlagOption) {
        id<NSPasteboardWriting> item = self.pin.picture ?: (id)self.pin.note;
        NSDraggingItem *drag = [[NSDraggingItem alloc] initWithPasteboardWriter:item];
        [drag setDraggingFrame:NSMakeRect(_down.x - 35, _down.y - 25, 70, 50)
                      contents:self.pin.picture
                                   ?: [NSImage imageWithSystemSymbolName:@"text.alignleft"
                                                accessibilityDescription:nil]];
        [self beginDraggingSessionWithItems:@[ drag ] event:e source:self];
    } else {
        NSPoint p = NSEvent.mouseLocation;
        [self.window setFrameOrigin:NSMakePoint(p.x - _down.x, p.y - _down.y)];
    }
}
- (NSDragOperation)draggingSession:(NSDraggingSession *)s
    sourceOperationMaskForDraggingContext:(NSDraggingContext)c {
    return NSDragOperationCopy;
}
- (void)zoomBy:(CGFloat)factor {
    NSRect r = self.window.frame;
    NSSize display = self.window.screen.visibleFrame.size;
    CGFloat maxWidth = MIN(display.width, display.height * r.size.width / r.size.height);
    CGFloat w = MAX(210, MIN(r.size.width * factor, MAX(210, maxWidth)));
    CGFloat h = r.size.height * w / r.size.width;
    if (h < 52)
        return;
    [self.window setFrame:NSMakeRect(NSMidX(r) - w / 2, NSMidY(r) - h / 2, w, h) display:YES];
}
- (void)magnifyWithEvent:(NSEvent *)e {
    [self zoomBy:1 + e.magnification];
}
- (void)scrollWheel:(NSEvent *)e {
    if (e.modifierFlags & NSEventModifierFlagCommand)
        [self zoomBy:1 + e.scrollingDeltaY * .015];
    else {
        _opacity.doubleValue = MAX(.16, MIN(1, self.window.alphaValue + e.scrollingDeltaY * .012));
        [self changeOpacity:_opacity];
    }
}
- (void)changeOpacity:(NSSlider *)s {
    self.window.alphaValue = s.doubleValue;
}
- (void)tool:(NSButton *)b {
    switch (b.tag) {
    case 0:
        [self.pin close];
        break;
    case 1:
        [self zoomBy:.85];
        break;
    case 2:
        [self zoomBy:1.18];
        break;
    case 3:
        [NSPasteboard.generalPasteboard clearContents];
        [NSPasteboard.generalPasteboard writeObjects:@[ self.pin.picture ?: (id)self.pin.note ]];
        RKPost(@"copied", nil);
        break;
    case 4:
        _tools.hidden = YES;
        self.window.ignoresMouseEvents = YES;
        RKPost(@"locked", nil);
        break;
    }
}
- (void)installTools {
    BOOL zh = self.pin.chinese;
    _tools = [[NSVisualEffectView alloc]
        initWithFrame:NSMakeRect((self.bounds.size.width - 202) / 2, 6, 202, 32)];
    _tools.material = NSVisualEffectMaterialHUDWindow;
    _tools.state = NSVisualEffectStateActive;
    _tools.autoresizingMask = NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin;
    _tools.wantsLayer = YES;
    _tools.layer.cornerRadius = 16;
    _tools.layer.masksToBounds = YES;
    _tools.hidden = YES;
    NSArray *labels =
        zh ? @[ @"关闭", @"缩小", @"放大", @"复制", @"鼠标穿透 · 从菜单栏恢复" ]
           : @[ @"Close", @"Zoom out", @"Zoom in", @"Copy", @"Click through · Restore from menu bar" ];
    NSArray *icons = @[ @"xmark", @"minus", @"plus", @"doc.on.doc", @"cursorarrow.slash" ];
    for (NSInteger i = 0; i < 5; i++) {
        NSImage *icon = [NSImage imageWithSystemSymbolName:icons[i] accessibilityDescription:labels[i]];
        NSButton *b = [NSButton buttonWithImage:icon ?: [NSImage imageNamed:NSImageNameActionTemplate]
                                         target:self
                                         action:@selector(tool:)];
        b.bordered = NO;
        b.tag = i;
        b.toolTip = labels[i];
        b.frame = NSMakeRect(5 + 25 * i, 3, 25, 26);
        [_tools addSubview:b];
    }
    _opacity = [NSSlider sliderWithValue:1
                                minValue:.16
                                maxValue:1
                                  target:self
                                  action:@selector(changeOpacity:)];
    _opacity.frame = NSMakeRect(134, 6, 60, 20);
    _opacity.toolTip = RKLabel(zh, @"Opacity", @"透明度");
    [_tools addSubview:_opacity];
    [self addSubview:_tools];
}
@end

NSInteger rk_pin(NSString *content, BOOL text, BOOL zh) {
    if (!content.length)
        return 0;
    NSImage *image = text ? nil : [[NSImage alloc] initWithContentsOfFile:content];
    if (!text && (!image.valid || image.size.width <= 0 || image.size.height <= 0))
        return 0;
    if (!pins)
        pins = [NSMutableArray array];
    NSRect screen = NSScreen.mainScreen.visibleFrame;
    CGFloat w = 320, h = 212;
    if (image) {
        CGFloat ratio = image.size.height / image.size.width;
        w = MAX(210, MIN(500, MIN(image.size.width, screen.size.height * .75 / ratio)));
        h = MIN(screen.size.height * .85, MAX(56, w * ratio));
    } else {
        NSRect box = [content boundingRectWithSize:NSMakeSize(w - 32, CGFLOAT_MAX)
                                           options:NSStringDrawingUsesLineFragmentOrigin
                                        attributes:@{NSFontAttributeName : [NSFont systemFontOfSize:16]}];
        h = MIN(screen.size.height * .8, MAX(104, ceil(box.size.height) + 40));
    }
    CGFloat shift = 22 * (pins.count % 7);
    NSRect frame = NSMakeRect(NSMidX(screen) - w / 2 + shift, NSMidY(screen) - h / 2 - shift, w, h);
    RKPin *pin =
        [[RKPin alloc] initWithContentRect:frame
                                 styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                   backing:NSBackingStoreBuffered
                                     defer:NO];
    pin.releasedWhenClosed = NO;
    pin.identifierNumber = ++nextID;
    pin.note = text ? content : nil;
    pin.picture = image;
    pin.chinese = zh;
    pin.level = NSFloatingWindowLevel;
    pin.hidesOnDeactivate = NO;
    pin.hasShadow = YES;
    pin.opaque = NO;
    pin.backgroundColor = NSColor.clearColor;
    pin.collectionBehavior =
        NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    RKPinView *view = [[RKPinView alloc] initWithFrame:pin.contentView.bounds];
    view.wantsLayer = YES;
    view.layer.cornerRadius = 12;
    view.layer.masksToBounds = YES;
    pin.contentView = view;
    [view installTools];
    [pins addObject:pin];
    [pin orderFrontRegardless];
    return pin.identifierNumber;
}
NSInteger rk_pins(NSInteger operation, NSInteger identifier, double value) {
    for (RKPin *pin in [pins copy]) {
        if (identifier != 0 && identifier != pin.identifierNumber)
            continue;
        if (operation == 1) {
            pin.ignoresMouseEvents = NO;
            [pin orderFrontRegardless];
        }
        if (operation == 2)
            [pin close];
        if (operation == 3)
            pin.alphaValue = MAX(.16, MIN(1, value));
        if (operation == 4)
            pin.ignoresMouseEvents = YES;
    }
    return pins.count;
}
