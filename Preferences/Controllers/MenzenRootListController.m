#import "MenzenRootListController.h"

// The pane never sees a token: menzend hands it an authorize URL, the web
// sign-in hands back a redirect, and the pane passes it straight to menzend.

// Connecting normally takes a few seconds. Much longer usually means the
// sign-in stopped working without Discord saying so, and signing in again
// fixes it.
static NSTimeInterval const MenzenConnectTimeout = 30;

@interface PSListController (MenzenURL)
- (void)handleURL:(NSDictionary *)url withCompletion:(void (^)(void))completion;
@end

@interface MenzenRootListController : MenzenListController <ASWebAuthenticationPresentationContextProviding>
- (void)settingsChanged;
@end

static PSSpecifier *MenzenSpecifier(NSArray<PSSpecifier *> *specifiers, NSString *identifier) {
	for (PSSpecifier *specifier in specifiers) {
		if ([specifier.identifier isEqualToString:identifier]) return specifier;
	}

	return nil;
}

// Darwin notifications arrive on the main run loop, where the pane observes.
static void MenzenRootSettingsChanged(CFNotificationCenterRef center, void *observer, CFNotificationName name, const void *object, CFDictionaryRef userInfo) {
	[(__bridge MenzenRootListController *)observer settingsChanged];
}

@implementation MenzenRootListController {
	ASWebAuthenticationSession *_session;
	NSDictionary<NSString *, id> *_status;
	BOOL _unreachable;
	BOOL _busy;
	NSString *_message;
	UIRefreshControl *_refreshControl;
	// When the pane first saw menzend connecting, used until menzend says
	// since when (it only does once it has started connecting).
	NSDate *_connectingSeen;
	NSTimer *_connectTimer;
	BOOL _opensConnected;
}

- (NSArray *)specifiers {
	if (!_specifiers) {
		NSMutableArray *specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
		MenzenLocalizeSpecifiers(specifiers);

		if (!_status && !_unreachable) {
			// Not knowing yet, rather than flashing the sign-in.
			specifiers = [NSMutableArray array];
		} else if (!self.signedIn) {
			NSArray *identifiers = @[@"account", @"accountButton", @"otherDevice", @"otherDeviceButton"];
			NSMutableArray *signInSpecifiers = [NSMutableArray array];
			for (NSString *identifier in identifiers) [signInSpecifiers addObject:MenzenSpecifier(specifiers, identifier)];
			specifiers = signInSpecifiers;
		} else {
			[specifiers removeObject:MenzenSpecifier(specifiers, @"otherDevice")];
			[specifiers removeObject:MenzenSpecifier(specifiers, @"otherDeviceButton")];
			NSArray *profileSpecifiers = self.profileSpecifiers;
			[specifiers insertObjects:profileSpecifiers atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, profileSpecifiers.count)]];
		}

		[self applyStatusToSpecifiers:specifiers];
		[self makeMenu:MenzenSpecifier(specifiers, MenzenSettingPauseGrace)];
		[self makeMenu:MenzenSpecifier(specifiers, MenzenSettingStatus)];

		_specifiers = specifiers;
	}

	return _specifiers;
}

- (void)viewDidLoad {
	[super viewDidLoad];
	self.table.separatorStyle = UITableViewCellSeparatorStyleNone;
	[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshStatus) name:MenzenStatusDidChangeNotification object:nil];
	CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge void *)self, MenzenRootSettingsChanged, CFSTR(MenzenSettingsChangedNotification), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
	[self refreshStatus];

	_refreshControl = [UIRefreshControl new];
	[_refreshControl addTarget:self action:@selector(pulledToRefresh) forControlEvents:UIControlEventValueChanged];
	self.table.refreshControl = _refreshControl;
}

- (void)pulledToRefresh {
	__weak typeof(self) weakSelf = self;
	[self.service refreshWithReply:^{
		dispatch_async(dispatch_get_main_queue(), ^{
			typeof(self) strongSelf = weakSelf;
			if (!strongSelf) return;

			[strongSelf->_refreshControl endRefreshing];
			[strongSelf refreshStatus];
		});
	}];
}

- (void)dealloc {
	CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge void *)self, CFSTR(MenzenSettingsChangedNotification), NULL);
	[_session cancel];
	[_connectTimer invalidate];
}

