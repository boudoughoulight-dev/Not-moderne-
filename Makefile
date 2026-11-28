ARCHS = armv7
TARGET := iphone:clang:10.3:8.0
INSTALL_TARGET_PROCESSES = SpringBoard

USE_MODULES = 0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AppLibrary
AppLibrary_FILES = Tweak.xm
AppLibrary_FRAMEWORKS = UIKit QuartzCore CoreGraphics
AppLibrary_USE_MODULES = 0
AppLibrary_CFLAGS = -fobjc-arc -fno-modules -Wno-error -Wno-deprecated-declarations
AppLibrary_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
