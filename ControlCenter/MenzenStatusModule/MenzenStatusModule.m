#import "MenzenStatusModule.h"

static NSTimeInterval const MenzenChosenStatusTimeout = 10;

// menzend only answers Settings, so the status comes from the profile it
// saves, and a choice goes to it as a notification.
static NSString *MenzenSavedStatus(void) {
	CFPreferencesAppSynchronize(MenzenDaemonDomain);
	id profile = CFBridgingRelease(CFPreferencesCopyAppValue(MenzenDaemonProfileKey, MenzenDaemonDomain));

	return [profile isKindOfClass:NSDictionary.class] ? MenzenStatusValue(profile[MenzenProfileStatusKey]) : nil;
}

static NSString *MenzenStatusTitle(NSString *status) {
	if ([status isEqualToString:@"online"]) return MenzenLocalizedString(@"status.online", @"Online");
	if ([status isEqualToString:@"idle"]) return MenzenLocalizedString(@"status.idle", @"Idle");
	if ([status isEqualToString:@"dnd"]) return MenzenLocalizedString(@"status.dnd", @"Do Not Disturb");

	return MenzenLocalizedString(@"status.invisible", @"Invisible");
}

// Discord's own colors for each status.
static UIColor *MenzenStatusColor(NSString *status) {
	if ([status isEqualToString:@"online"]) return [UIColor colorWithRed:35 / 255.0 green:165 / 255.0 blue:90 / 255.0 alpha:1];
	if ([status isEqualToString:@"idle"]) return [UIColor colorWithRed:240 / 255.0 green:178 / 255.0 blue:50 / 255.0 alpha:1];
	if ([status isEqualToString:@"dnd"]) return [UIColor colorWithRed:242 / 255.0 green:63 / 255.0 blue:67 / 255.0 alpha:1];

	return [UIColor colorWithRed:128 / 255.0 green:132 / 255.0 blue:142 / 255.0 alpha:1];
}

static CGRect MenzenCircle(CGPoint center, CGFloat radius) {
	return CGRectMake(center.x - radius, center.y - radius, radius * 2, radius * 2);
}

// The mark in white, with Discord's status dot in place of its badge.
static UIImage *MenzenStatusGlyph(UIImage *mark, NSString *status) {
	CGSize size = mark.size;
	UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:[UIGraphicsImageRendererFormat preferredFormat]];

	return [renderer imageWithActions:^(UIGraphicsImageRendererContext *rendererContext) {
		CGContextRef context = rendererContext.CGContext;
		[[mark imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal] drawAtPoint:CGPointZero];

		// Where the badge is in the glyph, in its pixels at 3x (95 by 78).
		CGPoint center = CGPointMake(size.width * 82 / 95, size.height * 66 / 78);
		CGFloat radius = size.height * 12 / 78;

		CGContextSetBlendMode(context, kCGBlendModeClear);
		CGContextFillEllipseInRect(context, MenzenCircle(center, radius * 114 / 78));
		CGContextSetBlendMode(context, kCGBlendModeNormal);
		[MenzenStatusColor(status) setFill];
		CGContextFillEllipseInRect(context, MenzenCircle(center, radius));

		CGContextSetBlendMode(context, kCGBlendModeClear);

		if ([status isEqualToString:@"idle"]) {
			CGContextFillEllipseInRect(context, MenzenCircle(CGPointMake(center.x - radius * 0.5, center.y - radius * 0.5), radius * 0.62));
		} else if ([status isEqualToString:@"dnd"]) {
			CGRect bar = CGRectMake(center.x - radius * 0.6, center.y - radius * 0.2, radius * 1.2, radius * 0.4);
			[[UIBezierPath bezierPathWithRoundedRect:bar cornerRadius:radius * 0.2] fill];
		} else if ([status isEqualToString:@"invisible"]) {
			CGContextFillEllipseInRect(context, MenzenCircle(center, radius * 0.45));
		}
	}];
}

// Control Center sets every glyph as a template, tinted in one color. As the
// button view's glyph view, this keeps the status's color.
@interface MenzenStatusGlyphView : UIImageView
@end

@implementation MenzenStatusGlyphView

- (void)setImage:(UIImage *)image {
	UIResponder *responder = self;
	while (responder && ![responder isKindOfClass:MenzenStatusViewController.class]) responder = responder.nextResponder;

	if (((MenzenStatusViewController *)responder).showsStatus) image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
	[super setImage:image];
}

@end

@interface MenzenStatusViewController ()
@property (nonatomic, readwrite) BOOL showsStatus;
- (void)refresh;
@end

static void MenzenStatusChanged(CFNotificationCenterRef center, void *observer, CFNotificationName name, const void *object, CFDictionaryRef userInfo) {
	MenzenStatusViewController *controller = (__bridge MenzenStatusViewController *)observer;
	dispatch_async(dispatch_get_main_queue(), ^{
		[controller refresh];
	});
}

