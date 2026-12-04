#import <Foundation/Foundation.h>

#import "../../Client/Menzen.h"
#import "../../Shared/MenzenConnectedApps.h"
#import "../../Shared/MenzenCustomActivity.h"
#import "../../Shared/MenzenService.h"
#import "../MenzenCodeSigning/MenzenCodeSigning.h"
#import "../MenzenDiscord/MenzenDiscord.h"
#import "../MenzenDiscord/MenzenKeychain.h"
#import "../MenzenPresence/MenzenPresence.h"

@class MenzenPresence;

@interface MenzenConnectedListener : NSObject
- (instancetype)initWithPresence:(MenzenPresence *)presence;
- (void)start;
- (void)settingsChanged;
- (void)setApp:(NSString *)identifier process:(NSString *)process allowed:(BOOL)allowed;
// Its open connections stop counting as it, so it comes back once it connects
// again.
- (void)removeApp:(NSString *)identifier;
- (void)disallowAllApps;
@end
