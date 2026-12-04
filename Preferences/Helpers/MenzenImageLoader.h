#import <ImageIO/ImageIO.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "../../Shared/MenzenCustomActivity.h"
#import "../../Shared/MenzenService.h"

FOUNDATION_EXPORT void MenzenLoadImage(NSString *urlString, void (^completion)(UIImage *image));

FOUNDATION_EXPORT void MenzenSetImage(UIImageView *imageView, NSString *urlString);