// The Control Center modules change these switches' settings from SpringBoard.
- (void)settingsChanged {
	MenzenSettingsSynchronize();
	[self reloadSpecifierID:@"enabled" animated:NO];
	[self reloadSpecifierID:@"privacy" animated:NO];
}

- (id<MenzenService>)service {
	__weak typeof(self) weakSelf = self;
	return MenzenServiceProxy(^{
		typeof(self) strongSelf = weakSelf;
		if (!strongSelf) return;

		strongSelf->_unreachable = YES;
		strongSelf->_busy = NO;
		[strongSelf->_refreshControl endRefreshing];
		[strongSelf reloadSpecifiers];
	});
}

- (void)refreshStatus {
	__weak typeof(self) weakSelf = self;
	[self.service statusWithReply:^(NSDictionary<NSString *, id> *status) {
		dispatch_async(dispatch_get_main_queue(), ^{
			typeof(self) strongSelf = weakSelf;
			if (!strongSelf) return;

			MenzenRememberStatus(status);
			strongSelf->_status = status;
			strongSelf->_unreachable = NO;
			[strongSelf scheduleConnectTimeout];
			[strongSelf reloadSpecifiers];
			[strongSelf openConnectedIfRequested];
		});
	}];
}

- (void)handleURL:(NSDictionary *)url withCompletion:(void (^)(void))completion {
	NSString *path = [url[@"path"] isKindOfClass:NSString.class] ? url[@"path"] : nil;

	if (![path.pathComponents.firstObject isEqualToString:@"connected"]) {
		[super handleURL:url withCompletion:completion];
		return;
	}

	_opensConnected = YES;
	[self openConnectedIfRequested];
	if (completion) completion();
}

- (void)openConnectedIfRequested {
	if (!_opensConnected || (!_status && !_unreachable)) return;

	_opensConnected = NO;
	PSSpecifier *specifier = [self specifierForID:@"connected"];
	if (!specifier) return;

	MenzenConnectedListController *controller = [MenzenConnectedListController new];
	controller.specifier = specifier;
	controller.rootController = self.rootController;
	controller.parentController = self;
	[self showController:controller animate:NO];
}

- (BOOL)signedIn {
	return [_status[MenzenStatusSignedInKey] boolValue];
}

- (NSDictionary<NSString *, id> *)profile {
	NSDictionary *profile = _status[MenzenStatusProfileKey];
	if ([profile isKindOfClass:NSDictionary.class]) return profile;

	NSString *username = _status[MenzenStatusUsernameKey];

	return username ? @{MenzenProfileUsernameKey: username} : @{};
}

- (BOOL)connecting {
	return self.signedIn && !_unreachable && !_status[MenzenStatusErrorKey] && ![_status[MenzenStatusConnectedKey] boolValue];
}

- (NSTimeInterval)connectingTime {
	NSNumber *since = _status[MenzenStatusConnectingSinceKey];
	NSDate *start = [since isKindOfClass:NSNumber.class] ? [NSDate dateWithTimeIntervalSince1970:since.doubleValue] : _connectingSeen;

	return start ? MAX(-start.timeIntervalSinceNow, 0) : 0;
}

- (void)scheduleConnectTimeout {
	[_connectTimer invalidate];
	_connectTimer = nil;

	if (!self.connecting) {
		_connectingSeen = nil;
		return;
	}

	if (!_connectingSeen) _connectingSeen = NSDate.date;
	NSTimeInterval remaining = MenzenConnectTimeout - self.connectingTime;
	if (remaining <= 0) return;

	__weak typeof(self) weakSelf = self;
	_connectTimer = [NSTimer scheduledTimerWithTimeInterval:remaining repeats:NO block:^(NSTimer *timer) {
		[weakSelf reloadSpecifiers];
	}];
}

- (NSString *)unreachableMessage {
	return MenzenLocalizedString(@"root.menzen_s_background_service_isn_t", @"Menzen's background service isn't running. Try reinstalling Menzen.");
}

