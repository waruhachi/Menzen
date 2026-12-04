#import <ImageIO/ImageIO.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "../../Shared/MenzenCustomActivity.h"
#import "../../Shared/MenzenService.h"
#import "MenzenLinkDownloader.h"

static NSUInteger const MenzenImageMaxBytes = 8 * 1024 * 1024;

// Scaled down as it decodes; nil if it isn't an image or is over MenzenImageMaxBytes.
FOUNDATION_EXPORT UIImage *MenzenDecodeImage(NSData *data);

FOUNDATION_EXPORT void MenzenLoadImage(NSString *urlString, void (^completion)(UIImage *image));

FOUNDATION_EXPORT void MenzenSetImage(UIImageView *imageView, NSString *urlString);
