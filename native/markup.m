#import "services.h"
#import <CoreImage/CoreImage.h>

// Keep strokes in source pixel coordinates. Resize only the viewport.
typedef NS_ENUM(NSInteger, RKTool) { RKArrow, RKBox, RKPen, RKText, RKMosaic, RKCrop };
@interface RKMark : NSObject
@property RKTool tool;
@property NSPoint start, end;
@property NSMutableArray<NSValue *> *points;
@property NSColor *color;
@property NSString *text;
@end
@implementation RKMark
- (NSRect)bounds {
    return NSMakeRect(MIN(_start.x, _end.x), MIN(_start.y, _end.y), fabs(_end.x - _start.x),
                      fabs(_end.y - _start.y));
}
- (void)draw:(CGFloat)unit mosaic:(NSImage *)mosaic {
    [_color set];
    NSRect r = self.bounds;
    if (_tool == RKText) {
        [_text drawAtPoint:_start
            withAttributes:@{
                NSForegroundColorAttributeName : _color,
                NSFontAttributeName : [NSFont boldSystemFontOfSize:unit * 22]
            }];
    } else if (_tool == RKMosaic) {
        [NSGraphicsContext saveGraphicsState];
        NSRectClip(r);
        [mosaic drawInRect:NSMakeRect(0, 0, mosaic.size.width, mosaic.size.height)
                  fromRect:NSZeroRect
                 operation:NSCompositingOperationCopy
                  fraction:1
            respectFlipped:YES
                     hints:nil];
        [NSGraphicsContext restoreGraphicsState];
    } else if (_tool != RKCrop) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        p.lineWidth = unit * 3;
        p.lineJoinStyle = NSLineJoinStyleRound;
        p.lineCapStyle = NSLineCapStyleRound;
        if (_tool == RKBox)
            [p appendBezierPathWithRect:r];
        else {
            [p moveToPoint:_start];
            if (_tool == RKPen)
                for (NSValue *v in _points)
                    [p lineToPoint:v.pointValue];
            [p lineToPoint:_end];
            if (_tool == RKArrow) {
                CGFloat angle = atan2(_end.y - _start.y, _end.x - _start.x);
                for (int i = -1; i <= 1; i += 2) {
                    [p moveToPoint:_end];
                    [p lineToPoint:NSMakePoint(_end.x - 15 * unit * cos(angle + i * .48),
                                               _end.y - 15 * unit * sin(angle + i * .48))];
                }
            }
        }
        [p stroke];
    }
}
@end

@interface RKMarkup : NSView <NSWindowDelegate>
@property NSImage *source, *mosaic;
@property NSColor *ink;
@property NSMutableArray<RKMark *> *marks, *redo;
@property RKMark *pending;
@property RKTool tool;
@property BOOL zh, completed;
@property NSString *output;
@end
static NSPanel *editor;

