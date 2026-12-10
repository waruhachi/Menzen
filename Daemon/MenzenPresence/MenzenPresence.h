#import <Foundation/Foundation.h>

#import "../../Shared/MenzenCustomActivity.h"
#import "../../Shared/MenzenProviders.h"
#import "../../Shared/MenzenSettings.h"
#import "../MenzenApps/MenzenAppCatalog.h"
#import "../MenzenApps/MenzenAppInfo.h"
#import "../MenzenDiscord/MenzenDiscord.h"
#import "MenzenTrackActivity.h"

@class MenzenActivity;
@class MenzenDiscord;
@class MenzenAppCatalog;
@class MenzenTrack;

// A paused track or a game that's been left stays until the grace period
// (MenzenSettingPauseGrace) runs out. Main queue only.
@interface MenzenPresence : NSObject
- (instancetype)initWithDiscord:(MenzenDiscord *)discord appCatalog:(MenzenAppCatalog *)appCatalog;
- (void)handleTrack:(MenzenTrack *)track;
- (void)handleVisibleApps:(NSArray<NSString *> *)visibleApps;
// identifier is the connected app's, for its status.
- (void)setConnectedActivity:(MenzenActivity *)activity app:(NSString *)identifier;
// Do Not Disturb or a Focus, for MenzenSettingSyncDoNotDisturb.
- (void)setDoNotDisturb:(BOOL)active;
- (void)appCatalogChanged;
- (void)settingsChanged;
@end
