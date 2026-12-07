DEBUG = 0
FINALPACKAGE = 1

ARCHS = arm64 arm64e

# Share the SDK and deployment targets with the PreferenceBundle.
include KeyboardPasteBuild.mk
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = KeyboardPaste
KeyboardPaste_FILES = $(wildcard Hooks/*.xm Sources/*.m)
KeyboardPaste_CFLAGS = -fobjc-arc -I./Headers -I./Sources
KeyboardPaste_FRAMEWORKS = UIKit Foundation CoreFoundation
KeyboardPaste_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += KeyboardPastePrefs
include $(THEOS_MAKE_PATH)/aggregate.mk
