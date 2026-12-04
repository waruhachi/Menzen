#import <UIKit/UIKit.h>

#import "../../Shared/MenzenLocalization/MenzenLocalization.h"
#import "../../Shared/MenzenService.h"
#import "../Helpers/MenzenDiscordColors.h"
#import "../Helpers/MenzenImageLoader.h"

@interface MenzenActivityView : UIView
@property (nonatomic, copy) NSDictionary<NSString *, id> *activity;
@end
