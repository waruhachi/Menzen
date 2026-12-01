#import <Foundation/Foundation.h>
#import <pwd.h>
#import <unistd.h>

#import "../Shared/MenzenService.h"
#import "../Shared/MenzenSettings.h"
#import "../Shared/MenzenThrottle.h"
#import "../Shared/MenzenTrackExtras.h"
#import "MenzenApps/MenzenAppCatalog.h"
#import "MenzenApps/MenzenAppChecker.h"
#import "MenzenConnectedApps/MenzenConnectedListener.h"
#import "MenzenDiscord/MenzenDiscord.h"
#import "MenzenDoNotDisturb/MenzenDoNotDisturb.h"
#import "MenzenForegroundApps/MenzenForegroundApps.h"
#import "MenzenNowPlaying/MenzenNowPlaying.h"
#import "MenzenPresence/MenzenPresence.h"
#import "MenzenServiceListener/MenzenServiceListener.h"

static NSTimeInterval const MenzenSettingsInterval = 1;

// Darwin notifications carry no data and arrive on any thread; hand them to
// the main queue's observer.
static void MenzenForwardSettingsChanged(CFNotificationCenterRef center, void *observer, CFNotificationName name, const void *object, CFDictionaryRef userInfo) {
	static MenzenThrottle throttle;
	dispatch_async(dispatch_get_main_queue(), ^{
		MenzenThrottleRun(&throttle, MenzenSettingsInterval, ^{
			[NSNotificationCenter.defaultCenter postNotificationName:@MenzenSettingsChangedNotification object:nil];
		});
	});
}

static NSTimeInterval const MenzenSignOutTimeout = 10;

// prerm runs this as root; the tokens are the mobile user's, as when the
// daemon runs.
static int MenzenSignOutForRemoval(void) {
	struct passwd *mobile = getpwnam("mobile");

	if (getuid() == 0 && mobile) {
		if (setgid(mobile->pw_gid) != 0 || setuid(mobile->pw_uid) != 0) return 1;

		setenv("HOME", mobile->pw_dir, 1);
	}

	// prerm tells the user what each result means.
	return (int)MenzenSignOutStoredAccount(MenzenApplicationId, MenzenSignOutTimeout);
}

int main(int argc, char *argv[]) {
	@autoreleasepool {
		if (argc == 2 && strcmp(argv[1], "--sign-out") == 0) return MenzenSignOutForRemoval();

		MenzenDiscord *discord = [[MenzenDiscord alloc] initWithApplicationId:MenzenApplicationId];
		discord.accountStatusChangedHandler = ^{
			MenzenPostDarwinNotification(CFSTR(MenzenStatusChangedNotification));
		};

		[discord start];

		MenzenAppChecker *appChecker = [MenzenAppChecker new];
		[appChecker start];

		MenzenAppCatalog *appCatalog = [MenzenAppCatalog new];

		MenzenServiceListener *service = [[MenzenServiceListener alloc] initWithDiscord:discord];
		service.appChecker = appChecker;
		service.appCatalog = appCatalog;
		[service start];

		MenzenPresence *presence = [[MenzenPresence alloc] initWithDiscord:discord appCatalog:appCatalog];
		MenzenNowPlaying *nowPlaying = [[MenzenNowPlaying alloc] initWithHandler:^(MenzenTrack *track) {
			[presence handleTrack:track];
		}];

		MenzenForegroundApps *foregroundApps = [[MenzenForegroundApps alloc] initWithHandler:^(NSArray<NSString *> *visible) {
			appChecker.visibleApps = visible;
			[presence handleVisibleApps:visible];
		}];

		MenzenConnectedListener *connected = [[MenzenConnectedListener alloc] initWithPresence:presence];
		[connected start];

		service.setConnectedAppHandler = ^(NSString *identifier, NSString *process, BOOL allowed) {
			[connected setApp:identifier process:process allowed:allowed];
		};

		service.removeConnectedAppHandler = ^(NSString *identifier) {
			[connected removeApp:identifier];
		};

		appCatalog.changedHandler = ^{
			[presence appCatalogChanged];
		};

		[appCatalog start];

		service.refreshHandler = ^{
			MenzenPostDarwinNotification(CFSTR(MenzenRefetchNotification));
			[nowPlaying refresh];
			[discord republish];
		};

		[NSNotificationCenter.defaultCenter addObserverForName:@MenzenSettingsChangedNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *notification) {
			MenzenSettingsSynchronize();
			[presence settingsChanged];
			[connected settingsChanged];
		}];

		CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, MenzenForwardSettingsChanged, CFSTR(MenzenSettingsChangedNotification), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

		MenzenDoNotDisturb *doNotDisturb = [[MenzenDoNotDisturb alloc] initWithHandler:^(BOOL active) {
			[presence setDoNotDisturb:active];
		}];

		[nowPlaying start];
		[foregroundApps start];
		[doNotDisturb start];
		[NSRunLoop.mainRunLoop run];
	}

	return 0;
}
