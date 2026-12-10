# One bundle per module, so each shows up in Control Center on its own.
BUNDLE_NAME = MenzenEnabled MenzenPrivacy MenzenAppPrivacy MenzenStatus

MENZEN_MODULE_FILES = $(wildcard MenzenSettingModule/*.m)

$(foreach bundle,$(BUNDLE_NAME),$(eval $(bundle)_BUNDLE_EXTENSION = bundle))
$(foreach bundle,$(BUNDLE_NAME),$(eval $(bundle)_FILES = $(MENZEN_MODULE_FILES) $(wildcard $(bundle)Module/*.m)))
$(foreach bundle,$(BUNDLE_NAME),$(eval $(bundle)_RESOURCE_DIRS = Resources/$(bundle)))
# All of them load into SpringBoard, so each gets the shared classes under
# its own names instead of defining them twice.
$(foreach bundle,$(BUNDLE_NAME),$(eval $(bundle)_CFLAGS = -fobjc-arc -DMenzenSettingModule=$(bundle)SettingModule -DMenzenToggleViewController=$(bundle)ToggleViewController -DMenzenGlyphImageView=$(bundle)GlyphImageView))
$(foreach bundle,$(BUNDLE_NAME),$(eval $(bundle)_FRAMEWORKS = UIKit))
$(foreach bundle,$(BUNDLE_NAME),$(eval $(bundle)_PRIVATE_FRAMEWORKS = ControlCenterUIKit))
$(foreach bundle,$(BUNDLE_NAME),$(eval $(bundle)_INSTALL_PATH = /Library/ControlCenter/Bundles))
# Absolute, so arm64 and arm64e don't share the shared file's objects.
MenzenAppPrivacy_FILES += $(abspath ../Shared/MenzenLocalization/MenzenLocalization.m) $(abspath ../Preferences/Helpers/MenzenAppIcon.m)
MenzenAppPrivacy_CFLAGS += -DMENZEN_VERSION='"$(shell sed -n 's/^Version: *//p' ../layout/DEBIAN/control)"'
MenzenAppPrivacy_FRAMEWORKS += MobileCoreServices
MenzenAppPrivacy_PRIVATE_FRAMEWORKS += Preferences
MenzenStatus_FILES += $(abspath ../Shared/MenzenLocalization/MenzenLocalization.m)

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/bundle.mk
