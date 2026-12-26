// Generated labels and repository fixtures only. Never read the general pasteboard.
#import "../native/ocr.m"
extern NSString *rk_next_event(void);
static double now(void) { return NSProcessInfo.processInfo.systemUptime; }
static NSString *waitForResult(void) {
    double end = now() + 120;
    for (;;) {
        NSString *message = rk_next_event();
        if (message)
            return message;
        NSCAssert(now() < end, @"OCR timed out");
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.001]];
    }
}
static NSData *sample(NSString *text, BOOL edge) {
    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                       pixelsWide:2000
                                                                       pixelsHigh:1400
                                                                    bitsPerSample:8
                                                                  samplesPerPixel:4
                                                                         hasAlpha:YES
                                                                         isPlanar:NO
                                                                   colorSpaceName:NSDeviceRGBColorSpace
                                                                      bytesPerRow:0
                                                                     bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    [NSColor.whiteColor setFill];
    NSRectFill(NSMakeRect(0, 0, 2000, 1400));
    [text drawAtPoint:NSMakePoint(280, 1010)
        withAttributes:@{
            NSFontAttributeName : [NSFont systemFontOfSize:46],
            NSForegroundColorAttributeName : NSColor.blackColor
        }];
    if (!text.length) {
        [NSColor.blackColor setFill];
        NSRectFill(NSMakeRect(320, 1020, 12, 12));
    }
    if (edge)
        [@"EDGE 718" drawAtPoint:NSMakePoint(1860, 5)
                  withAttributes:@{
                      NSFontAttributeName : [NSFont systemFontOfSize:24],
                      NSForegroundColorAttributeName : NSColor.blackColor
                  }];
    [NSGraphicsContext restoreGraphicsState];
    return [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}
static NSString *run(NSString *path, BOOL trim, BOOL cache) {
    double start = now();
    rk_recognize_with(path, trim, cache);
    NSString *text = waitForResult();
    NSCAssert([text hasPrefix:@"text\n"], @"OCR error");
    printf("%s %s %.1f ms (%lu characters)\n", path.lastPathComponent.UTF8String,
           trim ? (cache ? "optimized" : "trim") : "full", (now() - start) * 1000,
           (unsigned long)text.length - 5);
    fflush(stdout);
    return text;
}
int main(int argc, const char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        double start = now();
        rk_prewarm_ocr();
        rk_prewarm_ocr();
        printf("Prewarm call %.2f ms\n", 1000 * (now() - start));
        __block BOOL ready = NO;
        dispatch_async(worker(), ^{
          dispatch_async(dispatch_get_main_queue(), ^{
            ready = YES;
          });
        });
        while (!ready && now() - start < 120)
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        NSCAssert(ready && !rk_next_event() && rk_ocr_stage() == RKIdle, @"warm-up must remain silent");
        printf("Background preparation %.1f ms\n", 1000 * (now() - start));
        for (int i = 2; i < argc; i++) {
            NSString *path = @(argv[i]);
            NSString *first = run(path, YES, YES);
            NSCAssert([first isEqual:run(path, YES, YES)], @"cache mismatch");
            NSCAssert([first isEqual:run(path, NO, NO)], @"fixture text changed");
        }
        static uint32_t pixels[1000 * 600] = {0};
        pixels[5 * 1000 + 998] = 1;
        pixels[220 * 1000 + 600] = 2;
        CGRect rect = contentBounds(pixels, 1000, 600);
        NSCAssert(CGRectContainsPoint(rect, CGPointMake(998, 5)) &&
                      CGRectContainsPoint(rect, CGPointMake(600, 220)),
                  @"lost edge pixels");
        NSString *path = [@(argv[1]) stringByAppendingPathComponent:@"margin.png"];
        NSData *label = sample(@"Droply 123 文字识别", NO);
        BOOL trimmed;
        CGImageRef crop = preparedImage(label, &trimmed);
        NSCAssert(trimmed && crop && CGImageGetWidth(crop) < 1000 && CGImageGetHeight(crop) < 700,
                  @"margin trim");
        printf("Trimmed 2000x1400 to %zux%zu\n", CGImageGetWidth(crop), CGImageGetHeight(crop));
        CGImageRelease(crop);
        [label writeToFile:path atomically:YES];
        NSString *full = run(path, NO, NO);
        NSString *first = run(path, YES, YES);
        NSCAssert([first isEqual:full] && [first containsString:@"123"] && [first containsString:@"文字"],
                  @"bad crop %@ / %@", first, full);
        NSArray *key = @[ imageKey(label), @YES ];
        NSCAssert([[results objectForKey:key] isEqual:[first substringFromIndex:5]], @"missing cache");
        NSCAssert([first isEqual:run(path, YES, YES)], @"cache hit");
        [sample(@"Changed 456", YES) writeToFile:path atomically:YES];
        NSString *changed = run(path, YES, YES);
        NSCAssert([changed containsString:@"456"] && [changed containsString:@"718"],
                  @"missing edge text or stale cache %@", changed);
        rk_clear_ocr_cache();
        NSCAssert(!results, @"clear failed");
        rk_recognize_with(path, YES, YES);
        rk_clear_ocr_cache();
        [NSFileManager.defaultManager removeItemAtPath:path error:nil];
        NSCAssert([waitForResult() isEqual:changed] && !results, @"pending read/clear");
        rk_recognize_with(path, YES, YES);
        NSCAssert([waitForResult() hasPrefix:@"visionError\n"], @"missing file");
        [sample(@"", NO) writeToFile:path atomically:YES];
        rk_recognize_with(path, YES, YES);
        BOOL retried = NO;
        double deadline = now() + 120;
        NSString *empty = nil;
        while (!(empty = rk_next_event()) && now() < deadline) {
            retried |= rk_ocr_stage() == RKRetrying;
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.001]];
        }
        NSCAssert(retried && [empty isEqual:@"text\n"], @"expected a full-frame retry for empty crop");
        [@"invalid" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        rk_recognize_with(path, YES, YES);
        NSCAssert([waitForResult() hasPrefix:@"visionError\n"], @"invalid file");
        puts("OCR warm-up, cache, invalidation, edge text, deletion and errors passed");
    }
}
