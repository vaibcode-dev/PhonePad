# PhonePad — оверлей-тачпад для iPhone (iOS 15, rootless)

export ARCHS = arm64
export TARGET = iphone:clang:15.6:15.0
export THEOS_PACKAGE_SCHEME = rootless
export INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = PhonePad
PhonePad_FILES = Tweak.x PadClient.m PadView.m PadSettings.m PadOverlay.m
PhonePad_CFLAGS = -fobjc-arc -Wall
PhonePad_FRAMEWORKS = UIKit Foundation QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 SpringBoard"
