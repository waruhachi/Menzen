#import <Foundation/Foundation.h>

#import "../../Shared/MenzenCustomActivity.h"

@interface MenzenLinkDownload : NSObject
@property (nonatomic, readonly) NSURLResponse *response;
// nil when the body wasn't asked for or went over the limit.
@property (nonatomic, readonly) NSData *data;
@property (nonatomic, readonly) NSError *error;
@property (nonatomic, readonly) BOOL tooBig;
@property (nonatomic, readonly) BOOL redirectRefused;
@end

// Links can come from Connected Apps, so downloads are stopped as soon as they
// pass maxBytes, rather than held in memory until they finish, and redirects
// must lead to a link that could go in the activity itself. Without
// needsBody, it stops once the response arrives. completion runs on a
// background queue.
FOUNDATION_EXPORT void MenzenDownloadLink(NSURL *url, BOOL needsBody, NSUInteger maxBytes, void (^completion)(MenzenLinkDownload *download));
