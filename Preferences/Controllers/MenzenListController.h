#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>

#import "../../Shared/MenzenLocalization/MenzenLocalization.h"
#import "../../Shared/MenzenSettings.h"
#import "../Views/MenzenChoiceCells.h"

// Reads and writes the specifiers' Menzen settings like the rest of the pane
// does, also where the app hosting it runs as root (see MenzenSettingsUser).
// Rows with "choices" are MenzenChoiceCell menus.
@interface MenzenListController : PSListController
@end

// Default (an empty value) and the Discord statuses, for MenzenChoiceCell.
FOUNDATION_EXPORT NSArray<NSArray<NSString *> *> *MenzenStatusChoices(void);
// A menu of MenzenStatusChoices for the setting key.
FOUNDATION_EXPORT PSSpecifier *MenzenStatusSpecifier(PSListController *target, NSString *key);
