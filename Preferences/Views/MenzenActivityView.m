#import "MenzenActivityView.h"

static CGFloat const MenzenArtworkSize = 80;
static CGFloat const MenzenSmallImageSize = 28;

static NSString *MenzenTimeText(NSTimeInterval seconds, BOOL padMinutes) {
	long total = (long)MAX(0, floor(seconds));
	if (total >= 3600) return [NSString stringWithFormat:@"%ld:%02ld:%02ld", total / 3600, total / 60 % 60, total % 60];

	return [NSString stringWithFormat:padMinutes ? @"%02ld:%02ld" : @"%ld:%02ld", total / 60, total % 60];
}

static NSAttributedString *MenzenElapsedText(NSTimeInterval seconds, NSString *kind) {
	NSString *time = MenzenTimeText(seconds, NO);
	UIColor *green = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
		return MenzenColorFromRGB(traits.userInterfaceStyle == UIUserInterfaceStyleDark ? 0x2DC770 : 0x248046);
	}];

	UIFont *font = [UIFont monospacedSystemFontOfSize:[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline].pointSize weight:UIFontWeightRegular];
	NSMutableAttributedString *text = [NSMutableAttributedString new];
	UIImage *icon = [UIImage systemImageNamed:MenzenActivitySymbolName(kind) withConfiguration:[UIImageSymbolConfiguration configurationWithFont:font]];

	if (icon) {
		NSTextAttachment *attachment = [NSTextAttachment new];
		attachment.image = [icon imageWithTintColor:green renderingMode:UIImageRenderingModeAlwaysOriginal];
		[text appendAttributedString:[NSAttributedString attributedStringWithAttachment:attachment]];
		[text appendAttributedString:[[NSAttributedString alloc] initWithString:@" "]];
	}

	[text appendAttributedString:[[NSAttributedString alloc] initWithString:time attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: green}]];
	return text;
}

static UILabel *MenzenLabel(UIFontTextStyle style, UIFontDescriptorSymbolicTraits traits, UIColor *color) {
	UILabel *label = [UILabel new];
	UIFontDescriptor *descriptor = [UIFontDescriptor preferredFontDescriptorWithTextStyle:style];
	label.font = [UIFont fontWithDescriptor:[descriptor fontDescriptorWithSymbolicTraits:traits] size:0];
	label.textColor = color;

	return label;
}

