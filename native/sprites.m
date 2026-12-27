#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import "services.h"
#import <sys/stat.h>

// macOS provides libarchive at runtime without shipping its headers in all SDKs.
struct archive;
struct archive_entry;
extern struct archive *archive_read_new(void);
extern int archive_read_support_format_zip(struct archive *);
extern int archive_read_open_memory(struct archive *, const void *, size_t);
extern int archive_read_next_header(struct archive *, struct archive_entry **);
extern int archive_read_free(struct archive *);
extern ssize_t archive_read_data(struct archive *, void *, size_t);
extern const char *archive_entry_pathname(struct archive_entry *);
extern mode_t archive_entry_filetype(struct archive_entry *);
extern int64_t archive_entry_size(struct archive_entry *);

static const NSUInteger limit = 32 * 1024 * 1024;

// Never extract archive entries. Ignore unrelated files, including scripts.
static NSData *readSheet(struct archive *a, NSData *bytes) {
    if (archive_read_support_format_zip(a) != 0 ||
        archive_read_open_memory(a, bytes.bytes, bytes.length) != 0)
        return nil;
    NSMutableData *found = nil;
    struct archive_entry *entry = NULL;
    for (int count = 0; count < 128; ++count) {
        int status = archive_read_next_header(a, &entry);
        if (status == 1) return found;
        if (status != 0) return nil;
        if (archive_entry_filetype(entry) != S_IFREG) continue;
        const char *path = archive_entry_pathname(entry);
        if (!path) return nil;
        NSString *name = [NSString stringWithUTF8String:path];
        if (!name || [name hasPrefix:@"/"] || [name.pathComponents containsObject:@".."]) return nil;
        if ([name.pathComponents containsObject:@"__MACOSX"]) continue;
        NSString *base = name.lastPathComponent.lowercaseString;
        if (![base isEqual:@"spritesheet.webp"] && ![base isEqual:@"spritesheet.png"]) continue;
        if (found || archive_entry_size(entry) > (int64_t)limit) return nil;
        found = [NSMutableData data];
        uint8_t chunk[16384];
        for (;;) {
            ssize_t n = archive_read_data(a, chunk, sizeof(chunk));
            if (n < 0 || found.length + n > limit) return nil;
            if (n == 0) break;
            [found appendBytes:chunk length:n];
        }
    }
    return nil;
}

static NSData *boundedFile(NSString *path) {
    struct stat st;
    if (lstat(path.fileSystemRepresentation, &st) || !S_ISREG(st.st_mode) ||
        st.st_size < 1 || st.st_size > (int64_t)limit) return nil;
    NSFileHandle *f = [NSFileHandle fileHandleForReadingAtPath:path];
    NSData *data = [f readDataUpToLength:limit + 1 error:nil];
    [f closeAndReturnError:nil];
    return data.length == st.st_size ? data : nil;
}

// Return 2 for an exact atlas, 1 for an explicitly allowed still, 0 on error.
int32_t rk_import_sheet(NSString *path, NSString *dst, uint32_t width, uint32_t height, BOOL still) {
    BOOL dir = NO;
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm fileExistsAtPath:path isDirectory:&dir] || [fm fileExistsAtPath:dst]) return 0;
    if (dir) {
        still = NO;
        NSString *webp = [path stringByAppendingPathComponent:@"spritesheet.webp"];
        path = [fm fileExistsAtPath:webp] ? webp : [path stringByAppendingPathComponent:@"spritesheet.png"];
    }
    NSData *data = boundedFile(path);
    if (!data.length) return 0;
    if ([path.pathExtension.lowercaseString isEqual:@"zip"]) {
        still = NO;
        struct archive *a = archive_read_new();
        if (!a) return 0;
        NSData *payload = readSheet(a, data);
        archive_read_free(a);
        data = payload;
        if (!data.length) return 0;
    }
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!src) return 0;
    NSString *type = (__bridge NSString *)CGImageSourceGetType(src);
    NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, 0, NULL));
    NSUInteger w = [props[(id)kCGImagePropertyPixelWidth] unsignedIntegerValue];
    NSUInteger h = [props[(id)kCGImagePropertyPixelHeight] unsignedIntegerValue];
    BOOL match = w == width && h == height;
    BOOL valid = ([type isEqual:@"public.png"] || [type isEqual:@"org.webmproject.webp"]) &&
                 CGImageSourceGetCount(src) == 1 && (match || still) &&
                 w && h && w <= 8192 && h <= 8192 && w * h <= 32000000;
    CGImageRef image = NULL;
    if (valid && match) {
        image = CGImageSourceCreateImageAtIndex(src, 0, NULL);
    } else if (valid) {
        NSDictionary *opt = @{(id)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                              (id)kCGImageSourceThumbnailMaxPixelSize:@512,
                              (id)kCGImageSourceCreateThumbnailWithTransform:@YES};
        image = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opt);
    }
    CFRelease(src);
    if (!image) return 0;
    BOOL ok = RKWriteImage(image, dst);
    CGImageRelease(image);
    return ok ? (match ? 2 : 1) : 0;
}

// Main-thread canvas drawing. Imported files have immutable, unique paths.
void rk_draw_tile(NSString *path, NSRect dest, uint32_t cols, uint32_t rows, uint32_t col, uint32_t row) {
    if (col >= cols || row >= rows || NSIsEmptyRect(dest)) return;
    static NSCache *sheets;
    if (!sheets) {
        sheets = [NSCache new];
        sheets.totalCostLimit = 72 * 1024 * 1024;
        sheets.countLimit = 24;
    }
    CGImageRef sheet = (__bridge CGImageRef)[sheets objectForKey:path];
    if (!sheet) {
        NSData *bytes = boundedFile(path);
        if (!bytes) return;
        CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)bytes, NULL);
        if (!src) return;
        NSDictionary *meta = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, 0, NULL));
        NSUInteger w = [meta[(id)kCGImagePropertyPixelWidth] unsignedIntegerValue];
        NSUInteger h = [meta[(id)kCGImagePropertyPixelHeight] unsignedIntegerValue];
        if (w && h && w <= 4096 && h <= 4096) {
            sheet = CGImageSourceCreateImageAtIndex(src, 0, (__bridge CFDictionaryRef)@{(id)kCGImageSourceShouldCacheImmediately:@YES});
        }
        CFRelease(src);
        if (!sheet) return;
        [sheets setObject:(__bridge id)sheet forKey:path cost:CGImageGetBytesPerRow(sheet)*CGImageGetHeight(sheet)];
    } else CGImageRetain(sheet);
    size_t w = CGImageGetWidth(sheet), h = CGImageGetHeight(sheet);
    if (w % cols || h % rows) { CGImageRelease(sheet); return; }
    w /= cols;
    h /= rows;
    CGImageRef frame = CGImageCreateWithImageInRect(sheet, CGRectMake(col*w, row*h, w, h));
    CGImageRelease(sheet);
    if (!frame) return;
    CGFloat factor = MIN(dest.size.width / w, dest.size.height / h);
    NSRect box = NSMakeRect(NSMidX(dest)-w*factor/2, NSMaxY(dest)-h*factor, w*factor, h*factor);
    NSImage *image = [[NSImage alloc] initWithCGImage:frame size:NSMakeSize(w,h)];
    CGImageRelease(frame);
    [image drawInRect:box fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
              fraction:1 respectFlipped:YES hints:nil];
}
