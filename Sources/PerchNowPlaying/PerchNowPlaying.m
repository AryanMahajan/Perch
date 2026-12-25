// Lists every app that has media loaded, and passes commands to the active one.
//
// macOS only lets this process control the active player: a command aimed at any other is quietly given to
// the active one instead. So each command names the app it's meant for, and is dropped if that isn't active.
//
// Writes one JSON object per line to standard output:
//   {"players": [{"app", "isPlaying", "title", "artist", "album", "duration", "position", "artworkID", "isActive", ...}]}
//   {"artwork": {"app", "id", "data"}}        data is a base64 image
// Reads one JSON object per line from standard input:
//   {"app": bundle identifier, "command": number, "position": seconds, only for seeking}

#import "PerchNowPlaying.h"
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <dlfcn.h>

// Private MediaRemote classes. Everything here is looked up at run time, so a missing piece means no output, not a crash.
@interface MRPlayerPath : NSObject
- (instancetype)initWithOrigin:(id)origin client:(id)client player:(id)player;
@end

@interface MRNowPlayingRequest : NSObject
- (instancetype)initWithPlayerPath:(MRPlayerPath *)path;
+ (id)localNowPlayingPlayerPath;
- (void)requestNowPlayingInfoOnQueue:(dispatch_queue_t)queue completion:(void (^)(NSDictionary *, NSError *))completion;
- (void)requestIsPlayingOnQueue:(dispatch_queue_t)queue completion:(void (^)(BOOL, NSError *))completion;
- (void)requestSupportedCommandsOnQueue:(dispatch_queue_t)queue completion:(void (^)(NSArray *, NSError *))completion;
- (void)requestNowPlayingItemArtworkOnQueue:(dispatch_queue_t)queue completion:(void (^)(id, NSError *))completion;
- (void)sendCommand:(uint32_t)command options:(NSDictionary *)options queue:(dispatch_queue_t)queue completion:(void (^)(id))completion;
@end

enum { CommandNext = 4, CommandPrevious = 5, CommandSeek = 24 };

static void (*GetClients)(dispatch_queue_t, void (^)(NSArray *));
static id (*GetLocalOrigin)(void);
/// Everything below runs on `work`. Replies arrive on `replies`, so waiting for them can't deadlock.
static dispatch_queue_t work, replies;
static NSMutableDictionary<NSString *, MRNowPlayingRequest *> *requests;
static NSMutableDictionary<NSString *, NSString *> *sentArtwork;
static NSString *lastLine;

static void waitFor(dispatch_semaphore_t semaphore) {
    dispatch_semaphore_wait(semaphore, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC));
}

static NSString *writeJSON(NSDictionary *object, NSString *unlessEqualTo) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:NSJSONWritingSortedKeys error:nil];
    NSString *line = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (line && ![line isEqualToString:unlessEqualTo]) {
        fprintf(stdout, "%s\n", line.UTF8String);
        fflush(stdout);
    }
    return line;
}

static id infoValue(NSDictionary *info, NSString *key) { return info[[@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:key]]; }
static NSString *textValue(NSDictionary *info, NSString *key) {
    id value = infoValue(info, key);
    return [value isKindOfClass:NSString.class] ? value : @"";
}
static double numberValue(NSDictionary *info, NSString *key) {
    id value = infoValue(info, key);
    double number = [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 0;
    return isfinite(number) ? number : 0;  // Live streams report an infinite length, which JSON can't hold.
}

/// Browser and web app players can belong to a helper process, so prefer the app that owns it.
static NSString *appIdentifier(id client) {
    NSString *parent = [client valueForKey:@"parentApplicationBundleIdentifier"];
    return parent.length ? parent : [client valueForKey:@"bundleIdentifier"];
}

static NSString *activeApp(void) {
    @try { return appIdentifier([[NSClassFromString(@"MRNowPlayingRequest") localNowPlayingPlayerPath] valueForKey:@"client"]); }
    @catch (NSException *exception) { return nil; }
}

/// Small enough to show, so it travels quickly.
static NSData *thumbnail(NSData *image) {
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)image, NULL);
    if (!source) return nil;
    NSDictionary *options = @{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @320};
    CGImageRef small = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!small) return nil;
    NSMutableData *data = [NSMutableData data];
    CGImageDestinationRef destination = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, CFSTR("public.png"), 1, NULL);
    BOOL finished = NO;
    if (destination) {
        CGImageDestinationAddImage(destination, small, NULL);
        finished = CGImageDestinationFinalize(destination);
        CFRelease(destination);
    }
    CGImageRelease(small);
    return finished ? data : nil;
}

static void sendArtwork(NSString *app, NSString *identifier, MRNowPlayingRequest *request) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSData *image;
    [request requestNowPlayingItemArtworkOnQueue:replies completion:^(id artwork, NSError *error) {
        @try { image = [artwork valueForKey:@"imageData"]; } @catch (NSException *exception) {}
        dispatch_semaphore_signal(done);
    }];
    waitFor(done);
    NSData *small = image ? thumbnail(image) : nil;
    if (!small) return;  // Often not ready yet just after a song starts. The next check tries again.
    sentArtwork[app] = identifier;
    writeJSON(@{@"artwork": @{@"app": app, @"id": identifier, @"data": [small base64EncodedStringWithOptions:0]}}, nil);
}

