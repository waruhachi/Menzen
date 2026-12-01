#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>

#import "../../Shared/MenzenCustomActivity.h"
#import "../../Shared/MenzenService.h"
#import "MenzenImageLoader.h"

static void MenzenLoadAssetURL(NSString *key, void (^completion)(NSString *urlString)) {
	static NSDictionary<NSString *, NSString *> *assets;

	if (assets) {
		completion(assets[key]);
		return;
	}

	NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://discord.com/api/v10/oauth2/applications/%llu/assets", MenzenApplicationId]];
	[[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
		id list = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
		NSMutableDictionary *found = [NSMutableDictionary dictionary];
		NSCharacterSet *nonDigits = NSCharacterSet.decimalDigitCharacterSet.invertedSet;

		for (NSDictionary *asset in [list isKindOfClass:NSArray.class] ? list : nil) {
			if (![asset isKindOfClass:NSDictionary.class]) continue;

			NSString *name = asset[@"name"];
			NSString *identifier = asset[@"id"];
			if (![name isKindOfClass:NSString.class] || ![identifier isKindOfClass:NSString.class] || !identifier.length || [identifier rangeOfCharacterFromSet:nonDigits].location != NSNotFound) continue;

			found[name] = [NSString stringWithFormat:@"https://cdn.discordapp.com/app-assets/%llu/%@.png", MenzenApplicationId, identifier];
		}

		dispatch_async(dispatch_get_main_queue(), ^{
			if (found.count) assets = found;
			completion(found[key]);
		});
	}] resume];
}

// Links in the preview can come from Connected Apps, so the download and the
// decoded picture are kept small enough not to strain Settings.
static NSUInteger const MenzenImageMaxBytes = 8 * 1024 * 1024;
static CGFloat const MenzenImageMaxPixels = 1024;
static NSTimeInterval const MenzenImageTimeout = 15;

// Downloads are stopped as soon as they pass the limit, rather than held in
// memory until they finish, and redirects must lead to a link the preview
// would load itself.
@interface MenzenImageDownloader : NSObject <NSURLSessionDataDelegate>
- (void)loadURL:(NSURL *)url completion:(void (^)(NSData *data))completion;
@end

@implementation MenzenImageDownloader {
	NSURLSession *_session;
	NSMutableDictionary<NSNumber *, NSMutableData *> *_data;
	NSMutableDictionary<NSNumber *, void (^)(NSData *)> *_completions;
}

+ (instancetype)sharedDownloader {
	static MenzenImageDownloader *downloader;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		downloader = [self new];
	});

	return downloader;
}

- (instancetype)init {
	if ((self = [super init])) {
		NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
		configuration.timeoutIntervalForRequest = MenzenImageTimeout;
		configuration.timeoutIntervalForResource = MenzenImageTimeout;

		NSOperationQueue *queue = [NSOperationQueue new];
		queue.maxConcurrentOperationCount = 1;

		_session = [NSURLSession sessionWithConfiguration:configuration delegate:self delegateQueue:queue];
		_data = [NSMutableDictionary dictionary];
		_completions = [NSMutableDictionary dictionary];
	}

	return self;
}

- (void)loadURL:(NSURL *)url completion:(void (^)(NSData *data))completion {
	NSURLSessionDataTask *task = [_session dataTaskWithURL:url];

	[_session.delegateQueue addOperationWithBlock:^{
		self->_data[@(task.taskIdentifier)] = [NSMutableData data];
		self->_completions[@(task.taskIdentifier)] = [completion copy];
		[task resume];
	}];
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
	BOOL tooBig = response.expectedContentLength > (long long)MenzenImageMaxBytes;
	completionHandler(tooBig ? NSURLSessionResponseCancel : NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
	NSMutableData *received = _data[@(dataTask.taskIdentifier)];

	if (received.length + data.length > MenzenImageMaxBytes) {
		[_data removeObjectForKey:@(dataTask.taskIdentifier)];
		[dataTask cancel];

		return;
	}

	[received appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler {
	completionHandler(MenzenCustomURLIsAllowed(request.URL.absoluteString) ? request : nil);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
	NSNumber *key = @(task.taskIdentifier);
	NSData *data = error ? nil : _data[key];
	void (^completion)(NSData *) = _completions[key];

	[_data removeObjectForKey:key];
	[_completions removeObjectForKey:key];

	if (completion) completion(data);
}

@end

static UIImage *MenzenDecodeImage(NSData *data) {
	if (!data.length || data.length > MenzenImageMaxBytes) return nil;

	CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
	if (!source) return nil;

	NSDictionary *options = @{
		(__bridge id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
		(__bridge id)kCGImageSourceCreateThumbnailWithTransform: @YES,
		(__bridge id)kCGImageSourceThumbnailMaxPixelSize: @(MenzenImageMaxPixels),
	};

	CGImageRef thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
	CFRelease(source);
	if (!thumbnail) return nil;

	UIImage *image = [UIImage imageWithCGImage:thumbnail];
	CGImageRelease(thumbnail);

	return image;
}

void MenzenLoadImage(NSString *urlString, void (^completion)(UIImage *image)) {
	if (urlString && ![urlString containsString:@":"]) {
		MenzenLoadAssetURL(urlString, ^(NSString *assetURL) {
			if (assetURL) MenzenLoadImage(assetURL, completion);
			else completion(nil);
		});

		return;
	}

	static NSCache<NSString *, UIImage *> *cache;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		cache = [NSCache new];
	});

	NSURL *url = MenzenCustomURLIsAllowed(urlString) ? [NSURL URLWithString:urlString] : nil;

	if (!url) {
		completion(nil);
		return;
	}

	UIImage *cached = [cache objectForKey:urlString];

	if (cached) {
		completion(cached);
		return;
	}

	[MenzenImageDownloader.sharedDownloader loadURL:url completion:^(NSData *data) {
		UIImage *image = MenzenDecodeImage(data);
		if (image) [cache setObject:image forKey:urlString];
		dispatch_async(dispatch_get_main_queue(), ^{
			completion(image);
		});
	}];
}

void MenzenSetImage(UIImageView *imageView, NSString *urlString) {
	static char key;
	if ([objc_getAssociatedObject(imageView, &key) isEqual:urlString] && (imageView.image || !urlString)) return;

	objc_setAssociatedObject(imageView, &key, urlString, OBJC_ASSOCIATION_COPY_NONATOMIC);
	imageView.image = nil;
	__weak UIImageView *weakImageView = imageView;
	MenzenLoadImage(urlString, ^(UIImage *image) {
		UIImageView *strongImageView = weakImageView;
		if (strongImageView && [objc_getAssociatedObject(strongImageView, &key) isEqual:urlString]) strongImageView.image = image;
	});
}