- (NSString *)accountFooter {
	if (_message) return _message;
	if (self.signedIn) return [self.profile[MenzenProfileLimitedKey] boolValue] ? MenzenLocalizedString(@"root.sign_out_and_back_in_to", @"Sign out and back in to show your badges, banner and Nitro.") : nil;
	if (_unreachable) return self.unreachableMessage;
	if (!_status) return nil;

	return _status[MenzenStatusErrorKey] ?: MenzenLocalizedString(@"root.if_the_page_doesn_t_load", @"If the page doesn't load, sign in on another device.");
}

- (NSArray<PSSpecifier *> *)profileSpecifiers {
	PSSpecifier *header = [PSSpecifier preferenceSpecifierNamed:nil target:self set:nil get:nil detail:nil cell:PSStaticTextCell edit:nil];
	header.identifier = @"profile";
	[header setProperty:MenzenProfileCell.class forKey:@"cellClass"];
	[header setProperty:self.profile forKey:@"profile"];
	NSDictionary *activity = _status[MenzenStatusActivityKey];
	if ([activity isKindOfClass:NSDictionary.class]) [header setProperty:activity forKey:@"activity"];

	// Problems cover the profile, since it can't be trusted then.
	NSString *error = _status[MenzenStatusErrorKey];

	if (_unreachable) {
		[header setProperty:self.unreachableMessage forKey:@"overlay"];
	} else if (error) {
		[header setProperty:error forKey:@"overlay"];
	} else if ([_status[MenzenStatusPublishErrorKey] isKindOfClass:NSString.class]) {
		[header setProperty:[NSString stringWithFormat:MenzenLocalizedString(@"root.discord_didn_t_accept_the_activity_x", @"Discord didn't accept the activity: %@"), _status[MenzenStatusPublishErrorKey]] forKey:@"overlay"];
	} else if (self.connecting && self.connectingTime >= MenzenConnectTimeout) {
		[header setProperty:MenzenLocalizedString(@"root.discord_isn_t_connecting_sign_out", @"Discord isn't connecting. If you're online, sign out and sign in again.") forKey:@"overlay"];
	} else if (self.connecting) {
		[header setProperty:MenzenLocalizedString(@"root.connecting_to_discord", @"Connecting to Discord…") forKey:@"overlay"];
		[header setProperty:@YES forKey:@"overlayBusy"];
	}

	PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
	// Discord may report its own status as offline to an invisible account.
	BOOL invisible = [@[@"invisible", @"offline"] containsObject:self.profile[MenzenProfileStatusKey] ?: @""];
	NSString *footer;

	if (activity && invisible) footer = MenzenLocalizedString(@"root.your_discord_status_is_invisible", @"Your Discord status is Invisible, so no one else can see this activity.");
	else if ([_status[MenzenStatusImageMissingKey] boolValue]) footer = MenzenLocalizedString(@"root.discord_couldn_t_download_the_picture", @"Discord couldn't download the picture, so your profile shows the activity without it. Some sites don't let Discord download their images. Menzen tries again every 5 minutes.");

	if (footer && ![header propertyForKey:@"overlay"]) [group setProperty:footer forKey:@"footerText"];

	return @[group, header];
}

- (BOOL)isSelfSizingRowAtIndexPath:(NSIndexPath *)indexPath {
	return [[self specifierAtIndexPath:indexPath].identifier isEqualToString:@"profile"];
}

