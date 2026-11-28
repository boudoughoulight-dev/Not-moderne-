ARCHS = armv7
TARGET := iphone:clang:10.3:8.0
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AppLibrary
AppLibrary_FILES = Tweak.xm
AppLibrary_FRAMEWORKS = UIKit QuartzCore CoreGraphics
AppLibrary_CFLAGS = -fobjc-arc -Wno-error -Wno-deprecated-declarations

include $(THEOS_MAKE_PATH)/tweak.mk
