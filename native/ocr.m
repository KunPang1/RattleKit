#import "services.h"
#import <CommonCrypto/CommonDigest.h>
#import <ImageIO/ImageIO.h>
#import <Vision/Vision.h>
#import <stdatomic.h>

// One worker shares the Vision warm-up and avoids simultaneous model loads.
// Only real requests post completions. The stage describes the active job.
enum { RKIdle, RKWarming, RKReading, RKTrimming, RKRecognizing, RKRetrying };
static atomic_int stage;
static dispatch_queue_t worker(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
      queue = dispatch_queue_create("RattleKit.OCR", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}
NSInteger rk_ocr_stage(void) { return atomic_load(&stage); }

// Accessed on the main thread. Swapping caches also isolates pending writes
// from before a user cleared their history.
static NSCache<NSArray *, NSString *> *results;
void rk_clear_ocr_cache(void) {
    [results removeAllObjects];
    results = nil;
}
static NSData *imageKey(NSData *data) {
    if (data.length > UINT32_MAX)
        return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

static NSString *readText(VNImageRequestHandler *handler) {
    VNRecognizeTextRequest *request = [VNRecognizeTextRequest new];
    request.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
    request.recognitionLanguages = @[ @"zh-Hans", @"en-US" ];
    request.usesLanguageCorrection = YES;
    if (![handler performRequests:@[ request ] error:nil])
        return nil;
    NSMutableArray *lines = [NSMutableArray array];
    for (VNRecognizedTextObservation *obs in request.results) {
        NSString *line = [obs topCandidates:1].firstObject.string;
        if (line.length)
            [lines addObject:line];
    }
    return [lines componentsJoinedByString:@"\n"];
}

// Only remove uniform outer margins. Never infer whitespace from a reduced
// thumbnail: a one-pixel stroke at the edge must expand the retained area.
static CGRect contentBounds(const uint32_t *pixels, size_t w, size_t h) {
    const uint32_t bg = pixels[0];
    // Common photographs and full-bleed screenshots have no blank margins.
    if (pixels[w - 1] != bg && pixels[w * (h - 1)] != bg)
        return CGRectNull;
    size_t left = w, right = 0, top = h, bottom = 0;
    for (size_t y = 0; y < h; y++) {
        const uint32_t *row = pixels + y * w;
        size_t x = 0;
        while (x < w && row[x] == bg)
            x++;
        if (x == w)
            continue;
        left = MIN(left, x);
        x = w;
        while (row[x - 1] == bg)
            x--;
        right = MAX(right, x);
        top = MIN(top, y);
        bottom = y + 1;
    }
    if (!right)
        return CGRectNull;
    CGRect box = CGRectMake(left, top, right - left, bottom - top);
    // Keep enough context for Vision to distinguish words at language boundaries.
    CGRect padded = CGRectInset(box, -MAX(48.0, (768.0 - box.size.width) / 2),
                                -MAX(48.0, (512.0 - box.size.height) / 2));
    CGRect crop = CGRectIntersection(CGRectIntegral(padded), CGRectMake(0, 0, w, h));
    return crop.size.width * crop.size.height <= 0.65 * w * h ? crop : CGRectNull;
}
static CGImageRef preparedImage(NSData *data, BOOL *trimmed) CF_RETURNS_RETAINED;
static CGImageRef preparedImage(NSData *data, BOOL *trimmed) {
    *trimmed = NO;
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!src)
        return NULL;
    if (CGImageSourceGetCount(src) != 1) {
        CFRelease(src);
        return NULL;
    }
    NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, 0, NULL));
    size_t w = [props[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedIntegerValue];
    size_t h = [props[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedIntegerValue];
    NSInteger orientation = [props[(__bridge NSString *)kCGImagePropertyOrientation] integerValue];
    // Limit temporary memory, preserve EXIF orientation and skip small inputs.
    CGImageRef source = NULL;
    if (orientation <= 1 && w && h && w <= 12000000 / h && w * h >= 1000000)
        source = CGImageSourceCreateImageAtIndex(src, 0, NULL);
    CFRelease(src);
    if (!source)
        return NULL;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx =
        CGBitmapContextCreate(NULL, w, h, 8, w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGImageRef crop = NULL;
    if (ctx) {
        CGContextSetBlendMode(ctx, kCGBlendModeCopy);
        CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), source);
        CGRect bounds = contentBounds(CGBitmapContextGetData(ctx), w, h);
        CGContextRelease(ctx);
        if (!CGRectIsNull(bounds))
            crop = CGImageCreateWithImageInRect(source, bounds);
    }
    if (!crop)
        return source;
    *trimmed = YES;
    CGImageRelease(source);
    return crop;
}

