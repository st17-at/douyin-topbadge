//
//  YGBadgeSettings.h
//  DouyinTopBadge
//
//  入口不再去改抖音的表格 dataSource，改成 hook AWESettingsViewModel 的 sectionDataArray：
//  在「设置」主页的最前面插一个「插件」分组，里面一行「顶部徽标」。
//  这跟 huami1314/DYYY、HierarchThurs/DYKiller 的入口做法一致。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface YGBadgeSettings : NSObject

+ (instancetype)shared;

/// 挂上 AWESettingsViewModel.sectionDataArray 的 hook（幂等，可在 +load / 构造函数里调用）
- (void)install;

@end

NS_ASSUME_NONNULL_END
