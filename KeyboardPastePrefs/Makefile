include ../KeyboardPasteBuild.mk
include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = KeyboardPastePrefs
KeyboardPastePrefs_FILES = $(wildcard *.m)
KeyboardPastePrefs_CFLAGS = -fobjc-arc -I../Sources
KeyboardPastePrefs_FRAMEWORKS = UIKit Foundation CoreFoundation
KeyboardPastePrefs_PRIVATE_FRAMEWORKS = Preferences
KeyboardPastePrefs_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
