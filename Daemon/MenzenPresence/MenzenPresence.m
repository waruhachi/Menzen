#import "MenzenPresence.h"

// Pausing briefly, skipping around, a look at the app switcher or a quick
// reply in another app shouldn't flicker the status.
static NSTimeInterval const MenzenDefaultStopGrace = 10;

static NSTimeInterval MenzenStopGrace(void) {
	return MenzenSettingDouble(MenzenSettingPauseGrace, MenzenDefaultStopGrace);
}

static BOOL MenzenSourceEnabled(NSString *bundleIdentifier) {
	if (!bundleIdentifier.length || !MenzenSettingBool(MenzenSettingEnabled, YES)) return NO;
	if (!MenzenProviderForBundleIdentifier(bundleIdentifier)) return MenzenSettingBool(MenzenSettingOtherApps, NO) && !MenzenIsChatApp(bundleIdentifier) && !MenzenIsBrowserApp(bundleIdentifier);

	return MenzenSettingBool([MenzenSettingSourcePrefix stringByAppendingString:bundleIdentifier], YES);
}

static BOOL MenzenGameEnabled(NSString *bundleIdentifier) {
	if (!MenzenSettingBool(MenzenSettingEnabled, YES)) return NO;

	return MenzenSettingBool([MenzenSettingGamePrefix stringByAppendingString:bundleIdentifier], YES);
}

@implementation MenzenPresence {
	MenzenDiscord *_discord;
	MenzenAppCatalog *_appCatalog;
	MenzenActivity *_media;
	MenzenActivity *_connected;
	NSArray<NSString *> *_visibleApps;
	NSString *_game;
	NSDate *_gameStart;
	BOOL _gameLeft;
	NSUInteger _gameEndGeneration;
	MenzenTrack *_lastTrack;
	MenzenTrack *_lastPlayed;
	NSDate *_lastPlayedStopped;
	// The last game, custom or connected activity shown, for the preview when
	// it came after the last song.
	MenzenActivity *_lastOther;
	NSDate *_lastOtherEnded;
	BOOL _lastWasOther;
	BOOL _clearPending;
	NSUInteger _clearGeneration;
	BOOL _doNotDisturb;
	// The apps the media and connected activities come from, for their status.
	NSString *_mediaApp;
	NSString *_connectedApp;
}

- (instancetype)initWithDiscord:(MenzenDiscord *)discord appCatalog:(MenzenAppCatalog *)appCatalog {
	if ((self = [super init])) {
		_discord = discord;
		_appCatalog = appCatalog;
		if ([self customActivity]) [self publish];
	}

	return self;
}

- (MenzenActivity *)customActivity {
	if (!MenzenSettingBool(MenzenSettingEnabled, YES) || !MenzenSettingBool(MenzenSettingCustom, NO)) return nil;

	NSDictionary *preset = MenzenCustomPreset(MenzenSettingString(MenzenSettingCustomPreset, nil));
	if (!preset) return nil;

	MenzenActivity *activity = [MenzenActivity new];
	NSString *kind = MenzenPresetKind(preset);
	activity.kind = [kind isEqualToString:@"listening"] ? MenzenActivityKindListening : [kind isEqualToString:@"watching"] ? MenzenActivityKindWatching
																														   : MenzenActivityKindPlaying;
	activity.statusDisplay = MenzenStatusDisplayName;
	// Without a name, Discord uses the application's: "Menzen".
	activity.name = MenzenPresetString(preset, MenzenPresetNameKey);
	NSString *largeImage = MenzenPresetString(preset, MenzenPresetLargeImageKey);
	if (MenzenCustomURLIsAllowed(largeImage)) activity.largeImageURL = largeImage;
	if (MenzenSettingBool(MenzenSettingPrivacy, NO)) return activity;

	activity.details = MenzenPresetString(preset, MenzenPresetDetailsKey);
	activity.state = MenzenPresetString(preset, MenzenPresetStateKey);
	MenzenApplyMemberList(activity);
	activity.buttons = MenzenPresetButtons(preset);
	NSInteger partySize, partyMax;
	MenzenPresetParty(preset, &partySize, &partyMax);
	activity.partySize = partySize;
	activity.partyMax = partyMax;
	// Discord only shows the texts and the small picture with a big one.
	if (activity.largeImageURL) {
		activity.largeText = MenzenPresetString(preset, MenzenPresetLargeTextKey);
		NSString *smallImage = MenzenPresetString(preset, MenzenPresetSmallImageKey);

		if (MenzenCustomURLIsAllowed(smallImage)) {
			activity.smallImageURL = smallImage;
			activity.smallText = MenzenPresetString(preset, MenzenPresetSmallTextKey);
		}
	}

	NSDate *start = MenzenSettingValue(MenzenSettingCustomStart);
	if (MenzenPresetShowsTimer(preset) && [start isKindOfClass:NSDate.class]) activity.startDate = start;

	return activity;
}

