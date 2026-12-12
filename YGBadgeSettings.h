//
//  YGBadgeSettings.h
//  DouyinTopBadge
//
//  把徽标的调节项插进抖音自己的设置页。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface YGBadgeSettings : NSObject

+ (instancetype)shared;

/// 在 viewDidAppear 之后调（主线程、下一个 runloop），命中抖音设置页就注入。
/// 不在 layoutSubviews 里做任何事——那会在布局中途回调 dataSource。
- (void)inspectViewController:(UIViewController *)viewController;

@end

NS_ASSUME_NONNULL_END
