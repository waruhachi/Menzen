#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "../../Shared/MenzenCustomActivity.h"
#import "../../Shared/MenzenLocalization/MenzenLocalization.h"
#import "MenzenImageLoader.h"
#import "MenzenLinkDownloader.h"

FOUNDATION_EXPORT void MenzenCheckImageLink(NSString *link, void (^completion)(NSString *problem));

FOUNDATION_EXPORT void MenzenCheckButtonLink(NSString *link, void (^completion)(NSString *problem));

FOUNDATION_EXPORT void MenzenCheckPresetLinks(NSDictionary *preset, void (^completion)(NSArray<NSString *> *problems, BOOL onlyImages));
