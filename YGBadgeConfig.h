//
//  YGBadgeConfig.h
//  DouyinTopBadge
//
//  徽标的所有可调项，全部来自一个 plist。改完 1.5 秒内自动生效，不用重启抖音。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface YGBadgeConfig : NSObject

@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, copy)   NSString *name;       // 显示的名字，空字符串则不显示
@property (nonatomic, copy)   NSString *iconMode;   // douyin / app / file / none
@property (nonatomic, copy)   NSString *iconPath;   // iconMode = file 时的 PNG 路径

@property (nonatomic, strong) UIColor *pillColor;   // 胶囊底色
@property (nonatomic, strong) UIColor *textColor;   // 文字色（抖音音符的主体也用它）

@property (nonatomic, assign) CGFloat pillSize;     // 1.0 = 原尺寸
@property (nonatomic, assign) CGFloat cornerRatio;  // 0~0.5，0.5 是完整药丸
@property (nonatomic, assign) BOOL    shadow;
@property (nonatomic, assign) CGFloat topOffset;    // 单位 pt；< 0 表示自动
@property (nonatomic, assign) CGFloat centerX;      // 0~1，默认 0.5 居中

/// 实际读到的配置文件路径，没读到就是空字符串。
@property (nonatomic, copy, readonly) NSString *sourcePath;

/// 读一次配置：按 candidatePaths 的顺序找第一个存在的 plist。
+ (instancetype)current;

/// plist 的修改时间变了就重读，返回 YES 表示变更过。
- (BOOL)reloadIfChanged;

+ (NSArray<NSString *> *)candidatePaths;

@end

NS_ASSUME_NONNULL_END