- (MenzenActivity *)activityForSource:(NSString *)source {
	if ([source isEqualToString:MenzenSourceCustom]) return [self customActivity];
	if ([source isEqualToString:MenzenSourceConnected]) return MenzenSettingBool(MenzenSettingEnabled, YES) ? _connected : nil;
	if ([source isEqualToString:MenzenSourceGames]) return _game ? [self activityForGame:_game] : nil;

	return _media;
}

- (void)publish {
	MenzenActivity *activity;
	NSString *shown;

	for (NSString *source in MenzenPriority()) {
		activity = [self activityForSource:source];

		if (activity) {
			shown = source;
			break;
		}
	}

	[_discord setActivity:activity];
	[self updateStatus:shown];

	if (activity && ![shown isEqualToString:MenzenSourceMedia]) {
		_lastOther = activity;
		_lastOtherEnded = nil;
		_lastWasOther = YES;
	} else if (activity) {
		_lastWasOther = NO;
	} else if (_lastWasOther && !_lastOtherEnded) {
		_lastOtherEnded = NSDate.date;
	}

	[self updatePreview];
}

// The preset's or app's own status comes first, then Do Not Disturb, then
// the one for every activity.
- (void)updateStatus:(NSString *)shown {
	NSString *status;

	if (shown && MenzenSettingBool(MenzenSettingEnabled, YES)) {
		if ([shown isEqualToString:MenzenSourceCustom]) status = MenzenPresetStatus(MenzenCustomPreset(MenzenSettingString(MenzenSettingCustomPreset, nil)));
		else status = MenzenAppStatus([self appForSource:shown]);

		if (!status && _doNotDisturb && MenzenSettingBool(MenzenSettingSyncDoNotDisturb, NO)) status = @"dnd";
		if (!status) status = MenzenStatusValue(MenzenSettingValue(MenzenSettingStatus));
	}

	[_discord setStatusOverride:status];
}

- (NSString *)appForSource:(NSString *)source {
	if ([source isEqualToString:MenzenSourceConnected]) return _connectedApp;
	if ([source isEqualToString:MenzenSourceGames]) return _game;
	if ([source isEqualToString:MenzenSourceMedia]) return _mediaApp;

	return nil;
}

- (void)setDoNotDisturb:(BOOL)active {
	_doNotDisturb = active;
	[self publish];
}

- (void)showMedia:(MenzenActivity *)activity {
	_media = activity;
	[self publish];
}

- (void)setConnectedActivity:(MenzenActivity *)activity app:(NSString *)identifier {
	_connected = activity;
	_connectedApp = identifier;
	[self publish];
}

- (void)cancelClear {
	_clearGeneration++;
	_clearPending = NO;
}

- (void)updatePreviewWithTrack:(MenzenTrack *)track {
	if (MenzenTrackIsShowable(track)) {
		_lastPlayed = track;
		_lastPlayedStopped = nil;
	} else if (!track && !_lastPlayedStopped) {
		_lastPlayedStopped = NSDate.date;
	}

	[self updatePreview];
}

// The settings' previews show what's on Discord, or what was last, a song as
// the settings would show it.
- (void)updatePreview {
	if (_lastWasOther) {
		[_discord setPreviewActivity:_lastOther pausedDate:_lastOtherEnded];
		return;
	}

	NSDate *pausedDate;
	MenzenActivity *preview = _lastPlayed ? MenzenPreviewForTrack(_lastPlayed, [_appCatalog iconURLForApp:_lastPlayed.bundleIdentifier], _lastPlayedStopped, &pausedDate) : nil;
	[_discord setPreviewActivity:preview pausedDate:pausedDate];
}

