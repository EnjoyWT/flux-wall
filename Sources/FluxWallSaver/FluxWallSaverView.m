#import "FluxWallSaverView.h"

#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

static NSString * const FluxWallAppDefaultsSuiteName = @"local.fluxwall.app";
static NSString * const FluxWallSelectedVideoURLKey = @"local.fluxwall.selectedVideoURL";

@interface FluxWallSaverView ()
@property(nonatomic, strong) AVPlayer *player;
@property(nonatomic, strong) AVPlayerLayer *playerLayer;
@property(nonatomic, strong) id boundaryObserver;
@property(nonatomic, strong) id endObserver;
@property(nonatomic, strong) NSURL *currentVideoURL;
@property(nonatomic, assign) BOOL playbackRequested;
@end

@implementation FluxWallSaverView

- (instancetype)initWithFrame:(NSRect)frame isPreview:(BOOL)isPreview {
    self = [super initWithFrame:frame isPreview:isPreview];
    if (!self) {
        return nil;
    }

    self.animationTimeInterval = 1.0 / 30.0;
    self.wantsLayer = YES;
    self.layer.backgroundColor = NSColor.blackColor.CGColor;
    [self configurePlayer];
    return self;
}

- (void)dealloc {
    [self teardownPlayback];
}

- (void)setFrame:(NSRect)frame {
    [super setFrame:frame];
    self.playerLayer.frame = self.bounds;
}

- (void)startAnimation {
    [super startAnimation];
    self.playbackRequested = YES;
    [self.player playImmediatelyAtRate:1.0];
}

- (void)stopAnimation {
    [super stopAnimation];
    [self pausePlayback];
}

- (void)drawRect:(NSRect)rect {
    [[NSColor blackColor] setFill];
    NSRectFill(rect);
}

- (void)configurePlayer {
    NSURL *videoURL = [self preferredVideoURL];
    if (!videoURL) {
        return;
    }

    self.currentVideoURL = videoURL;
    self.player = [[AVPlayer alloc] init];
    self.player.muted = YES;
    self.player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
    self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
    self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    self.playerLayer.frame = self.bounds;
    [self.layer addSublayer:self.playerLayer];

    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:videoURL options:nil];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    [self.player replaceCurrentItemWithPlayerItem:item];
    [self installEndObserverForItem:item];
    [self installBoundaryObserverWhenDurationLoadsForAsset:asset item:item videoURL:videoURL];
}

- (NSURL *)preferredVideoURL {
    NSURL *selectedVideoURL = [self selectedVideoURLFromAppDefaults];
    if ([self isPlayableVideoURL:selectedVideoURL]) {
        return selectedVideoURL;
    }

    return [self firstVideoURL];
}

- (NSURL *)selectedVideoURLFromAppDefaults {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:FluxWallAppDefaultsSuiteName];
    NSString *urlString = [defaults stringForKey:FluxWallSelectedVideoURLKey];
    if (urlString.length == 0) {
        return nil;
    }

    return [NSURL URLWithString:urlString].standardizedURL;
}

- (BOOL)isPlayableVideoURL:(NSURL *)url {
    if (!url.isFileURL) {
        return NO;
    }

    NSString *extension = url.pathExtension.lowercaseString;
    if (![extension isEqualToString:@"mp4"] && ![extension isEqualToString:@"mov"]) {
        return NO;
    }

    NSNumber *isRegularFile = nil;
    [url getResourceValue:&isRegularFile forKey:NSURLIsRegularFileKey error:nil];
    return isRegularFile.boolValue;
}

- (NSURL *)firstVideoURL {
    NSString *override = NSProcessInfo.processInfo.environment[@"FLUXWALL_VIDEO_DIR"];
    NSString *directory = override.length > 0
        ? override.stringByExpandingTildeInPath
        : [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Caches/FluxWall/videos/previewhd"];

    NSDirectoryEnumerator<NSURL *> *enumerator = [NSFileManager.defaultManager enumeratorAtURL:[NSURL fileURLWithPath:directory isDirectory:YES]
                                                                    includingPropertiesForKeys:@[NSURLIsRegularFileKey]
                                                                                       options:NSDirectoryEnumerationSkipsHiddenFiles | NSDirectoryEnumerationSkipsPackageDescendants
                                                                                  errorHandler:nil];
    NSMutableArray<NSURL *> *videos = [NSMutableArray array];
    for (NSURL *url in enumerator) {
        if ([url.pathExtension.lowercaseString isEqualToString:@"mp4"] || [url.pathExtension.lowercaseString isEqualToString:@"mov"]) {
            NSNumber *isRegularFile = nil;
            [url getResourceValue:&isRegularFile forKey:NSURLIsRegularFileKey error:nil];
            if (isRegularFile.boolValue) {
                [videos addObject:url];
            }
        }
    }

    [videos sortUsingComparator:^NSComparisonResult(NSURL *left, NSURL *right) {
        return [left.lastPathComponent localizedStandardCompare:right.lastPathComponent];
    }];

    return videos.firstObject;
}

- (void)installBoundaryObserverWhenDurationLoadsForAsset:(AVURLAsset *)asset
                                                    item:(AVPlayerItem *)item
                                                videoURL:(NSURL *)videoURL {
    __weak typeof(self) weakSelf = self;
    [asset loadValuesAsynchronouslyForKeys:@[@"duration"] completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || ![self.currentVideoURL isEqual:videoURL] || self.player.currentItem != item) {
                return;
            }

            NSError *error = nil;
            AVKeyValueStatus status = [asset statusOfValueForKey:@"duration" error:&error];
            if (status != AVKeyValueStatusLoaded || CMTIME_IS_INVALID(asset.duration) || !CMTIME_IS_NUMERIC(asset.duration)) {
                return;
            }

            Float64 seconds = CMTimeGetSeconds(asset.duration);
            if (seconds <= 0) {
                return;
            }

            CMTime boundary = CMTimeMakeWithSeconds(MAX(0, seconds - 0.08), 600);
            [self removeBoundaryObserver];
            self.boundaryObserver = [self.player addBoundaryTimeObserverForTimes:@[[NSValue valueWithCMTime:boundary]]
                                                                          queue:dispatch_get_main_queue()
                                                                     usingBlock:^{
                [weakSelf loopToStart];
            }];
        });
    }];
}

- (void)installEndObserverForItem:(AVPlayerItem *)item {
    __weak typeof(self) weakSelf = self;
    self.endObserver = [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
                                                                        object:item
                                                                         queue:NSOperationQueue.mainQueue
                                                                    usingBlock:^(__unused NSNotification *notification) {
        [weakSelf loopToStart];
    }];
}

- (void)loopToStart {
    BOOL shouldContinuePlaying = self.playbackRequested;
    [self.player seekToTime:kCMTimeZero toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL finished) {
        if (finished && shouldContinuePlaying) {
            [self.player playImmediatelyAtRate:1.0];
        }
    }];
}

- (void)pausePlayback {
    self.playbackRequested = NO;
    [self.player pause];
}

- (void)teardownPlayback {
    [self pausePlayback];
    [self removeBoundaryObserver];
    if (self.endObserver) {
        [NSNotificationCenter.defaultCenter removeObserver:self.endObserver];
        self.endObserver = nil;
    }
}

- (void)removeBoundaryObserver {
    if (self.boundaryObserver) {
        [self.player removeTimeObserver:self.boundaryObserver];
        self.boundaryObserver = nil;
    }
}

@end
