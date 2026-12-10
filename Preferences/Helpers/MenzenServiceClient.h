#import <Foundation/Foundation.h>

#import "../../Shared/MenzenService.h"
#import "../../Shared/MenzenThrottle.h"

FOUNDATION_EXPORT NSNotificationName const MenzenStatusDidChangeNotification;

FOUNDATION_EXPORT id<MenzenService> MenzenServiceProxy(void (^errorHandler)(void));

FOUNDATION_EXPORT void MenzenFetchStatus(void (^completion)(NSDictionary<NSString *, id> *status));

// The last status any page fetched, so a page opens with it instead of
// changing size when its own answer arrives.
FOUNDATION_EXPORT NSDictionary<NSString *, id> *MenzenLastStatus(void);
FOUNDATION_EXPORT void MenzenRememberStatus(NSDictionary<NSString *, id> *status);
