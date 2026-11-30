# PhonePad — оверлей-тачпад для iPhone (iOS 15, rootless)
#
# В одном .deb едут и твик (оверлей в SpringBoard), и приложение-иконка
# (PhonePad.app в /Applications). Ставится как обычный твик: Sileo/Filza.

export ARCHS = arm64
export TARGET = iphone:clang:15.6:15.0
export THEOS_PACKAGE_SCHEME = rootless
export INSTALL_TARGET_PROCESSES = SpringBoard

# ВАЖНО: Theos читает SUBPROJECTS в момент подключения common.mk,
# поэтому объявлять их нужно ДО include, иначе приложение не соберётся.
SUBPROJECTS += app

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = PhonePad
PhonePad_FILES = Tweak.x PadClient.m PadView.m PadSettings.m PadOverlay.m
PhonePad_CFLAGS = -fobjc-arc -Wall
PhonePad_FRAMEWORKS = UIKit Foundation QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk

# Без этого include подпроекты (app) не собираются вообще:
# именно aggregate.mk создаёт правила internal-all/stage для SUBPROJECTS.
include $(THEOS_MAKE_PATH)/aggregate.mk

# После локальной установки регистрируем приложение в SpringBoard.
after-install::
	install.exec "killall -9 SpringBoard"
	install.exec "/var/jb/usr/bin/uicache -p /var/jb/Applications/PhonePad.app"
