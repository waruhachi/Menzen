#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <roothide.h>
#import <stdlib.h>
#import <sys/param.h>

#import "../../Shared/MenzenConnectedApps.h"
#import "../../Shared/MenzenService.h"
#import "../MenzenApps/MenzenAppCatalog.h"
#import "../MenzenApps/MenzenAppChecker.h"
#import "../MenzenApps/MenzenAppInfo.h"
#import "../MenzenCodeSigning/MenzenCodeSigning.h"
#import "../MenzenDiscord/MenzenDiscord.h"

@class MenzenAppChecker;
@class MenzenDiscord;
@class MenzenAppCatalog;

@interface MenzenServiceListener : NSObject
- (instancetype)initWithDiscord:(MenzenDiscord *)discord;
@property (nonatomic, copy) void (^refreshHandler)(void);
@property (nonatomic, copy) void (^setConnectedAppHandler)(NSString *identifier, NSString *process, BOOL allowed);
@property (nonatomic, copy) void (^removeConnectedAppHandler)(NSString *identifier);
@property (nonatomic, copy) void (^disallowConnectedAppsHandler)(void);
@property (nonatomic, strong) MenzenAppChecker *appChecker;
@property (nonatomic, strong) MenzenAppCatalog *appCatalog;
- (void)start;
@end