static NSImage *sourceImage(NSString *path) {
    CGImageSourceRef src =
        CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (!src)
        return nil;
    NSDictionary *meta = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, 0, NULL));
    CGFloat w = [meta[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue];
    CGFloat h = [meta[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue];
    CGImageRef image = NULL;
    if (w > 0 && h > 0 && w * h <= 48000000) {
        NSDictionary *options = @{
            (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
            (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform : @YES,
            (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize : @(MAX(w, h))
        };
        image = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)options);
    }
    CFRelease(src);
    if (!image)
        return nil;
    NSImage *result =
        [[NSImage alloc] initWithCGImage:image
                                    size:NSMakeSize(CGImageGetWidth(image), CGImageGetHeight(image))];
    CGImageRelease(image);
    return result;
}
@implementation RKMarkup
- (BOOL)isFlipped {
    return YES;
}
- (BOOL)acceptsFirstResponder {
    return YES;
}
- (NSRect)imageRect {
    return NSMakeRect(0, 0, _source.size.width, _source.size.height);
}
- (CGFloat)scale {
    return MIN(self.bounds.size.width / _source.size.width, self.bounds.size.height / _source.size.height);
}
- (NSPoint)offset {
    return NSMakePoint((self.bounds.size.width - _source.size.width * self.scale) / 2,
                       (self.bounds.size.height - _source.size.height * self.scale) / 2);
}
- (NSRect)crop {
    for (RKMark *m in _marks.reverseObjectEnumerator)
        if (m.tool == RKCrop)
            return NSIntersectionRect(NSIntegralRect(m.bounds), self.imageRect);
    return self.imageRect;
}
- (NSImage *)pixelated {
    if (!_mosaic) {
        CGImageRef raw = [_source CGImageForProposedRect:NULL context:nil hints:nil];
        CIImage *base = [CIImage imageWithCGImage:raw];
        CIImage *pixelated =
            [base imageByApplyingFilter:@"CIPixellate"
                    withInputParameters:@{kCIInputScaleKey : @(MAX(12, _source.size.width / 65))}];
        CGImageRef cg = [[CIContext contextWithOptions:nil] createCGImage:pixelated fromRect:base.extent];
        if (cg) {
            _mosaic = [[NSImage alloc] initWithCGImage:cg size:_source.size];
            CGImageRelease(cg);
        }
    }
    return _mosaic;
}
- (void)render {
    NSRectClip(self.imageRect);
    [_source drawInRect:self.imageRect
               fromRect:NSZeroRect
              operation:NSCompositingOperationSourceOver
               fraction:1
         respectFlipped:YES
                  hints:nil];
    CGFloat unit = MAX(.8, MAX(_source.size.width, _source.size.height) / 1040);
    for (RKMark *m in _marks)
        [m draw:unit mosaic:m.tool == RKMosaic ? self.pixelated : nil];
    [_pending draw:unit mosaic:_pending.tool == RKMosaic ? self.pixelated : nil];
}
- (void)drawRect:(NSRect)dirty {
    [NSColor.windowBackgroundColor setFill];
    NSRectFill(self.bounds);
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *t = [NSAffineTransform transform];
    [t translateXBy:self.offset.x yBy:self.offset.y];
    [t scaleBy:self.scale];
    [t concat];
    [self render];
    NSRect crop = _pending.tool == RKCrop ? _pending.bounds : self.crop;
    if (!NSEqualRects(crop, self.imageRect)) {
        NSBezierPath *mask = [NSBezierPath bezierPathWithRect:self.imageRect];
        [mask appendBezierPathWithRect:crop];
        mask.windingRule = NSWindingRuleEvenOdd;
        [[NSColor colorWithWhite:0 alpha:.6] setFill];
        [mask fill];
        [NSColor.whiteColor setStroke];
        NSFrameRectWithWidth(crop, 1.5 / self.scale);
    }
    [NSGraphicsContext restoreGraphicsState];
}
- (NSPoint)local:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    return NSMakePoint(MAX(0, MIN(_source.size.width, (p.x - self.offset.x) / self.scale)),
                       MAX(0, MIN(_source.size.height, (p.y - self.offset.y) / self.scale)));
}
- (void)mouseDown:(NSEvent *)e {
    _pending = [RKMark new];
    _pending.color = _ink;
    _pending.tool = _tool;
    _pending.start = _pending.end = [self local:e];
    _pending.points = [NSMutableArray array];
    if (_tool == RKText) {
        NSAlert *a = [NSAlert new];
        a.messageText = RKLabel(_zh, @"Add text", @"添加文字");
        NSTextField *f = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 300, 26)];
        a.accessoryView = f;
        a.window.initialFirstResponder = f;
        [a addButtonWithTitle:RKLabel(_zh, @"Add", @"添加")];
        [a addButtonWithTitle:RKLabel(_zh, @"Cancel", @"取消")];
        if ([a runModal] == NSAlertFirstButtonReturn && f.stringValue.length) {
            _pending.text = f.stringValue;
            [self commitMark];
        }
        _pending = nil;
    }
}
- (void)mouseDragged:(NSEvent *)e {
    _pending.end = [self local:e];
    if (_pending.tool == RKPen)
        [_pending.points addObject:[NSValue valueWithPoint:_pending.end]];
    self.needsDisplay = YES;
}
- (void)mouseUp:(NSEvent *)e {
    if (!_pending)
        return;
    _pending.end = [self local:e];
    if ((_tool == RKCrop || _tool == RKMosaic) &&
        (_pending.bounds.size.width < 2 || _pending.bounds.size.height < 2)) {
        _pending = nil;
        self.needsDisplay = YES;
        return;
    }
    if (_tool == RKMosaic && !self.pixelated) {
        NSBeep();
        _pending = nil;
        return;
    }
    [self commitMark];
}
- (void)commitMark {
    [_marks addObject:_pending];
    _pending = nil;
    [_redo removeAllObjects];
    self.needsDisplay = YES;
}
- (void)choose:(NSSegmentedControl *)c {
    _tool = c.selectedSegment;
}
- (void)color:(NSColorWell *)c {
    _ink = c.color;
}
- (void)undo:(id)sender {
    if (_marks.count) {
        [_redo addObject:_marks.lastObject];
        [_marks removeLastObject];
        self.needsDisplay = YES;
    }
}
- (void)redo:(id)sender {
    if (_redo.count) {
        [_marks addObject:_redo.lastObject];
        [_redo removeLastObject];
        self.needsDisplay = YES;
    }
}
- (BOOL)performKeyEquivalent:(NSEvent *)e {
    if (e.keyCode == 6 && (e.modifierFlags & NSEventModifierFlagCommand)) {
        if (e.modifierFlags & NSEventModifierFlagShift)
            [self redo:nil];
        else
            [self undo:nil];
        return YES;
    }
    return [super performKeyEquivalent:e];
}
- (void)cancelOperation:(id)sender {
    [self.window close];
}
- (void)windowWillClose:(NSNotification *)note {
    if (!_completed)
        RKPost(@"editorClosed", nil);
    [NSColorPanel.sharedColorPanel orderOut:nil];
    editor = nil;
}
- (BOOL)writeImage {
    NSRect crop = self.crop;
    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                       pixelsWide:crop.size.width
                                                                       pixelsHigh:crop.size.height
                                                                    bitsPerSample:8
                                                                  samplesPerPixel:4
                                                                         hasAlpha:YES
                                                                         isPlanar:NO
                                                                   colorSpaceName:NSDeviceRGBColorSpace
                                                                      bytesPerRow:0
                                                                     bitsPerPixel:0];
    if (!bitmap)
        return NO;
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    CGContextRef cg = ctx.CGContext;
    CGContextTranslateCTM(cg, -crop.origin.x, crop.size.height + crop.origin.y);
    CGContextScaleCTM(cg, 1, -1);
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:cg flipped:YES];
    [self render];
    [NSGraphicsContext restoreGraphicsState];
    return RKWriteImage(bitmap.CGImage, _output);
}
- (void)done:(id)sender {
    _completed = YES;
    RKPost([self writeImage] ? @"edited" : @"imageError", _output);
    [self.window close];
}
@end

