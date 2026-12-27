#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>

int64_t rk_wall_seconds(void) { return (int64_t)NSDate.date.timeIntervalSince1970; }
int64_t rk_local_offset(int64_t seconds) {
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)seconds];
    return [NSTimeZone.localTimeZone secondsFromGMTForDate:date];
}
double rk_idle_seconds(void) {
    return CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateCombinedSessionState,
                                                  kCGAnyInputEventType);
}
NSString *rk_frontmost_bundle(void) {
    return NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier;
}
BOOL rk_atomic_write(NSString *path, const void *bytes, size_t size) {
    if (path.length == 0)
        return NO;
    return [[NSData dataWithBytes:bytes length:size] writeToFile:path
                                                         options:NSDataWritingAtomic
                                                           error:nil];
}
