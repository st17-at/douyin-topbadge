THEOS ?= $(HOME)/theos
export THEOS
export THEOS_DEVICE_IP = 192.168.1.100
export THEOS_DEVICE_PORT = 22

# 无根越狱（Dopamine / palera1n rootless）保留这行；有根环境删掉
THEOS_PACKAGE_SCHEME = rootless

TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e

INSTALL_TARGET_PROCESSES = Aweme

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DouyinTopBadge
DouyinTopBadge_FILES = YGBadgeMain.m YGBadgeConfig.m YGBadgeView.m YGBadgeSettings.m YGBadgePanel.m
DouyinTopBadge_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
DouyinTopBadge_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore
# 不用 Logos，也就不依赖 substrate；TrollStore 注入同样能跑

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 Aweme || true"
