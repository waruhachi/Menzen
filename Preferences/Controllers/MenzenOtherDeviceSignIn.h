#import <CoreImage/CoreImage.h>
#import <UIKit/UIKit.h>

#import "../../Shared/MenzenLocalization/MenzenLocalization.h"
#import "../Helpers/MenzenServiceClient.h"

@interface MenzenOtherDeviceSignInController : UIViewController
@property (nonatomic, copy) void (^completion)(void);
@end