// Preferences only loads validValues and validTitles into list cells'
// specifiers, so they're read from the plist's entries.
- (void)makeMenu:(PSSpecifier *)specifier {
	NSArray *values = [specifier propertyForKey:@"validValues"];
	NSArray *titles = [specifier propertyForKey:@"validTitles"];
	NSArray *keys = [specifier propertyForKey:@"validTitlesKeys"];
	if (![values isKindOfClass:NSArray.class] || ![titles isKindOfClass:NSArray.class] || titles.count != values.count) return;

	BOOL localized = [keys isKindOfClass:NSArray.class] && keys.count == titles.count;
	NSMutableArray *choices = [NSMutableArray array];
	[values enumerateObjectsUsingBlock:^(id value, NSUInteger index, BOOL *stop) {
		[choices addObject:@[value, localized ? MenzenLocalizedString(keys[index], titles[index]) : titles[index]]];
	}];

	[specifier setProperty:choices forKey:@"choices"];
	[specifier setProperty:[self readPreferenceValue:specifier] forKey:@"choice"];
	[specifier setProperty:MenzenChoiceCell.class forKey:@"cellClass"];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
	if ([self isSelfSizingRowAtIndexPath:indexPath]) return UITableViewAutomaticDimension;

	return [super tableView:tableView heightForRowAtIndexPath:indexPath];
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForRowAtIndexPath:(NSIndexPath *)indexPath {
	if ([self isSelfSizingRowAtIndexPath:indexPath]) return 400;

	return [super tableView:tableView estimatedHeightForRowAtIndexPath:indexPath];
}

- (void)applyStatusToSpecifiers:(NSArray<PSSpecifier *> *)specifiers {
	[MenzenSpecifier(specifiers, @"account") setProperty:self.accountFooter forKey:@"footerText"];

	PSSpecifier *button = MenzenSpecifier(specifiers, @"accountButton");

	if (_busy) {
		button.name = MenzenLocalizedString(@"root.signing_in", @"Signing In…");
	} else {
		button.name = self.signedIn ? MenzenLocalizedString(@"root.sign_out", @"Sign Out") : MenzenLocalizedString(@"root.sign_in_with_discord", @"Sign In with Discord");
	}

	BOOL enabled = !_busy && !_unreachable && _status;
	[button setProperty:@(enabled) forKey:@"enabled"];
	if (self.signedIn && !_busy) [button setProperty:MenzenDestructiveButtonCell.class forKey:@"cellClass"];
	[MenzenSpecifier(specifiers, @"otherDeviceButton") setProperty:@(enabled) forKey:@"enabled"];

	[MenzenSpecifier(specifiers, @"resetButton") setProperty:MenzenDestructiveButtonCell.class forKey:@"cellClass"];
}

- (void)accountButtonTapped {
	if (_busy) return;

	if (self.signedIn) {
		[self confirmSignOut];
	} else {
		[self signIn];
	}
}

- (void)signIn {
	_busy = YES;
	_message = nil;
	[self reloadSpecifiers];

	__weak typeof(self) weakSelf = self;
	[self.service beginSignInWithReply:^(NSURL *authorizeURL) {
		dispatch_async(dispatch_get_main_queue(), ^{
			typeof(self) strongSelf = weakSelf;
			if (!strongSelf) return;

			if (authorizeURL) {
				[strongSelf presentSignInWithURL:authorizeURL];
			} else {
				[strongSelf finishWithMessage:MenzenLocalizedString(@"common.menzen_couldn_t_start_the_sign", @"Menzen couldn't start the sign-in. Try again.")];
			}
		});
	}];
}

- (void)otherDeviceButtonTapped {
	if (_busy || self.signedIn) return;

	_busy = YES;
	_message = nil;
	[self reloadSpecifiers];

	MenzenOtherDeviceSignInController *controller = [MenzenOtherDeviceSignInController new];
	__weak typeof(self) weakSelf = self;
	controller.completion = ^{
		[weakSelf finishWithMessage:nil];
	};

	UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:controller];
	navigation.modalPresentationStyle = UIModalPresentationFormSheet;
	[self presentViewController:navigation animated:YES completion:nil];
}

- (void)presentSignInWithURL:(NSURL *)authorizeURL {
	__weak typeof(self) weakSelf = self;
	_session = [[ASWebAuthenticationSession alloc] initWithURL:authorizeURL callbackURLScheme:MenzenCallbackScheme() completionHandler:^(NSURL *callbackURL, NSError *error) {
		dispatch_async(dispatch_get_main_queue(), ^{
			typeof(self) strongSelf = weakSelf;
			if (!strongSelf) return;

			strongSelf->_session = nil;

			if (!callbackURL) {
				BOOL cancelled = [error.domain isEqualToString:ASWebAuthenticationSessionErrorDomain] && error.code == ASWebAuthenticationSessionErrorCodeCanceledLogin;
				[strongSelf finishWithMessage:cancelled ? nil : MenzenLocalizedString(@"root.the_sign_in_page_couldn_t", @"The sign-in page couldn't be opened. Try again.")];

				return;
			}

			[strongSelf.service finishSignInWithCallbackURL:callbackURL reply:^(NSString *message) {
				dispatch_async(dispatch_get_main_queue(), ^{
					[weakSelf finishWithMessage:message];
				});
			}];
		});
	}];

	_session.presentationContextProvider = self;
	// Share Safari's cookies, so someone signed in to Discord there only has
	// to approve.
	_session.prefersEphemeralWebBrowserSession = NO;

	if (![_session start]) {
		_session = nil;
		[self finishWithMessage:MenzenLocalizedString(@"root.the_sign_in_page_couldn_t", @"The sign-in page couldn't be opened. Try again.")];
	}
}