@implementation MenzenActivityView {
	UILabel *_headerLabel;
	UIImageView *_artworkView;
	UIImageView *_smallImageView;
	UILabel *_nameLabel;
	UILabel *_detailsLabel;
	UILabel *_stateLabel;
	UILabel *_largeTextLabel;
	UIStackView *_progressRow;
	UILabel *_elapsedLabel;
	UIProgressView *_progressView;
	UILabel *_durationLabel;
	UIStackView *_card;
	UIStackView *_buttons;
	UILabel *_emptyLabel;
	NSDate *_start;
	NSDate *_end;
	NSDate *_paused;
	NSTimer *_timer;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if ((self = [super initWithFrame:frame])) {
		self.backgroundColor = UIColor.systemGroupedBackgroundColor;
		self.layer.cornerRadius = 12;
		self.layer.borderWidth = 1;

		_headerLabel = MenzenLabel(UIFontTextStyleFootnote, UIFontDescriptorTraitBold, UIColor.secondaryLabelColor);

		_artworkView = [UIImageView new];
		_artworkView.contentMode = UIViewContentModeScaleAspectFill;
		_artworkView.clipsToBounds = YES;
		_artworkView.layer.cornerRadius = 8;
		_artworkView.backgroundColor = UIColor.tertiarySystemFillColor;
		_artworkView.translatesAutoresizingMaskIntoConstraints = NO;

		_smallImageView = [UIImageView new];
		_smallImageView.contentMode = UIViewContentModeScaleAspectFill;
		_smallImageView.clipsToBounds = YES;
		_smallImageView.layer.cornerRadius = MenzenSmallImageSize / 2;
		_smallImageView.layer.borderWidth = 2;
		_smallImageView.backgroundColor = UIColor.tertiarySystemFillColor;
		_smallImageView.translatesAutoresizingMaskIntoConstraints = NO;

		_nameLabel = MenzenLabel(UIFontTextStyleHeadline, 0, UIColor.labelColor);
		_detailsLabel = MenzenLabel(UIFontTextStyleHeadline, 0, UIColor.labelColor);
		_stateLabel = MenzenLabel(UIFontTextStyleSubheadline, 0, UIColor.labelColor);
		_largeTextLabel = MenzenLabel(UIFontTextStyleSubheadline, 0, UIColor.secondaryLabelColor);

		UIFont *timeFont = [UIFont monospacedDigitSystemFontOfSize:[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1].pointSize weight:UIFontWeightRegular];

		_elapsedLabel = MenzenLabel(UIFontTextStyleCaption1, 0, UIColor.secondaryLabelColor);
		_elapsedLabel.font = timeFont;

		_durationLabel = MenzenLabel(UIFontTextStyleCaption1, 0, UIColor.secondaryLabelColor);
		_durationLabel.font = timeFont;

		_progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
		_progressView.progressTintColor = UIColor.labelColor;

		for (UILabel *label in @[_elapsedLabel, _durationLabel]) {
			[label setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
			[label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
		}

		_progressRow = [[UIStackView alloc] initWithArrangedSubviews:@[_elapsedLabel, _progressView, _durationLabel]];
		_progressRow.spacing = 8;
		_progressRow.alignment = UIStackViewAlignmentCenter;

		UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, _detailsLabel, _stateLabel, _largeTextLabel, _progressRow]];
		text.axis = UILayoutConstraintAxisVertical;
		text.spacing = 2;
		[text setCustomSpacing:6 afterView:_largeTextLabel];

		UIStackView *body = [[UIStackView alloc] initWithArrangedSubviews:@[_artworkView, text]];
		body.spacing = 12;
		body.alignment = UIStackViewAlignmentCenter;

		_buttons = [UIStackView new];
		_buttons.axis = UILayoutConstraintAxisVertical;
		_buttons.spacing = 8;

		_card = [[UIStackView alloc] initWithArrangedSubviews:@[_headerLabel, body, _buttons]];
		_card.axis = UILayoutConstraintAxisVertical;
		_card.spacing = 10;

		_emptyLabel = MenzenLabel(UIFontTextStyleSubheadline, 0, UIColor.secondaryLabelColor);
		_emptyLabel.numberOfLines = 0;
		_emptyLabel.text = MenzenLocalizedString(@"activity.nothing_is_showing_right_now_open", @"Nothing is showing right now. Open a game or play something in a supported app, and it shows here and on your profile.");

		UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[_card, _emptyLabel]];
		content.axis = UILayoutConstraintAxisVertical;
		content.translatesAutoresizingMaskIntoConstraints = NO;
		[self addSubview:content];
		[self addSubview:_smallImageView];

		[NSLayoutConstraint activateConstraints:@[
			[content.topAnchor constraintEqualToAnchor:self.topAnchor constant:12],
			[content.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12],
			[content.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
			[content.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-12],
			[_artworkView.widthAnchor constraintEqualToConstant:MenzenArtworkSize],
			[_artworkView.heightAnchor constraintEqualToConstant:MenzenArtworkSize],
			[_smallImageView.widthAnchor constraintEqualToConstant:MenzenSmallImageSize],
			[_smallImageView.heightAnchor constraintEqualToConstant:MenzenSmallImageSize],
			[_smallImageView.centerXAnchor constraintEqualToAnchor:_artworkView.trailingAnchor constant:-4],
			[_smallImageView.centerYAnchor constraintEqualToAnchor:_artworkView.bottomAnchor constant:-4],
		]];
	}

	return self;
}

