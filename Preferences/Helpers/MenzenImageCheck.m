#import "MenzenImageCheck.h"

// A button's link only has to load; an image's has to be one Discord shows.
static void MenzenCheckLinkFor(NSString *link, BOOL image, void (^completion)(NSString *problem)) {
	void (^finish)(NSString *) = ^(NSString *problem) {
		dispatch_async(dispatch_get_main_queue(), ^{
			completion(problem);
		});
	};

	NSURL *url = MenzenCustomURLIsAllowed(link) ? [NSURL URLWithString:link] : nil;

	if (!url) {
		finish(MenzenLocalizedString(@"image.the_link_has_to_start_with", @"The link has to start with https:// and can't contain a #, a token, a key or a password."));
		return;
	}

	MenzenDownloadLink(url, image, MenzenImageMaxBytes, ^(MenzenLinkDownload *download) {
		// A button opens its own link, so where it leads isn't fetched here.
		if (download.redirectRefused && !image) {
			finish(nil);
			return;
		}

		if (download.redirectRefused) {
			finish(MenzenLocalizedString(@"image.the_link_redirects_to_one", @"The link redirects to one that doesn't start with https://, or that contains a #, a token, a key or a password."));
			return;
		}

		if (download.error) {
			finish([NSString stringWithFormat:MenzenLocalizedString(@"image.it_couldn_t_be_loaded_x", @"It couldn't be loaded: %@"), download.error.localizedDescription]);
			return;
		}

		NSURLResponse *response = download.response;
		NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;

		if (status < 200 || status >= 300) {
			finish([NSString stringWithFormat:MenzenLocalizedString(@"image.the_server_answered_with_error_x", @"The server answered with error %ld."), (long)status]);
			return;
		}

		if (!image) {
			finish(nil);
			return;
		}

		NSString *type = response.MIMEType.lowercaseString ?: @"";

		if (![type hasPrefix:@"image/"]) {
			finish(MenzenLocalizedString(@"image.the_link_isn_t_an_image", @"The link isn't an image. Use the image's own link, not the page it's on."));
			return;
		}

		if (![@[@"image/png", @"image/jpeg", @"image/jpg", @"image/gif", @"image/webp", @"image/avif"] containsObject:type]) {
			finish(MenzenLocalizedString(@"image.discord_only_shows_png_jpeg_gif", @"Discord only shows PNG, JPEG, GIF, WebP and AVIF images."));
			return;
		}

		// WebP decodes on iOS 14 and later, AVIF only from iOS 16; before
		// that, Discord can still show it. One too big to check here is left
		// to Discord too.
		BOOL decodable = ![type isEqualToString:@"image/avif"] && !download.tooBig;
		if (@available(iOS 16, *)) decodable = !download.tooBig;

		finish(!decodable || MenzenDecodeImage(download.data) ? nil : MenzenLocalizedString(@"image.the_image_couldn_t_be_read", @"The image couldn't be read."));
	});
}

void MenzenCheckImageLink(NSString *link, void (^completion)(NSString *problem)) {
	MenzenCheckLinkFor(link, YES, completion);
}

void MenzenCheckButtonLink(NSString *link, void (^completion)(NSString *problem)) {
	MenzenCheckLinkFor(link, NO, completion);
}

void MenzenCheckPresetLinks(NSDictionary *preset, void (^completion)(NSArray<NSString *> *problems, BOOL onlyImages)) {
	NSArray<NSArray<NSString *> *> *links = @[
		@[MenzenPresetLargeImageKey, MenzenLocalizedString(@"image.big_picture", @"Big picture")],
		@[MenzenPresetSmallImageKey, MenzenLocalizedString(@"image.small_picture", @"Small picture")],
		@[MenzenPresetButton1LinkKey, MenzenLocalizedString(@"custom.button_1", @"Button 1")],
		@[MenzenPresetButton2LinkKey, MenzenLocalizedString(@"custom.button_2", @"Button 2")],
	];
	NSMutableArray<NSString *> *problems = [NSMutableArray array];
	__block BOOL onlyImages = YES;
	dispatch_group_t group = dispatch_group_create();

	for (NSArray<NSString *> *link in links) {
		NSString *value = MenzenPresetString(preset, link.firstObject);
		if (!value) continue;

		BOOL image = [link.firstObject isEqualToString:MenzenPresetLargeImageKey] || [link.firstObject isEqualToString:MenzenPresetSmallImageKey];

		dispatch_group_enter(group);
		MenzenCheckLinkFor(value, image, ^(NSString *problem) {
			if (problem) {
				[problems addObject:[NSString stringWithFormat:@"%@: %@", link[1], problem]];
				if (!image) onlyImages = NO;
			}

			dispatch_group_leave(group);
		});
	}

	dispatch_group_notify(group, dispatch_get_main_queue(), ^{
		[problems sortUsingSelector:@selector(compare:)];
		completion(problems, onlyImages);
	});
}
