//
//  YGBadgeSettings.m
//  DouyinTopBadge
//
//  做法沿用 DouyinBlur 那套（类名混淆，靠类名 hook 会随版本翻车）：
//    1. 每个 UITableView 布局时往上找宿主 UIViewController；
//    2. 命中「标题=设置 / 类名含 setting」就认作设置页；
//    3. 把 dataSource / delegate 换成中转对象，原始分组索引完全不变，
//       我们永远挂在最后一组，转发是零风险的；
//    4. 在最后一组只挂一行入口，点进去是我们自己的二级页（YGBadgePanelController）。
//

#import "YGBadgeSettings.h"
#import "YGBadgeConfig.h"
#import "YGBadgePanel.h"
#import <objc/runtime.h>

static const void *kYGProxyKey   = &kYGProxyKey;
static const void *kYGCheckedKey = &kYGCheckedKey;

static NSString *const kYGSectionHeader = @"顶部徽标 · YG";
static NSString *const kYGSectionFooter = @"点进去调名称、图标、大小、圆角、位置、颜色和液态玻璃。";

static const NSInteger kYGRowCount = 1;

#pragma mark - 中转数据源

@interface YGBadgeTableProxy : NSObject <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, weak) id originalDataSource;
@property (nonatomic, weak) id originalDelegate;
@property (nonatomic, weak) UITableView *tableView;
@property (nonatomic, weak) UIViewController *hostController;
@end

@implementation YGBadgeTableProxy

- (NSInteger)yg_originalSectionCount {
    id ds = self.originalDataSource;
    UITableView *tv = self.tableView;
    if ([ds respondsToSelector:@selector(numberOfSectionsInTableView:)]) {
        return [ds numberOfSectionsInTableView:tv];
    }
    return 1;
}

- (BOOL)yg_isOwnSection:(NSInteger)section {
    return section >= [self yg_originalSectionCount];
}

#pragma mark UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self yg_originalSectionCount] + 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if ([self yg_isOwnSection:section]) return kYGRowCount;

    id ds = self.originalDataSource;
    if ([ds respondsToSelector:@selector(tableView:numberOfRowsInSection:)]) {
        return [ds tableView:tableView numberOfRowsInSection:section];
    }
    return 0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOwnSection:indexPath.section]) {
        return [self yg_cellForRow:indexPath.row tableView:tableView];
    }

    id ds = self.originalDataSource;
    if ([ds respondsToSelector:@selector(tableView:cellForRowAtIndexPath:)]) {
        return [ds tableView:tableView cellForRowAtIndexPath:indexPath];
    }
    return [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if ([self yg_isOwnSection:section]) return kYGSectionHeader;

    id ds = self.originalDataSource;
    if ([ds respondsToSelector:@selector(tableView:titleForHeaderInSection:)]) {
        return [ds tableView:tableView titleForHeaderInSection:section];
    }
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if ([self yg_isOwnSection:section]) return kYGSectionFooter;

    id ds = self.originalDataSource;
    if ([ds respondsToSelector:@selector(tableView:titleForFooterInSection:)]) {
        return [ds tableView:tableView titleForFooterInSection:section];
    }
    return nil;
}

#pragma mark UITableViewDelegate

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOwnSection:indexPath.section]) return 50.0;

    id d = self.originalDelegate;
    if ([d respondsToSelector:@selector(tableView:heightForRowAtIndexPath:)]) {
        return [d tableView:tableView heightForRowAtIndexPath:indexPath];
    }
    id ds = self.originalDataSource;
    if ([ds respondsToSelector:@selector(tableView:heightForRowAtIndexPath:)]) {
        return [ds tableView:tableView heightForRowAtIndexPath:indexPath];
    }
    return tableView.rowHeight;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOwnSection:indexPath.section]) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        [self yg_openPanel];
        return;
    }

    id d = self.originalDelegate;
    if ([d respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
        [d tableView:tableView didSelectRowAtIndexPath:indexPath];
    }
}

- (NSIndexPath *)tableView:(UITableView *)tableView willSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOwnSection:indexPath.section]) return indexPath;

    id d = self.originalDelegate;
    if ([d respondsToSelector:@selector(tableView:willSelectRowAtIndexPath:)]) {
        return [d tableView:tableView willSelectRowAtIndexPath:indexPath];
    }
    return indexPath;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOwnSection:indexPath.section]) return;

    id d = self.originalDelegate;
    if ([d respondsToSelector:@selector(tableView:willDisplayCell:forRowAtIndexPath:)]) {
        [d tableView:tableView willDisplayCell:cell forRowAtIndexPath:indexPath];
    }
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOwnSection:indexPath.section]) return NO;

    id d = self.originalDelegate;
    if ([d respondsToSelector:@selector(tableView:canEditRowAtIndexPath:)]) {
        return [d tableView:tableView canEditRowAtIndexPath:indexPath];
    }
    return NO;
}

#pragma mark 其余方法原样转发

