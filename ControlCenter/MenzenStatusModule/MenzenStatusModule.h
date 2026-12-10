#import <ControlCenterUIKit/CCUIContentModule-Protocol.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "../../Shared/MenzenLocalization/MenzenLocalization.h"
#import "../../Shared/MenzenService.h"
#import "../../Shared/MenzenSettings.h"

@interface CCUIContentModuleContext : NSObject
- (void)requestExpandModule;
@end

@interface CCUIButtonModuleViewController : UIViewController
@property (nonatomic, strong) UIImage *glyphImage;
@property (nonatomic, strong) UIImage *selectedGlyphImage;
- (UIControl *)buttonView;
- (void)buttonTapped:(id)button forEvent:(UIEvent *)event;
@end

@interface CCUIMenuModuleViewController : CCUIButtonModuleViewController
@property (nonatomic, strong) CCUIContentModuleContext *contentModuleContext;
- (void)addActionWithTitle:(NSString *)title glyph:(UIImage *)glyph handler:(BOOL (^)(void))handler;
- (void)removeAllActions;
- (void)willTransitionToExpandedContentMode:(BOOL)expanded;
@end

@interface MenzenStatusViewController : CCUIMenuModuleViewController
// The glyph has the status's color.
@property (nonatomic, readonly) BOOL showsStatus;
@end

// Sets the Discord status through menzend, which keeps the account's tokens.
@interface MenzenStatusModule : NSObject <CCUIContentModule>
@end