static NSDictionary *describe(NSString *app, MRNowPlayingRequest *request, NSString **stamp) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSDictionary *info;
    __block BOOL isPlaying = NO;
    __block NSArray *commands;
    [request requestNowPlayingInfoOnQueue:replies completion:^(NSDictionary *value, NSError *error) {
        if ([value isKindOfClass:NSDictionary.class]) info = [value copy];
        dispatch_semaphore_signal(done);
    }];
    [request requestIsPlayingOnQueue:replies completion:^(BOOL value, NSError *error) { isPlaying = value; dispatch_semaphore_signal(done); }];
    [request requestSupportedCommandsOnQueue:replies completion:^(NSArray *value, NSError *error) { commands = [value copy]; dispatch_semaphore_signal(done); }];
    for (int i = 0; i < 3; i++) waitFor(done);

    NSString *title = textValue(info, @"Title");
    if (!info || (!title.length && !isPlaying)) return nil;

    double position = numberValue(info, @"ElapsedTime");
    NSDate *date = infoValue(info, @"Timestamp");
    *stamp = [NSString stringWithFormat:@"%f@%f", position, [date isKindOfClass:NSDate.class] ? date.timeIntervalSinceReferenceDate : 0];
    if (isPlaying && [date isKindOfClass:NSDate.class]) position -= date.timeIntervalSinceNow * (numberValue(info, @"PlaybackRate") ?: 1);

    NSMutableSet *enabled = [NSMutableSet set];
    for (id command in commands) {
        @try { if ([[command valueForKey:@"enabled"] boolValue]) [enabled addObject:[command valueForKey:@"command"]]; } @catch (NSException *exception) {}
    }
    NSString *artwork = [infoValue(info, @"ArtworkIdentifier") description];
    return @{
        @"app": app, @"isPlaying": @(isPlaying), @"title": title, @"artist": textValue(info, @"Artist"), @"album": textValue(info, @"Album"),
        @"duration": @(numberValue(info, @"Duration")), @"position": @(position), @"artworkID": artwork ?: title,
        @"canGoNext": @([enabled containsObject:@(CommandNext)]), @"canGoPrevious": @([enabled containsObject:@(CommandPrevious)]),
        @"canSeek": @([enabled containsObject:@(CommandSeek)]),
    };
}

static void check(void) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSArray *clients;
    GetClients(replies, ^(NSArray *value) { clients = [value copy]; dispatch_semaphore_signal(done); });
    waitFor(done);

    NSMutableArray *players = [NSMutableArray array];
    NSMutableDictionary *found = [NSMutableDictionary dictionary];
    NSMutableString *key = [NSMutableString string];
    NSString *active = activeApp();
    for (id client in clients) {
        NSString *app = appIdentifier(client);
        if (!app.length || found[app]) continue;
        MRPlayerPath *path = [[NSClassFromString(@"MRPlayerPath") alloc] initWithOrigin:GetLocalOrigin() client:client player:nil];
        MRNowPlayingRequest *request = [[NSClassFromString(@"MRNowPlayingRequest") alloc] initWithPlayerPath:path];
        NSString *stamp;
        NSMutableDictionary *player = [describe(app, request, &stamp) mutableCopy];
        if (!player) continue;
        player[@"isActive"] = @([app isEqualToString:active]);
        found[app] = request;
        [players addObject:player];
        // The position moves all the time while playing. The stamp only changes when the app reports a new one.
        NSMutableDictionary *steady = [player mutableCopy];
        steady[@"position"] = stamp;
        [key appendFormat:@"%@", steady];
    }
    requests = found;
    if (![key isEqualToString:lastLine]) {
        lastLine = key;
        writeJSON(@{@"players": players}, nil);
    }
    for (NSDictionary *player in players) {
        NSString *app = player[@"app"];
        if (![sentArtwork[app] isEqualToString:player[@"artworkID"]]) sendArtwork(app, player[@"artworkID"], requests[app]);
    }
}

static void perform(NSDictionary *message) {
    NSString *app = message[@"app"];
    NSNumber *command = message[@"command"];
    if (![app isKindOfClass:NSString.class] || ![command isKindOfClass:NSNumber.class]) return;
    NSNumber *position = message[@"position"];
    NSDictionary *options = [position isKindOfClass:NSNumber.class] ? @{@"kMRMediaRemoteOptionPlaybackPosition": position} : @{};
    if ([app isEqualToString:activeApp()]) [requests[app] sendCommand:command.unsignedIntValue options:options queue:replies completion:^(id result) {}];
    for (NSNumber *delay in @[@0.15, @0.5]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), work, ^{ @autoreleasepool { check(); } });
    }
}

void perch_now_playing(void) {
    void *library = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    GetClients = library ? dlsym(library, "MRMediaRemoteGetNowPlayingClients") : NULL;
    GetLocalOrigin = library ? dlsym(library, "MRMediaRemoteGetLocalOrigin") : NULL;
    if (!GetClients || !GetLocalOrigin || !NSClassFromString(@"MRPlayerPath") || !NSClassFromString(@"MRNowPlayingRequest")) return;

    work = dispatch_queue_create("perch.work", DISPATCH_QUEUE_SERIAL_WITH_AUTORELEASE_POOL);
    replies = dispatch_queue_create("perch.replies", DISPATCH_QUEUE_CONCURRENT_WITH_AUTORELEASE_POOL);
    sentArtwork = [NSMutableDictionary dictionary];

    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, work);
    dispatch_source_set_timer(timer, DISPATCH_TIME_NOW, NSEC_PER_SEC / 2, NSEC_PER_SEC / 10);
    dispatch_source_set_event_handler(timer, ^{ check(); });
    dispatch_activate(timer);

    // Standard input closes when Perch stops listening, or is gone.
    char *line = NULL;
    size_t capacity = 0;
    ssize_t length;
    while ((length = getline(&line, &capacity, stdin)) > 0) {
        @autoreleasepool {
            NSDictionary *message = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:line length:length] options:0 error:nil];
            if ([message isKindOfClass:NSDictionary.class]) dispatch_async(work, ^{ perform(message); });
        }
    }
    free(line);
    dispatch_source_cancel(timer);
}