- (void)finishWithMessage:(NSString *)message {
	_busy = NO;
	_message = message;
	[self reloadSpecifiers];
	[self refreshStatus];
}

- (NSString *)messageForSignOutResult:(MenzenSignOutResult)result {
	switch (result) {
		case MenzenSignOutDone:
			return nil;
		case MenzenSignOutNotRevoked:
			return MenzenLocalizedString(@"root.signed_out_on_this_device_but", @"Signed out on this device, but Discord couldn't be reached. To end the sign-in there too, remove Menzen under Authorized Apps in Discord's settings.");
		default:
			return MenzenLocalizedString(@"root.menzen_couldn_t_delete_the_sign", @"Menzen couldn't delete the sign-in from this device, so it may come back after a restart. Sign out again, or remove Menzen under Authorized Apps in Discord's settings.");
	}
}

- (void)confirmSignOut {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:MenzenLocalizedString(@"root.sign_out_of_discord", @"Sign Out of Discord?") message:MenzenLocalizedString(@"root.menzen_will_stop_showing_your", @"Menzen will stop showing your activity on Discord.") preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:MenzenLocalizedString(@"common.cancel", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
	__weak typeof(self) weakSelf = self;
	[alert addAction:[UIAlertAction actionWithTitle:MenzenLocalizedString(@"root.sign_out", @"Sign Out") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
		[weakSelf.service signOutWithReply:^(MenzenSignOutResult result) {
			dispatch_async(dispatch_get_main_queue(), ^{
				[weakSelf finishWithMessage:[weakSelf messageForSignOutResult:result]];
			});
		}];
	}]];

	[self presentViewController:alert animated:YES completion:nil];
}

// Every setting goes back to its default. The account isn't a setting: its
// tokens are in menzend's keychain, so this keeps Menzen signed in. The
// custom activity presets are the user's own writing, so they stay too.
- (void)confirmReset {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:MenzenLocalizedString(@"root.reset_settings_question", @"Reset Settings?") message:MenzenLocalizedString(@"root.every_setting_goes_back_to_its", @"Every setting goes back to its default. You stay signed in, and your custom activity presets are kept.") preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:MenzenLocalizedString(@"common.cancel", @"Cancel") style:UIAlertActionStyleCancel handler:nil]];
	__weak typeof(self) weakSelf = self;
	[alert addAction:[UIAlertAction actionWithTitle:MenzenLocalizedString(@"root.reset", @"Reset") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
		[weakSelf resetSettings];
	}]];

	[self presentViewController:alert animated:YES completion:nil];
}

// menzend keeps the Connected Apps lists, and turns off every allowed app.
- (void)resetSettings {
	[self.service disallowConnectedAppsWithReply:^{}];

	CFStringRef domain = (__bridge CFStringRef)MenzenSettingsDomain;
	NSMutableArray *keys = [CFBridgingRelease(CFPreferencesCopyKeyList(domain, MenzenSettingsUser(), kCFPreferencesAnyHost)) mutableCopy];
	[keys removeObjectsInArray:@[MenzenSettingCustomPresets, MenzenSettingConnectedApps, MenzenSettingConnectedAllowed, MenzenSettingConnectedRequests]];
	if (keys.count) CFPreferencesSetMultiple(NULL, (__bridge CFArrayRef)keys, domain, MenzenSettingsUser(), kCFPreferencesAnyHost);
	CFPreferencesSynchronize(domain, MenzenSettingsUser(), kCFPreferencesAnyHost);
	MenzenPostDarwinNotification(CFSTR(MenzenSettingsChangedNotification));
	[self reloadSpecifiers];
}

- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session {
	return self.view.window;
}

@end