// Exercise both detection and recognition on synthetic text, without
// inspecting a user's screen, files or clipboard.
static CGImageRef warmupImage(void) CF_RETURNS_RETAINED;
static CGImageRef warmupImage(void) {
    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                       pixelsWide:640
                                                                       pixelsHigh:180
                                                                    bitsPerSample:8
                                                                  samplesPerPixel:4
                                                                         hasAlpha:YES
                                                                         isPlanar:NO
                                                                   colorSpaceName:NSDeviceRGBColorSpace
                                                                      bytesPerRow:0
                                                                     bitsPerPixel:0];
    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    if (!ctx)
        return NULL;
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = ctx;
    [NSColor.whiteColor setFill];
    NSRectFill(NSMakeRect(0, 0, 640, 180));
    [@"Sample 123 文字识别" drawAtPoint:NSMakePoint(40, 60)
                         withAttributes:@{
                             NSFontAttributeName : [NSFont systemFontOfSize:42],
                             NSForegroundColorAttributeName : NSColor.blackColor
                         }];
    [NSGraphicsContext restoreGraphicsState];
    return CGImageRetain(bitmap.CGImage);
}
void rk_prewarm_ocr(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
      dispatch_async(worker(), dispatch_block_create_with_qos_class(0, QOS_CLASS_UTILITY, 0, ^{
                       @autoreleasepool {
                           stage = RKWarming;
                           CGImageRef sample = warmupImage();
                           if (sample) {
                               readText([[VNImageRequestHandler alloc] initWithCGImage:sample options:@{}]);
                               CGImageRelease(sample);
                           }
                           stage = RKIdle;
                       }
                     }));
    });
}

static NSString *scan(NSData *data, BOOL trim) {
    if (trim) {
        stage = RKTrimming;
        BOOL trimmed;
        CGImageRef image = preparedImage(data, &trimmed);
        if (image) {
            stage = RKRecognizing;
            NSString *text = readText([[VNImageRequestHandler alloc] initWithCGImage:image options:@{}]);
            CGImageRelease(image);
            if (text.length || (!trimmed && text))
                return text;
            stage = RKRetrying;
        }
    }
    if (stage != RKRetrying)
        stage = RKRecognizing;
    return readText([[VNImageRequestHandler alloc] initWithData:data options:@{}]);
}

void rk_recognize_with(NSString *path, BOOL trim, BOOL cache) {
    // Hold an open file across page changes that unlink a temporary preview.
    NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:path];
    if (cache && !results) {
        results = [NSCache new];
        results.countLimit = 24;
        results.totalCostLimit = 1024 * 1024;
    }
    NSCache<NSArray *, NSString *> *entries = cache ? results : nil;
    dispatch_async(worker(), ^{
      @autoreleasepool {
          stage = RKReading;
          NSData *data = [file readDataToEndOfFileAndReturnError:nil];
          [file closeAndReturnError:nil];
          NSData *digest = entries && data.length ? imageKey(data) : nil;
          // Cropped and full-image requests may produce different text.
          NSArray *key = digest ? @[ digest, @(trim) ] : nil;
          NSString *text = key ? [entries objectForKey:key] : nil;
          if (!text && data.length) {
              text = scan(data, trim);
              if (key && text.length && text.length <= 131072)
                  [entries setObject:text forKey:key cost:2 * text.length];
          }
          stage = RKIdle;
          dispatch_async(dispatch_get_main_queue(), ^{
            RKPost(text ? @"text" : @"visionError", text);
          });
      }
    });
}
void rk_recognize(NSString *path) { rk_recognize_with(path, NO, NO); }
