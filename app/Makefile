# PhonePad — приложение-иконка (собирается в том же .deb, что и твик)
#
# Обычное приложение с иконкой на домашнем экране. Его задача — разбудить
# твик в SpringBoard, который показывает тачпад поверх любых приложений.
# Если твик не загрузился, приложение работает как самостоятельный тачпад.

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = PhonePad

PhonePad_FILES = main.m AppDelegate.m LaunchViewController.m \
                 RootViewController.m PadClient.m PadView.m PadSettings.m
PhonePad_CFLAGS = -fobjc-arc -Wall
PhonePad_FRAMEWORKS = UIKit Foundation QuartzCore
PhonePad_INSTALL_PATH = /Applications
PhonePad_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
