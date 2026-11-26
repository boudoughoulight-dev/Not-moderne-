
ARCHS = armv7
TARGET = iphone:clang:10.3:8.0
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SiriPatched
SiriPatched_FILES = Tweak.x
SiriPatched_FRAMEWORKS = UIKit AVFoundation QuartzCore
SiriPatched_CFLAGS = -fobjc-arc -Wno-deprecated-module-dot-map -Wno-error
SiriPatched_USE_MODULES = 0
SiriPatched_LDFLAGS = -Wl,-ld_classic

include $(THEOS_MAKE_PATH)/tweak.mk
