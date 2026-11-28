export ARCHS = armv7 arm64
export TARGET = iphone:clang:10.3:8.0
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AppLibrary
AppLibrary_FILES = Tweak.xm
AppLibrary_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function
AppLibrary_FRAMEWORKS = UIKit CoreGraphics QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk
