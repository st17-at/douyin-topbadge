//
//  YGBadgePanel.h
//  DouyinTopBadge
//
//  二级设置页：从抖音设置页那一行点进来，所有调节项都在这里。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface YGBadgePanelController : UITableViewController

/// 抖音设置页的表格，返回时顺手刷一下入口那行的摘要
@property (nonatomic, weak, nullable) UITableView *hostTableView;

+ (instancetype)panel;

@end

NS_ASSUME_NONNULL_END
