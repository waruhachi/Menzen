#import "MenzenListController.h"

// As root, PSListController would read and write root's own settings.
static BOOL MenzenSpecifierIsMenzenSetting(PSSpecifier *specifier) {
	return geteuid() == 0 && [[specifier propertyForKey:@"defaults"] isEqualToString:MenzenSettingsDomain];
}

NSArray<NSArray<NSString *> *> *MenzenStatusChoices(void) {
	return @[
		@[@"", MenzenLocalizedString(@"common.default", @"Default")],
		@[@"online", MenzenLocalizedString(@"status.online", @"Online")],
		@[@"idle", MenzenLocalizedString(@"status.idle", @"Idle")],
		@[@"dnd", MenzenLocalizedString(@"status.dnd", @"Do Not Disturb")],
		@[@"invisible", MenzenLocalizedString(@"status.invisible", @"Invisible")],
	];
}

PSSpecifier *MenzenStatusSpecifier(PSListController *target, NSString *key) {
	PSSpecifier *specifier = [PSSpecifier preferenceSpecifierNamed:MenzenLocalizedString(@"custom.discord_status", @"Discord Status") target:target set:@selector(setPreferenceValue:specifier:) get:@selector(readPreferenceValue:) detail:nil cell:PSStaticTextCell edit:nil];
	[specifier setProperty:key forKey:@"key"];
	[specifier setProperty:MenzenSettingsDomain forKey:@"defaults"];
	[specifier setProperty:@"" forKey:@"default"];
	[specifier setProperty:@MenzenSettingsChangedNotification forKey:@"PostNotification"];
	[specifier setProperty:MenzenChoiceCell.class forKey:@"cellClass"];
	[specifier setProperty:MenzenStatusChoices() forKey:@"choices"];
	[specifier setProperty:MenzenStatusValue([target readPreferenceValue:specifier]) ?: @"" forKey:@"choice"];

	return specifier;
}

@implementation MenzenListController

- (id)readPreferenceValue:(PSSpecifier *)specifier {
	if (!MenzenSpecifierIsMenzenSetting(specifier)) return [super readPreferenceValue:specifier];

	MenzenSettingsSynchronize();

	return MenzenSettingValue([specifier propertyForKey:@"key"]) ?: [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
	if (MenzenSpecifierIsMenzenSetting(specifier)) {
		MenzenWriteSetting([specifier propertyForKey:@"key"], value);
		NSString *notification = [specifier propertyForKey:@"PostNotification"];
		if (notification.length) MenzenPostDarwinNotification((__bridge CFStringRef)notification);
	} else {
		[super setPreferenceValue:value specifier:specifier];
	}

	[self updateChoiceForSpecifier:specifier value:value];
}

- (void)updateChoiceForSpecifier:(PSSpecifier *)specifier value:(id)value {
	if (![specifier propertyForKey:@"choices"]) return;

	[specifier setProperty:value forKey:@"choice"];
	// reloadSpecifier: doesn't redraw the menu's title.
	NSIndexPath *indexPath = [self indexPathForSpecifier:specifier];
	PSTableCell *cell = indexPath ? (PSTableCell *)[self.table cellForRowAtIndexPath:indexPath] : nil;
	if ([cell isKindOfClass:PSTableCell.class]) [cell refreshCellContentsWithSpecifier:specifier];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
	if ([[self specifierAtIndexPath:indexPath] propertyForKey:@"choices"]) return MenzenChoiceRowHeight;

	return [super tableView:tableView heightForRowAtIndexPath:indexPath];
}

@end
