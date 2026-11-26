ARCHS = armv7
TARGET = iphone:clang:10.3:8.0
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SiriPatched
SiriPatched_FILES = Tweak.x
SiriPatched_FRAMEWORKS = UIKit AVFoundation QuartzCore
SiriPatched_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk
