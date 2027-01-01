/*
 * SpesVideo: plays clip.mp4 of its bundle over and over through AVPlayer and AVPlayerLayer, as an application does, and
 * says each second how it goes (log and /private/var/tmp/spesvideo.txt): the player's state and time, and the frames
 * that reached an AVPlayerItemVideoOutput, with one pixel of them, to tell moving pictures from black ones.
 */
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

static void
say(NSString *line)
{
	static FILE *f;
	if (f == NULL) {
		f = fopen("/private/var/tmp/spesvideo.txt", "w");
	}
	if (f != NULL) {
		fprintf(f, "%s\n", line.UTF8String);
		fflush(f);
	}
	NSLog(@"SPESVIDEO %@", line);
	fprintf(stderr, "SPESVIDEO %s\n", line.UTF8String);
}

@interface PlayerView : UIView
@end
@implementation PlayerView
+ (Class)layerClass { return AVPlayerLayer.class; }
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) AVQueuePlayer *player;
@property (nonatomic, strong) AVPlayerLooper *looper;
@property (nonatomic, strong) AVPlayerItemVideoOutput *output;
@property (nonatomic, strong) CADisplayLink *link;
@end

@implementation AppDelegate {
	unsigned _ticks, _frames, _seconds;
	uint32_t _pixel;
	__weak AVPlayerItem *_item;
}

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options
{
	NSError *e = nil;
	BOOL session = [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:&e];
	say([NSString stringWithFormat:@"start, audio session %d %@", session, e]);
	self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
	UIViewController *c = [UIViewController new];
	c.view.backgroundColor = UIColor.darkGrayColor;
	self.window.rootViewController = c;
	PlayerView *v = [[PlayerView alloc] initWithFrame:CGRectMake(0, 120, c.view.bounds.size.width, c.view.bounds.size.width * 9 / 16)];
	[c.view addSubview:v];
	[self.window makeKeyAndVisible];

	AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[NSBundle.mainBundle URLForResource:@"clip" withExtension:@"mp4"]];
	self.player = [AVQueuePlayer new];
	self.looper = [AVPlayerLooper playerLooperWithPlayer:self.player templateItem:item];
	self.output = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
	    (id)kCVPixelBufferPixelFormatTypeKey : @(kCVPixelFormatType_32BGRA) }];
	((AVPlayerLayer *)v.layer).player = self.player;
	[self.player play];
	self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
	[self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
	[NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) {
		AVPlayerItem *i = self.player.currentItem;
		say([NSString stringWithFormat:@"%2u s: player %ld (%ld) rate %.1f item %ld time %.2f layer ready %d ticks %u frames %u pixel %08x %@ %@", ++self->_seconds,
		    (long)self.player.status, (long)self.player.timeControlStatus, self.player.rate, (long)i.status, CMTimeGetSeconds(i.currentTime),
		    ((AVPlayerLayer *)v.layer).readyForDisplay, self->_ticks, self->_frames, self->_pixel,
		    self.player.reasonForWaitingToPlay ?: @"", i.error ?: self.player.error ?: self.looper.error ?: (id)@""]);
		self->_ticks = self->_frames = 0;
	}];
	return YES;
}

- (void)tick:(CADisplayLink *)link
{
	_ticks++;
	AVPlayerItem *i = self.player.currentItem;
	if (i == nil) {
		return;
	}
	if (i != _item) {
		[_item removeOutput:self.output];
		[i addOutput:self.output];
		_item = i;
	}
	CMTime t = [self.output itemTimeForHostTime:CACurrentMediaTime()];
	if (![self.output hasNewPixelBufferForItemTime:t]) {
		return;
	}
	CVPixelBufferRef b = [self.output copyPixelBufferForItemTime:t itemTimeForDisplay:NULL];
	if (b != NULL) {
		_frames++;
		CVPixelBufferLockBaseAddress(b, kCVPixelBufferLock_ReadOnly);
		const uint8_t *p = CVPixelBufferGetBaseAddress(b);
		if (p != NULL) {
			memcpy(&_pixel, p + CVPixelBufferGetBytesPerRow(b) * (CVPixelBufferGetHeight(b) / 2) + 4 * (CVPixelBufferGetWidth(b) / 2), 4);
		}
		CVPixelBufferUnlockBaseAddress(b, kCVPixelBufferLock_ReadOnly);
		CVPixelBufferRelease(b);
	}
}
@end

int
main(int argc, char **argv)
{
	@autoreleasepool {
		return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
	}
}