BOOL rk_annotate(NSString *input, NSString *output, BOOL zh) {
    if (editor) {
        [editor makeKeyAndOrderFront:nil];
        return NO;
    }
    NSImage *image = sourceImage(input);
    if (!image)
        return NO;
    NSRect screen = NSScreen.mainScreen.visibleFrame;
    CGFloat w = MIN(940, screen.size.width * .92), h = MIN(680, screen.size.height * .88);
    editor = [[NSPanel alloc]
        initWithContentRect:NSMakeRect(0, 0, w, h)
                  styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
                    backing:NSBackingStoreBuffered
                      defer:NO];
    editor.title = RKLabel(zh, @"Annotate · Save a copy", @"标注 · 另存副本");
    editor.releasedWhenClosed = NO;
    editor.hidesOnDeactivate = NO;
    editor.level = NSFloatingWindowLevel;
    editor.contentMinSize = NSMakeSize(650, 300);
    RKMarkup *canvas = [[RKMarkup alloc] initWithFrame:NSMakeRect(10, 10, w - 20, h - 64)];
    canvas.source = image;
    canvas.output = output;
    canvas.zh = zh;
    canvas.ink = NSColor.systemRedColor;
    canvas.marks = [NSMutableArray array];
    canvas.redo = [NSMutableArray array];
    canvas.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [editor.contentView addSubview:canvas];
    NSArray *labels = zh ? @[ @"箭头", @"方框", @"画笔", @"文字", @"马赛克", @"裁剪" ]
                         : @[ @"Arrow", @"Box", @"Pen", @"Text", @"Mosaic", @"Crop" ];
    NSSegmentedControl *tools =
        [NSSegmentedControl segmentedControlWithLabels:labels
                                          trackingMode:NSSegmentSwitchTrackingSelectOne
                                                target:canvas
                                                action:@selector(choose:)];
    tools.selectedSegment = 0;
    NSColorWell *well = [[NSColorWell alloc] initWithFrame:NSMakeRect(0, 0, 40, 26)];
    well.color = canvas.ink;
    well.target = canvas;
    well.action = @selector(color:);
    NSButton *undo = [NSButton buttonWithTitle:@"↶" target:canvas action:@selector(undo:)];
    NSButton *redo = [NSButton buttonWithTitle:@"↷" target:canvas action:@selector(redo:)];
    undo.toolTip = RKLabel(zh, @"Undo", @"撤销");
    redo.toolTip = RKLabel(zh, @"Redo", @"重做");
    NSButton *done = [NSButton buttonWithTitle:RKLabel(zh, @"Done", @"完成")
                                        target:canvas
                                        action:@selector(done:)];
    done.keyEquivalent = @"\r";
    NSStackView *bar = [NSStackView stackViewWithViews:@[ tools, well, undo, redo, done ]];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [editor.contentView addSubview:bar];
    [NSLayoutConstraint activateConstraints:@[
        [bar.centerXAnchor constraintEqualToAnchor:editor.contentView.centerXAnchor],
        [bar.topAnchor constraintEqualToAnchor:editor.contentView.topAnchor constant:12]
    ]];
    editor.delegate = canvas;
    [editor center];
    [NSApp activate];
    [editor makeKeyAndOrderFront:nil];
    [editor makeFirstResponder:canvas];
    return YES;
}
