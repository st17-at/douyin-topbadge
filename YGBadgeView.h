//
//  YGBadgeView.h
//  DouyinTopBadge
//
//  一整条透明视图，只在顶部画那颗胶囊。不拦截触摸，抖音照常滑动。
//

#import <UIKit/UIKit.h>
#import "YGBadgeConfig.h"

NS_ASSUME_NONNULL_BEGIN

@interface YGBadgeView : UIView

@property (nonatomic, strong) YGBadgeConfig *config;

- (void)refresh;

@end

NS_ASSUME_NONNULL_END