- (void)handleTrack:(MenzenTrack *)track {
	_lastTrack = track;
	[self updatePreviewWithTrack:track];

	if (!track || !MenzenSourceEnabled(track.bundleIdentifier)) {
		[self cancelClear];
		if (_media) [self showMedia:nil];

		return;
	}

	_mediaApp = track.bundleIdentifier;
	MenzenActivity *activity = MenzenActivityForTrack(track, [_appCatalog iconURLForApp:track.bundleIdentifier]);
	// A live stream has no duration or position: its clock counts from when
	// it first showed, not from each update.
	if (track.duration <= 0 && activity.startDate && !activity.endDate && _media.startDate && !_media.endDate && [_media.details isEqualToString:activity.details]) activity.startDate = _media.startDate;

	if (track.playing && activity) {
		[self cancelClear];
		if (_gameLeft) [self endGame];
		[self showMedia:activity];

		return;
	}

	if (_media) [self showPaused:activity];
}

- (void)showPaused:(MenzenActivity *)activity {
	NSTimeInterval grace = MenzenStopGrace();

	if (grace == 0) {
		[self cancelClear];
		[self showMedia:nil];

		return;
	}

	if (activity) {
		[self showMedia:activity];
	} else if (_media.startDate) {
		MenzenActivity *paused = [_media copy];
		paused.startDate = nil;
		paused.endDate = nil;
		[self showMedia:paused];
	}

	if (_clearPending || grace < 0) return;

	_clearPending = YES;
	NSUInteger generation = ++_clearGeneration;
	__weak typeof(self) weakSelf = self;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(grace * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		typeof(self) strongSelf = weakSelf;
		if (!strongSelf || generation != strongSelf->_clearGeneration) return;

		strongSelf->_clearPending = NO;
		[strongSelf showMedia:nil];
	});
}

- (void)handleVisibleApps:(NSArray<NSString *> *)visibleApps {
	_visibleApps = visibleApps;
	[self updateGame];
}

- (void)appCatalogChanged {
	[self updateGame];
}

- (void)updateGame {
	NSString *game;

	for (NSString *bundleIdentifier in _visibleApps) {
		if ([_appCatalog isGame:bundleIdentifier] && MenzenGameEnabled(bundleIdentifier)) {
			game = bundleIdentifier;
			break;
		}
	}

	if (game) {
		_gameEndGeneration++;
		_gameLeft = NO;

		if (![game isEqualToString:_game]) {
			_game = game;
			_gameStart = NSDate.date;
		}

		[self publish];

		return;
	}

	if (!_game) return;

	NSTimeInterval grace = MenzenStopGrace();

	if (!MenzenGameEnabled(_game) || grace == 0) {
		[self endGame];
		return;
	}

	// Left: it stays for the grace period, or with a negative one until
	// something else takes over. Other apps coming and going don't restart it.
	if (_gameLeft) return;

	_gameLeft = YES;
	NSUInteger generation = ++_gameEndGeneration;
	if (grace < 0) return;

	__weak typeof(self) weakSelf = self;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(grace * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		typeof(self) strongSelf = weakSelf;
		if (strongSelf && generation == strongSelf->_gameEndGeneration) [strongSelf endGame];
	});
}

- (MenzenActivity *)activityForGame:(NSString *)bundleIdentifier {
	MenzenActivity *activity = [MenzenActivity new];
	activity.kind = MenzenActivityKindPlaying;
	activity.statusDisplay = MenzenStatusDisplayName;
	activity.name = MenzenAppName(bundleIdentifier);
	// Without one, Discord shows Menzen's icon.
	activity.largeImageURL = [_appCatalog iconURLForApp:bundleIdentifier];
	if (MenzenAppIsPrivate(bundleIdentifier)) return activity;

	activity.startDate = _gameStart;

	if (activity.largeImageURL) {
		activity.largeText = activity.name;
		if (MenzenSettingBool(MenzenSettingLinks, YES)) activity.largeURL = [_appCatalog storeURLForApp:bundleIdentifier];
	}

	return activity;
}

- (void)endGame {
	_game = nil;
	_gameStart = nil;
	_gameLeft = NO;
	_gameEndGeneration++;
	[self publish];
}

- (void)settingsChanged {
	[self cancelClear];
	_gameLeft = NO;
	[self updateGame];
	[self handleTrack:_lastTrack];
	[self publish];
}

@end
