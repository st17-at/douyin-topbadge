//
//  YGBadgeConfig.h
//  DouyinTopBadge
//
//  徽标的全部可调项。三个来源，优先级从高到低：
//    1. 抖音设置页里的那一组开关（写回 plist）
//    2. plist 文件
//    3. 编译进去的默认值
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 配置被改动（设置页里拨了开关 / 外部改了 plist）
extern NSString *const YGBadgeConfigChangedNotification;

@interface YGBadgeConfig : NSObject

@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, copy)   NSString *name;       // 空字符串则只显示图标
@property (nonatomic, copy)   NSString *iconMode;   // app（原图标）/ douyin（路径）/ file / none
@property (nonatomic, copy)   NSString *iconPath;   // iconMode = file 时的 PNG 路径

@property (nonatomic, strong) UIColor *pillColor;
@property (nonatomic, strong) UIColor *textColor;

@property (nonatomic, assign) CGFloat pillSize;     // 1.0 = 原尺寸
@property (nonatomic, assign) CGFloat cornerRatio;  // 0~0.5
@property (nonatomic, assign) BOOL    shadow;
@property (nonatomic, assign) CGFloat centerX;      // 0~1

/// 对齐方式：@"" 自动（老机型对齐时间，刘海机型让开）、@"clock" 对齐系统时间、@"below" 放到状态栏下面
@property (nonatomic, copy)   NSString *alignMode;
/// 在自动落点上下的微调，单位 pt，负数往上、正数往下
@property (nonatomic, assign) CGFloat topOffset;

/// 液态玻璃：胶囊用 UIVisualEffectView 做材质底，iOS 26 上自动换成 UIGlassEffect
@property (nonatomic, assign) BOOL    glass;

/// 实际读/写到的那份 plist，没有就是空字符串
@property (nonatomic, copy, readonly) NSString *sourcePath;

+ (instancetype)shared;

+ (NSArray<NSString *> *)candidatePaths;

/// 重新读一遍文件
- (void)reload;
/// plist 的修改时间变了就重读，YES 表示变更过
- (BOOL)reloadIfChanged;
/// 写回 plist 并广播变更
- (void)commit;
/// 只写文件，不广播
- (BOOL)save;

@end

NS_ASSUME_NONNULL_END
