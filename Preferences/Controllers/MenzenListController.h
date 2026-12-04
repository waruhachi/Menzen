#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

#import "../../Shared/MenzenSettings.h"

// Reads and writes the specifiers' Menzen settings like the rest of the pane
// does, also where the app hosting it runs as root (see MenzenSettingsUser).
@interface MenzenListController : PSListController
@end
