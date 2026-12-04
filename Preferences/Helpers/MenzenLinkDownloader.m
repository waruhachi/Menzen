#import "MenzenLinkDownloader.h"

static NSTimeInterval const MenzenLinkTimeout = 15;

@interface MenzenLinkDownload ()
@property (nonatomic, readwrite) NSURLResponse *response;
@property (nonatomic, readwrite) NSData *data;
@property (nonatomic, readwrite) NSError *error;
@property (nonatomic, readwrite) BOOL tooBig;
@property (nonatomic, readwrite) BOOL redirectRefused;
@property (nonatomic) BOOL needsBody;
@property (nonatomic) NSUInteger maxBytes;
// Cancelled here on purpose, so the cancellation isn't an error.
@property (nonatomic) BOOL stopped;
@property (nonatomic, strong) NSMutableData *received;
@property (nonatomic, copy) void (^completion)(MenzenLinkDownload *download);
@end

@implementation MenzenLinkDownload
@end

@interface MenzenLinkDownloader : NSObject <NSURLSessionDataDelegate>
@end

@implementation MenzenLinkDownloader {
	NSURLSession *_session;
	NSMutableDictionary<NSNumber *, MenzenLinkDownload *> *_downloads;
}

+ (instancetype)sharedDownloader {
	static MenzenLinkDownloader *downloader;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		downloader = [self new];
	});

	return downloader;
}

- (instancetype)init {
	if ((self = [super init])) {
		NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
		configuration.timeoutIntervalForRequest = MenzenLinkTimeout;
		configuration.timeoutIntervalForResource = MenzenLinkTimeout;

		NSOperationQueue *queue = [NSOperationQueue new];
		queue.maxConcurrentOperationCount = 1;

		_session = [NSURLSession sessionWithConfiguration:configuration delegate:self delegateQueue:queue];
		_downloads = [NSMutableDictionary dictionary];
	}

	return self;
}

- (void)downloadURL:(NSURL *)url needsBody:(BOOL)needsBody maxBytes:(NSUInteger)maxBytes completion:(void (^)(MenzenLinkDownload *download))completion {
	MenzenLinkDownload *download = [MenzenLinkDownload new];
	download.needsBody = needsBody;
	download.maxBytes = maxBytes;
	download.received = [NSMutableData data];
	download.completion = completion;

	NSURLSessionDataTask *task = [_session dataTaskWithURL:url];

	[_session.delegateQueue addOperationWithBlock:^{
		self->_downloads[@(task.taskIdentifier)] = download;
		[task resume];
	}];
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
	MenzenLinkDownload *download = _downloads[@(dataTask.taskIdentifier)];
	download.response = response;

	if (response.expectedContentLength > (long long)download.maxBytes) download.tooBig = YES;

	if (!download.needsBody || download.tooBig) {
		download.stopped = YES;
		completionHandler(NSURLSessionResponseCancel);

		return;
	}

	completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
	MenzenLinkDownload *download = _downloads[@(dataTask.taskIdentifier)];

	if (download.received.length + data.length > download.maxBytes) {
		download.tooBig = YES;
		download.stopped = YES;
		download.received = nil;
		[dataTask cancel];

		return;
	}

	[download.received appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler {
	BOOL allowed = MenzenCustomURLIsAllowed(request.URL.absoluteString);
	if (!allowed) _downloads[@(task.taskIdentifier)].redirectRefused = YES;

	completionHandler(allowed ? request : nil);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
	NSNumber *key = @(task.taskIdentifier);
	MenzenLinkDownload *download = _downloads[key];
	[_downloads removeObjectForKey:key];
	if (!download) return;

	download.error = download.stopped ? nil : error;
	download.data = download.error || download.tooBig || !download.needsBody ? nil : download.received;
	download.received = nil;
	if (!download.response) download.response = task.response;

	void (^completion)(MenzenLinkDownload *) = download.completion;
	download.completion = nil;
	if (completion) completion(download);
}

@end

void MenzenDownloadLink(NSURL *url, BOOL needsBody, NSUInteger maxBytes, void (^completion)(MenzenLinkDownload *download)) {
	[MenzenLinkDownloader.sharedDownloader downloadURL:url needsBody:needsBody maxBytes:maxBytes completion:completion];
}