- (void)layoutSubviews {
	[super layoutSubviews];
	// Cuts the picture out of the cover, in the card's colour (CGColors don't
	// follow dark mode by themselves).
	_smallImageView.layer.borderColor = [self.backgroundColor resolvedColorWithTraitCollection:self.traitCollection].CGColor;
	self.layer.borderColor = [UIColor.separatorColor resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}

- (void)setActivity:(NSDictionary<NSString *, id> *)activity {
	_activity = [activity copy];
	_card.hidden = !activity;
	_emptyLabel.hidden = !!activity;
	_smallImageView.hidden = YES;

	if (!activity) {
		_start = nil;
		[self updateTimer];

		return;
	}

	// Without a name, Discord uses the application's.
	NSString *name = [activity[MenzenActivityNameKey] length] ? activity[MenzenActivityNameKey] : @"Menzen";
	NSString *kind = activity[MenzenActivityKindKey];
	// Discord heads a game with just "Playing" and puts its name above the
	// details.
	BOOL playing = [kind isEqualToString:@"playing"];
	BOOL watching = [kind isEqualToString:@"watching"];
	// Without details or state, Discord moves the name out of the header too.
	BOOL nameOnly = !playing && ![activity[MenzenActivityDetailsKey] length] && ![activity[MenzenActivityStateKey] length];
	NSString *format = watching ? MenzenLocalizedString(@"activity.watching_x", @"Watching %@") : MenzenLocalizedString(@"activity.listening_to_x", @"Listening to %@");

	if (playing) {
		_headerLabel.text = MenzenLocalizedString(@"common.playing", @"Playing");
	} else if (nameOnly) {
		_headerLabel.text = watching ? MenzenLocalizedString(@"activity.watching", @"Watching") : MenzenLocalizedString(@"activity.listening_to", @"Listening to");
	} else {
		_headerLabel.text = [NSString stringWithFormat:format, name];
	}

	_nameLabel.text = name;
	_nameLabel.hidden = !playing && !nameOnly;

	_detailsLabel.text = activity[MenzenActivityDetailsKey];
	_detailsLabel.font = playing ? _stateLabel.font : _nameLabel.font;
	_detailsLabel.hidden = !_detailsLabel.text.length;

	_stateLabel.text = activity[MenzenActivityStateKey];
	NSInteger partySize = [activity[MenzenActivityPartySizeKey] integerValue], partyMax = [activity[MenzenActivityPartyMaxKey] integerValue];

	if (partySize > 0) {
		NSString *party = partyMax > 0 ? [NSString stringWithFormat:MenzenLocalizedString(@"activity.party_x_of_y", @"(%ld of %ld)"), (long)partySize, (long)partyMax] : [NSString stringWithFormat:@"(%ld)", (long)partySize];
		_stateLabel.text = _stateLabel.text.length ? [NSString stringWithFormat:@"%@ %@", _stateLabel.text, party] : party;
	}

	_stateLabel.hidden = !_stateLabel.text.length;
	// Discord doesn't show it as a line for games.
	_largeTextLabel.text = playing ? nil : activity[MenzenActivityLargeTextKey];
	_largeTextLabel.hidden = !_largeTextLabel.text.length;

	NSString *imageURL = activity[MenzenActivityImageURLKey];
	_artworkView.hidden = !imageURL;
	MenzenSetImage(_artworkView, imageURL);
	NSString *smallImageURL = imageURL ? activity[MenzenActivitySmallImageURLKey] : nil;
	_smallImageView.hidden = !smallImageURL;
	MenzenSetImage(_smallImageView, smallImageURL);

	[self setButtons:activity[MenzenActivityButtonsKey]];

	NSNumber *start = activity[MenzenActivityStartKey];
	NSNumber *end = activity[MenzenActivityEndKey];
	_start = start ? [NSDate dateWithTimeIntervalSince1970:start.doubleValue] : nil;
	_end = end ? [NSDate dateWithTimeIntervalSince1970:end.doubleValue] : nil;

	NSNumber *paused = activity[MenzenActivityPausedKey];
	_paused = paused ? [NSDate dateWithTimeIntervalSince1970:paused.doubleValue] : nil;
	// Without an end, Discord shows only the time elapsed.
	_progressRow.hidden = !_start;
	_progressView.hidden = !_end;
	_durationLabel.hidden = !_end;
	[self updateProgress];
	[self updateTimer];
}

- (void)setButtons:(NSArray<NSArray<NSString *> *> *)buttons {
	for (UIView *view in _buttons.arrangedSubviews) [view removeFromSuperview];

	for (NSArray<NSString *> *button in [buttons isKindOfClass:NSArray.class] ? buttons : @[]) {
		if (![button isKindOfClass:NSArray.class] || ![button.firstObject isKindOfClass:NSString.class]) continue;

		UILabel *label = MenzenLabel(UIFontTextStyleSubheadline, UIFontDescriptorTraitBold, UIColor.labelColor);
		label.text = button.firstObject;
		label.textAlignment = NSTextAlignmentCenter;
		label.backgroundColor = UIColor.tertiarySystemFillColor;
		label.layer.cornerRadius = 8;
		label.clipsToBounds = YES;
		[label.heightAnchor constraintEqualToConstant:34].active = YES;
		[_buttons addArrangedSubview:label];
	}

	_buttons.hidden = !_buttons.arrangedSubviews.count;
}

// Discord counts up from the start date; paused activities have none.
- (void)updateProgress {
	if (!_start) return;

	if (!_end) {
		_elapsedLabel.attributedText = MenzenElapsedText([_paused ?: NSDate.date timeIntervalSinceDate:_start], _activity[MenzenActivityKindKey]);
		return;
	}

	NSTimeInterval duration = [_end timeIntervalSinceDate:_start];
	NSTimeInterval elapsed = MIN(MAX([_paused ?: NSDate.date timeIntervalSinceDate:_start], 0), duration);
	_elapsedLabel.text = MenzenTimeText(elapsed, YES);
	_durationLabel.text = MenzenTimeText(duration, YES);
	_progressView.progress = duration > 0 ? elapsed / duration : 0;
}

- (void)updateTimer {
	BOOL needsTimer = self.window && _start && !_paused;
	if (needsTimer == !!_timer) return;

	[_timer invalidate];
	_timer = nil;
	if (!needsTimer) return;

	__weak typeof(self) weakSelf = self;
	_timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
		[weakSelf updateProgress];
	}];
}

- (void)didMoveToWindow {
	[super didMoveToWindow];
	[self updateTimer];
}

- (void)dealloc {
	[_timer invalidate];
}

@end