@implementation MenzenStatusViewController {
	// Shown until menzend saves it, as setting it can take a few seconds.
	NSString *_chosen;
	NSUInteger _chosenGeneration;
	NSString *_status;
}

- (instancetype)initWithNibName:(NSString *)nibName bundle:(NSBundle *)bundle {
	if ((self = [super initWithNibName:nibName bundle:bundle])) {
		CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge void *)self, MenzenStatusChanged, CFSTR(MenzenStatusChangedNotification), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
		[self refresh];
	}

	return self;
}

- (void)dealloc {
	CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge void *)self, CFSTR(MenzenStatusChangedNotification), NULL);
}

// Loading the view drops the actions added before it.
- (void)viewDidLoad {
	[super viewDidLoad];
	[self reloadActions];
}

// The list is only rebuilt before it opens: rebuilt while open, from an
// action's handler, it stops showing.
- (void)willTransitionToExpandedContentMode:(BOOL)expanded {
	if (expanded) [self reloadActions];
	[super willTransitionToExpandedContentMode:expanded];
}

- (void)refresh {
	NSString *saved = MenzenSavedStatus();
	if ([saved isEqualToString:_chosen]) _chosen = nil;

	_status = _chosen ?: saved;
	self.title = MenzenLocalizedString(@"custom.discord_status", @"Discord Status");

	[self updateGlyphsForStatus:_status];
}

- (void)updateGlyphsForStatus:(NSString *)status {
	NSBundle *resources = [NSBundle bundleForClass:self.class];
	UIImage *mark = [UIImage imageNamed:@"Glyph" inBundle:resources compatibleWithTraitCollection:nil];
	self.showsStatus = status != nil;

	UIImage *glyph = status ? MenzenStatusGlyph(mark, status) : [mark imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
	self.glyphImage = glyph;
	self.selectedGlyphImage = glyph;
}

// The button view makes its glyph view before the first layout. It has no
// getter before iOS 26.
- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];

	UIControl *button = self.buttonView;
	Ivar ivar = button ? class_getInstanceVariable(object_getClass(button), "_glyphImageView") : NULL;
	UIImageView *glyphView = ivar ? object_getIvar(button, ivar) : nil;

	if ([glyphView isMemberOfClass:UIImageView.class]) {
		object_setClass(glyphView, MenzenStatusGlyphView.class);
		// Through the subclass, for the image already there.
		glyphView.image = glyphView.image;
	}
}

- (void)reloadActions {
	[self removeAllActions];

	UIImage *checkmark = [UIImage systemImageNamed:@"checkmark"];
	__weak typeof(self) weakSelf = self;

	[self addActionWithTitle:MenzenLocalizedString(@"common.default", @"Default") glyph:[UIImage new] handler:^BOOL {
		[weakSelf choose:MenzenStatusDefault];
		return YES;
	}];

	for (NSString *status in MenzenStatuses()) {
		[self addActionWithTitle:MenzenStatusTitle(status) glyph:[status isEqualToString:_status] ? checkmark : [UIImage new] handler:^BOOL {
			[weakSelf choose:status];
			return YES;
		}];
	}
}

- (void)choose:(NSString *)status {
	MenzenPostDarwinNotification((__bridge CFStringRef)[@MenzenSetStatusNotificationPrefix stringByAppendingString:status]);
	if (!MenzenStatusValue(status)) return;

	_chosen = status;
	NSUInteger generation = ++_chosenGeneration;
	[self refresh];

	__weak typeof(self) weakSelf = self;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MenzenChosenStatusTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		typeof(self) strongSelf = weakSelf;
		if (!strongSelf || generation != strongSelf->_chosenGeneration) return;

		strongSelf->_chosen = nil;
		[strongSelf refresh];
	});
}

// There's nothing to switch, so a tap opens the list too.
- (void)buttonTapped:(id)button forEvent:(UIEvent *)event {
	CCUIContentModuleContext *context = self.contentModuleContext;
	if ([context respondsToSelector:@selector(requestExpandModule)]) [context requestExpandModule];
}

- (BOOL)shouldBeginTransitionToExpandedContentModule {
	return YES;
}

@end

@implementation MenzenStatusModule {
	MenzenStatusViewController *_contentViewController;
	CCUIContentModuleContext *_contentModuleContext;
}

- (void)setContentModuleContext:(id)context {
	_contentModuleContext = context;
	_contentViewController.contentModuleContext = context;
}

- (UIViewController<CCUIContentModuleContentViewController> *)contentViewController {
	if (!_contentViewController) {
		_contentViewController = [[MenzenStatusViewController alloc] initWithNibName:nil bundle:nil];
		_contentViewController.contentModuleContext = _contentModuleContext;
	}

	return (UIViewController<CCUIContentModuleContentViewController> *)_contentViewController;
}

- (UIViewController *)backgroundViewController {
	return nil;
}

@end
