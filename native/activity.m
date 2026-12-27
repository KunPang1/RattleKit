#import <AppKit/AppKit.h>
#import <CoreAudio/CoreAudio.h>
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

// Query output state only. No taps, audio buffers, metadata or input streams.
static AudioObjectPropertyAddress addressFor(AudioObjectPropertySelector selector) {
    return (AudioObjectPropertyAddress){selector, kAudioObjectPropertyScopeGlobal,
                                        kAudioObjectPropertyElementMain};
}
int32_t rk_playing(NSSet<NSString *> *allowed) {
    if (!allowed.count)
        return 0;
    AudioObjectPropertyAddress list = addressFor(kAudioHardwarePropertyProcessObjectList);
    UInt32 bytes = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &list, 0, NULL, &bytes) != noErr)
        return -1;
    if (!bytes)
        return 0;
    NSMutableData *storage = [NSMutableData dataWithLength:bytes];
    AudioObjectID *objects = storage.mutableBytes;
    if (!objects ||
        AudioObjectGetPropertyData(kAudioObjectSystemObject, &list, 0, NULL, &bytes, objects) != noErr)
        return -1;
    AudioObjectPropertyAddress out = addressFor(kAudioProcessPropertyIsRunningOutput);
    AudioObjectPropertyAddress bundle = addressFor(kAudioProcessPropertyBundleID);
    for (UInt32 i = 0; i < bytes / sizeof(AudioObjectID); ++i) {
        UInt32 active = 0, size = sizeof(active);
        if (AudioObjectGetPropertyData(objects[i], &out, 0, NULL, &size, &active) != noErr || !active)
            continue;
        CFStringRef idRef = NULL;
        size = sizeof(idRef);
        if (AudioObjectGetPropertyData(objects[i], &bundle, 0, NULL, &size, &idRef) != noErr || !idRef)
            continue;
        NSString *identifier = CFBridgingRelease(idRef);
        if ([allowed containsObject:identifier])
            return 1;
    }
    return 0;
}
