#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>

#import "../../Shared/MenzenCard.h"
#import "../../Shared/MenzenLocalization/MenzenLocalization.h"
#import "../../Shared/MenzenService.h"
#import "../../Shared/MenzenSettings.h"
#import "../Helpers/MenzenServiceClient.h"
#import "../Views/MenzenChoiceCells.h"
#import "../Views/MenzenPreviewCells.h"
#import "MenzenListController.h"

@interface MenzenPreviewListController : MenzenListController
@property (nonatomic, readonly) NSDictionary<NSString *, id> *status;
- (PSSpecifier *)previewSpecifier;
@end

@interface MenzenCardListController : MenzenPreviewListController
@end

@interface MenzenMemberListController : MenzenPreviewListController
@end
