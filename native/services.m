#import "services.h"
#import <Vision/Vision.h>
#import <CoreML/CoreML.h>
#import <ImageIO/ImageIO.h>

NSString *rk_application_support(NSString *component) {
    if (!component.length || [component containsString:@"/"] || [component hasPrefix:@"."])
        return nil;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *dir = [fm URLForDirectory:NSApplicationSupportDirectory
                            inDomain:NSUserDomainMask
                   appropriateForURL:nil
                              create:YES
                               error:nil];
    dir = [dir URLByAppendingPathComponent:component isDirectory:YES];
    if (!dir || ![fm createDirectoryAtURL:dir
                    withIntermediateDirectories:YES
                                     attributes:@{
                                         NSFilePosixPermissions : @0700
                                     }
                                          error:nil])
        return nil;
    [dir setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    return dir.path;
}

static NSMutableArray<NSString *> *events;
void RKPost(NSString *kind, NSString *value) {
    NSCAssert(NSThread.isMainThread, @"Expected the main thread");
    if (!events)
        events = [NSMutableArray array];
    [events addObject:[NSString stringWithFormat:@"%@\n%@", kind, value ?: @""]];
}
NSString *rk_next_event(void) {
    NSString *value = events.firstObject;
    if (value)
        [events removeObjectAtIndex:0];
    return value;
}
// One short-lived, click-through status message on the pointer's screen.
static NSPanel *toast;
void rk_toast(NSString *message) {
    [toast orderOut:nil];
    toast = nil;
    if (!message.length)
        return;
    NSScreen *screen = NSScreen.mainScreen;
    for (NSScreen *candidate in NSScreen.screens)
        if (NSPointInRect(NSEvent.mouseLocation, candidate.frame))
            screen = candidate;
    if (!screen)
        return;
    NSRect area = screen.visibleFrame;
    NSTextField *label = [NSTextField labelWithString:message];
    label.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.alignment = NSTextAlignmentCenter;
    [label sizeToFit];
    CGFloat width = MIN(NSWidth(area) - 24, NSWidth(label.frame) + 36);
    NSRect frame = NSMakeRect(round(NSMidX(area) - width / 2), NSMinY(area) + 42, width, 38);
    NSPanel *panel = [[NSPanel alloc]
        initWithContentRect:frame
                  styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                    backing:NSBackingStoreBuffered
                      defer:NO];
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.hidesOnDeactivate = NO;
    panel.ignoresMouseEvents = YES;
    panel.level = NSStatusWindowLevel;
    panel.collectionBehavior =
        NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    NSVisualEffectView *background = [[NSVisualEffectView alloc] initWithFrame:panel.contentView.bounds];
    background.material = NSVisualEffectMaterialHUDWindow;
    background.state = NSVisualEffectStateActive;
    background.wantsLayer = YES;
    background.layer.cornerRadius = 19;
    background.layer.masksToBounds = YES;
    label.frame =
        NSMakeRect(12, round((38 - NSHeight(label.frame)) / 2), width - 24, NSHeight(label.frame));
    [background addSubview:label];
    panel.contentView = background;
    toast = panel;
    [panel orderFrontRegardless];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1300 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
      if (toast == panel) {
          [panel orderOut:nil];
          toast = nil;
      }
    });
}
BOOL RKWriteImage(CGImageRef image, NSString *path) {
    if (!image || !path.length)
        return NO;
    NSMutableData *png = [NSMutableData data];
    CGImageDestinationRef dest =
        CGImageDestinationCreateWithData((__bridge CFMutableDataRef)png, CFSTR("public.png"), 1, NULL);
    if (!dest)
        return NO;
    CGImageDestinationAddImage(dest, image, NULL);
    BOOL ok = CGImageDestinationFinalize(dest);
    CFRelease(dest);
    return ok && [png writeToFile:path options:NSDataWritingWithoutOverwriting error:nil];
}
void rk_recognize(NSString *path) {
    // Keep a stable input even when the user pages away from a cached preview.
    NSData *image = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    if (!image.length) {
        RKPost(@"visionError", nil);
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      @autoreleasepool {
          VNRecognizeTextRequest *request = [VNRecognizeTextRequest new];
          request.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
          request.recognitionLanguages = @[ @"zh-Hans", @"en-US" ];
          request.usesLanguageCorrection = YES;
          // Avoid a large Neural Engine compilation delay on a first scan.
          NSDictionary *devices = [request supportedComputeStageDevicesAndReturnError:nil];
          for (VNComputeStage stage in devices) {
              for (id device in devices[stage]) {
                  if ([device isKindOfClass:MLCPUComputeDevice.class]) {
                      [request setComputeDevice:device forComputeStage:stage];
                      break;
                  }
              }
          }
          VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithData:image options:@{}];
          NSError *error = nil;
          BOOL ok = [handler performRequests:@[ request ] error:&error];
          NSMutableArray *lines = [NSMutableArray array];
          for (VNRecognizedTextObservation *observation in request.results) {
              NSString *line = [observation topCandidates:1].firstObject.string;
              if (line.length)
                  [lines addObject:line];
          }
          NSString *text = [lines componentsJoinedByString:@"\n"];
          dispatch_async(dispatch_get_main_queue(), ^{
            RKPost(ok ? @"text" : @"visionError", text);
          });
      }
    });
}
static NSColorSampler *sampler;
void rk_sample_color(void) {
    if (sampler)
        return;
    sampler = [NSColorSampler new];
    [sampler showSamplerWithSelectionHandler:^(NSColor *color) {
      NSColor *rgb = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
      if (rgb) {
          int r = lround(rgb.redComponent * 255), g = lround(rgb.greenComponent * 255),
              b = lround(rgb.blueComponent * 255);
          RKPost(@"color", [NSString stringWithFormat:@"#%02X%02X%02X\nrgb(%d, %d, %d)", r, g, b, r, g, b]);
      } else
          RKPost(@"cancel", nil);
      sampler = nil;
    }];
}
NSString *rk_search(NSString *title, NSString *query, NSString *ok, NSString *cancel) {
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    NSSearchField *field = [[NSSearchField alloc] initWithFrame:NSMakeRect(0, 0, 295, 28)];
    field.stringValue = query;
    alert.accessoryView = field;
    [alert addButtonWithTitle:ok];
    [alert addButtonWithTitle:cancel];
    alert.window.initialFirstResponder = field;
    return [alert runModal] == NSAlertFirstButtonReturn ? field.stringValue : nil;
}
BOOL rk_confirm(NSString *title, NSString *message, NSString *ok, NSString *cancel) {
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = message;
    [alert addButtonWithTitle:cancel];
    [alert addButtonWithTitle:ok];
    return [alert runModal] == NSAlertSecondButtonReturn;
}
NSString *rk_excluded_source(NSPasteboard *board, NSString *exclusions) {
    NSArray *markers = @[
        @"org.nspasteboard.TransientType", @"org.nspasteboard.ConcealedType",
        @"org.nspasteboard.AutoGeneratedType", @"com.agilebits.onepassword",
        @"de.petermaurer.TransientPasteboardType"
    ];
    for (NSString *type in markers)
        if ([board.types containsObject:type])
            return @"sensitive";
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    NSString *declared = [board.types containsObject:@"org.nspasteboard.source"]
                             ? [board stringForType:@"org.nspasteboard.source"]
                             : nil;
    NSArray *candidates = @[ declared ?: @"", app.bundleIdentifier ?: @"", app.localizedName ?: @"" ];
    NSMutableArray *blocked = [@[
        @"1password", @"onepassword", @"bitwarden", @"keychainaccess", @"com.apple.passwords", @"keepass",
        @"strongbox", @"dashlane", @"lastpass", @"protonpass"
    ] mutableCopy];
    [blocked
        addObjectsFromArray:[exclusions componentsSeparatedByCharactersInSet:
                                            [NSCharacterSet characterSetWithCharactersInString:@",，\n"]]];
    for (NSString *value in blocked) {
        NSString *name =
            [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        for (NSString *candidate in candidates)
            if (name.length && [candidate localizedCaseInsensitiveContainsString:name])
                return @"excluded";
    }
    return nil;
}
NSString *rk_preference(NSString *key) { return [NSUserDefaults.standardUserDefaults stringForKey:key]; }
void rk_save_preference(NSString *key, NSString *value) {
    [NSUserDefaults.standardUserDefaults setObject:value forKey:key];
}

BOOL rk_save_copy(NSString *path, NSString *name) {
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.nameFieldStringValue = name.lastPathComponent;
    if ([panel runModal] != NSModalResponseOK || !panel.URL.isFileURL)
        return NO;
    NSURL *source = [NSURL fileURLWithPath:path];
    if ([source.URLByResolvingSymlinksInPath isEqual:panel.URL.URLByResolvingSymlinksInPath])
        return NO;
    NSData *bytes = [NSData dataWithContentsOfURL:source options:NSDataReadingMappedIfSafe error:nil];
    return [bytes writeToURL:panel.URL options:NSDataWritingAtomic error:nil];
}
NSString *rk_date_string(int64_t seconds) {
    return [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:seconds]
                                          dateStyle:NSDateFormatterShortStyle
                                          timeStyle:NSDateFormatterShortStyle];
}
