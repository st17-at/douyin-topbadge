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
static const void *kYGVCVisitedKey = &kYGVCVisitedKey;

static NSString *const kYGRowTitle = @"顶部徽标";      // 跟「隐私设置」那些同一级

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

- (NSInteger)yg_lastOriginalSection {
    NSInteger count = [self yg_originalSectionCount];
    return count > 0 ? count - 1 : 0;
}

- (NSInteger)yg_originalRowCount:(NSInteger)section {
    id ds = self.originalDataSource;
    if ([ds respondsToSelector:@selector(tableView:numberOfRowsInSection:)]) {
        return [ds tableView:self.tableView numberOfRowsInSection:section];
    }
    return 0;
}

/// 我们的那一行挂在最后一组的末尾，样式跟「隐私设置」「账号与安全」一样
- (BOOL)yg_isOurRow:(NSIndexPath *)indexPath {
    NSInteger last = [self yg_lastOriginalSection];
    if (indexPath.section != last) return NO;
    return indexPath.row >= [self yg_originalRowCount:last];
}

#pragma mark UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    NSInteger count = [self yg_originalSectionCount];
    return count > 0 ? count : 1;          // 不新增组，只往最后一组塞一行
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger original = [self yg_originalRowCount:section];
    if (section == [self yg_lastOriginalSection]) return original + 1;
    return original;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOurRow:indexPath]) {
        return [self yg_cellForRow:0 tableView:tableView];
    }

    id ds = self.originalDataSource;
    if ([ds respondsToSelector:@selector(tableView:cellForRowAtIndexPath:)]) {
        return [ds tableView:tableView cellForRowAtIndexPath:indexPath];
    }
    return [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    id ds = self.originalDataSource;
    if ([ds respondsToSelector:@selector(tableView:titleForHeaderInSection:)]) {
        return [ds tableView:tableView titleForHeaderInSection:section];
    }
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    id ds = self.originalDataSource;
    if ([ds respondsToSelector:@selector(tableView:titleForFooterInSection:)]) {
        return [ds tableView:tableView titleForFooterInSection:section];
    }
    return nil;
}

#pragma mark UITableViewDelegate

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOurRow:indexPath]) return 50.0;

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
    if ([self yg_isOurRow:indexPath]) {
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
    if ([self yg_isOurRow:indexPath]) return indexPath;

    id d = self.originalDelegate;
    if ([d respondsToSelector:@selector(tableView:willSelectRowAtIndexPath:)]) {
        return [d tableView:tableView willSelectRowAtIndexPath:indexPath];
    }
    return indexPath;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOurRow:indexPath]) return;

    id d = self.originalDelegate;
    if ([d respondsToSelector:@selector(tableView:willDisplayCell:forRowAtIndexPath:)]) {
        [d tableView:tableView willDisplayCell:cell forRowAtIndexPath:indexPath];
    }
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self yg_isOurRow:indexPath]) return NO;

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
    cell.textLabel.text = kYGRowTitle;
    cell.textLabel.font = [UIFont systemFontOfSize:17.0];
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

- (void)inspectViewController:(UIViewController *)viewController {
    if (!viewController || !viewController.isViewLoaded) return;
    if (objc_getAssociatedObject(viewController, kYGVCVisitedKey)) return;

    if (![self isSettingsController:viewController]) {
        // 标题还没设好时不写死结论，留给下一次 appearance 再判
        if (viewController.title.length > 0) {
            objc_setAssociatedObject(viewController, kYGVCVisitedKey, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }

    UITableView *tableView = [self tableViewInView:viewController.view depth:0];
    if (!tableView) return;
    if (objc_getAssociatedObject(tableView, kYGProxyKey)) return;

    [self installOnTableView:tableView host:viewController];
    objc_setAssociatedObject(viewController, kYGVCVisitedKey, @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

/// 在控制器自己的视图树里找那张表，最多往下 8 层
- (nullable UITableView *)tableViewInView:(UIView *)view depth:(NSInteger)depth {
    if (!view || depth > 8) return nil;
    if ([view isKindOfClass:[UITableView class]]) return (UITableView *)view;

    for (UIView *subview in view.subviews) {
        UITableView *found = [self tableViewInView:subview depth:depth + 1];
        if (found) return found;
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

- (void)installOnTableView:(UITableView *)tableView host:(UIViewController *)host {
    YGBadgeTableProxy *proxy = [[YGBadgeTableProxy alloc] init];
    proxy.originalDataSource = tableView.dataSource;
    proxy.originalDelegate = tableView.delegate;
    proxy.tableView = tableView;
    proxy.hostController = host;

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
