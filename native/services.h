#import <AppKit/AppKit.h>

// Work completes on the main queue. Rattle polls on the UI thread instead
// of entering the Rattle runtime from framework-owned worker threads.
void RKPost(NSString *kind, NSString *value);
BOOL RKWriteImage(CGImageRef image, NSString *path);
static inline NSString *RKLabel(BOOL zh, NSString *english, NSString *chinese) {
    return zh ? chinese : english;
}
