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

/// 对每个 UITableView 的 layoutSubviews 调用，命中抖音设置页就注入
- (void)inspectTableView:(UITableView *)tableView;

@end

NS_ASSUME_NONNULL_END