- (BOOL)respondsToSelector:(SEL)aSelector {
    if ([super respondsToSelector:aSelector]) return YES;
    if ([self.originalDataSource respondsToSelector:aSelector]) return YES;
    if ([self.originalDelegate respondsToSelector:aSelector]) return YES;
    return NO;
}

- (id)forwardingTargetForSelector:(SEL)aSelector {
    if ([self.originalDataSource respondsToSelector:aSelector]) return self.originalDataSource;
    if ([self.originalDelegate respondsToSelector:aSelector]) return self.originalDelegate;
    return nil;
}

#pragma mark - 变更推送 / 延迟写盘

- (void)yg_pushChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:YGBadgeConfigChangedNotification
                                                        object:[YGBadgeConfig shared]];
}

- (void)yg_scheduleSave {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(yg_doSave)
                                               object:nil];
    [self performSelector:@selector(yg_doSave) withObject:nil afterDelay:0.6];
}

- (void)yg_doSave {
    [[YGBadgeConfig shared] save];
}

#pragma mark - 变更推送 / 延迟写盘

- (void)yg_pushChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:YGBadgeConfigChangedNotification
                                                        object:[YGBadgeConfig shared]];
}

#pragma mark 我们自己的那一行

- (NSString *)yg_summary {
    YGBadgeConfig *config = [YGBadgeConfig shared];
    if (!config.enabled) return @"已关闭";
    NSString *name = config.name.length > 0 ? config.name : @"无名称";
    return [NSString stringWithFormat:@"%@ · %.2f×", name, config.pillSize];
}

- (UITableViewCell *)yg_cellForRow:(NSInteger)row tableView:(UITableView *)tableView {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                                   reuseIdentifier:nil];
    cell.textLabel.text = @"顶部徽标";
    cell.textLabel.font = [UIFont systemFontOfSize:16.0];
    cell.detailTextLabel.text = [self yg_summary];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)yg_openPanel {
    UIViewController *host = self.hostController;
    if (!host) return;

    YGBadgePanelController *panel = [YGBadgePanelController panel];
    panel.hostTableView = self.tableView;

    UINavigationController *nav = host.navigationController;
    if (nav) {
        [nav pushViewController:panel animated:YES];
        return;
    }
    UINavigationController *wrapper = [[UINavigationController alloc] initWithRootViewController:panel];
    wrapper.modalPresentationStyle = UIModalPresentationFormSheet;
    [host presentViewController:wrapper animated:YES completion:nil];
}

@end

#pragma mark - 嗅探与注入

@implementation YGBadgeSettings

+ (instancetype)shared {
    static YGBadgeSettings *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[YGBadgeSettings alloc] init];
    });
    return instance;
}

- (void)inspectTableView:(UITableView *)tableView {
    if (objc_getAssociatedObject(tableView, kYGProxyKey)) return;    // 已注入
    if (!tableView.window) return;                                   // 还没上屏
    if (tableView.numberOfSections < 1) return;                       // 数据没加载完
    if (objc_getAssociatedObject(tableView, kYGCheckedKey)) return;   // 已判定不是设置页

    UIViewController *host = [self viewControllerForTableView:tableView];
    if (!host) return;

    if (![self isSettingsController:host]) {
        if (host.title.length > 0) {
            objc_setAssociatedObject(tableView, kYGCheckedKey, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }

    [self installOnTableView:tableView];
}

- (UIViewController *)viewControllerForTableView:(UITableView *)tableView {
    UIResponder *responder = tableView;
    while (responder) {
        if ([responder isKindOfClass:[UIViewController class]]) {
            return (UIViewController *)responder;
        }
        responder = responder.nextResponder;
    }
    return nil;
}

- (BOOL)isSettingsController:(UIViewController *)vc {
    NSString *title = vc.title;
    if (title.length) {
        for (NSString *word in @[ @"设置", @"設定", @"Settings", @"更多设置" ]) {
            if ([title isEqualToString:word] || [title containsString:word]) return YES;
        }
    }

    NSString *className = NSStringFromClass(vc.class);
    if (className.length) {
        if ([className.lowercaseString containsString:@"setting"]) return YES;
    }
    return NO;
}

- (void)installOnTableView:(UITableView *)tableView {
    YGBadgeTableProxy *proxy = [[YGBadgeTableProxy alloc] init];
    proxy.originalDataSource = tableView.dataSource;
    proxy.originalDelegate = tableView.delegate;
    proxy.tableView = tableView;
    proxy.hostController = [self viewControllerForTableView:tableView];

    // 表格只 weak 持有 dataSource/delegate，中转对象必须自己强引用
    objc_setAssociatedObject(tableView, kYGProxyKey, proxy, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    tableView.dataSource = proxy;
    tableView.delegate = proxy;

    NSLog(@"[DouyinTopBadge] 已在 %@ 注入设置项", NSStringFromClass([tableView class]));

    // layoutSubviews 里 reloadData 会撞内部一致性断言，推到下一个 runloop
    dispatch_async(dispatch_get_main_queue(), ^{
        UITableView *tv = proxy.tableView;
        if (!tv) return;
        [UIView performWithoutAnimation:^{
            [tv reloadData];
        }];
    });
}

@end
