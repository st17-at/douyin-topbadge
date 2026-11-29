//
//  YGBadgeSettings.m
//  DouyinTopBadge
//
//  做法沿用 DouyinBlur 那套（类名混淆，靠类名 hook 会随版本翻车）：
//    1. 每个 UITableView 布局时往上找宿主 UIViewController；
//    2. 命中「标题=设置 / 类名含 setting」就认作设置页；
//    3. 把 dataSource / delegate 换成中转对象，原始分组索引完全不变，
//       我们永远挂在最后一组，转发是零风险的；
//    4. 在最后一组插 8 行：开关、名称、图标、大小、圆角、上下位置、对齐、液态玻璃。
//

#import "YGBadgeSettings.h"
#import "YGBadgeConfig.h"
#import <objc/runtime.h>

static const void *kYGProxyKey   = &kYGProxyKey;
static const void *kYGCheckedKey = &kYGCheckedKey;

static NSString *const kYGSectionHeader = @"顶部徽标 · YG";
static NSString *const kYGSectionFooter = @"拨完立即生效，1 秒后自动写回 plist；重启抖音也不会丢。";

static const NSInteger kYGRowCount = 8;

enum {
    kYGRowEnabled = 0,
    kYGRowName,
    kYGRowIcon,
    kYGRowSize,
    kYGRowCorner,
    kYGRowOffset,
    kYGRowAlign,
    kYGRowGlass,
};

#pragma mark - 中转数据源

@interface YGBadgeTableProxy : NSObject <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, weak) id originalDataSource;
@property (nonatomic, weak) id originalDelegate;
@property (nonatomic, weak) UITableView *tableView;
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

#pragma mark 我们自己的 7 行

- (UITableViewCell *)yg_cellForRow:(NSInteger)row tableView:(UITableView *)tableView {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                                   reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.font = [UIFont systemFontOfSize:16.0];

    YGBadgeConfig *config = [YGBadgeConfig shared];

    switch (row) {
        case kYGRowEnabled: {
            cell.textLabel.text = @"顶部徽标";
            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.on = config.enabled;
            [toggle addTarget:self action:@selector(yg_enabledChanged:)
              forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            break;
        }

        case kYGRowName: {
            cell.textLabel.text = @"名称";
            UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 160, 32)];
            field.text = config.name;
            field.textAlignment = NSTextAlignmentRight;
            field.placeholder = @"抖音";
            field.font = [UIFont systemFontOfSize:16.0];
            field.returnKeyType = UIReturnKeyDone;
            field.clearButtonMode = UITextFieldViewModeWhileEditing;
            [field addTarget:self action:@selector(yg_nameChanged:)
             forControlEvents:UIControlEventEditingChanged];
            [field addTarget:self action:@selector(yg_nameDone:)
             forControlEvents:UIControlEventEditingDidEnd];
            cell.accessoryView = field;
            break;
        }

        case kYGRowIcon: {
            cell.textLabel.text = @"图标";
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[ @"原图标", @"音符", @"无" ]];
            seg.frame = CGRectMake(0, 0, 168, 32);
            NSString *mode = config.iconMode ?: @"app";
            if ([mode isEqualToString:@"douyin"]) seg.selectedSegmentIndex = 1;
            else if ([mode isEqualToString:@"none"]) seg.selectedSegmentIndex = 2;
            else seg.selectedSegmentIndex = 0;
            [seg addTarget:self action:@selector(yg_iconChanged:)
          forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = seg;
            break;
        }

        case kYGRowSize: {
            cell.textLabel.text = [NSString stringWithFormat:@"大小  %.2f", config.pillSize];
            UISlider *slider = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 150, 32)];
            slider.minimumValue = 0.6;
            slider.maximumValue = 1.8;
            slider.value = config.pillSize;
            [slider addTarget:self action:@selector(yg_sizeChanged:)
              forControlEvents:UIControlEventValueChanged];
            [slider addTarget:self action:@selector(yg_sliderTouchedUp:)
              forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
            cell.accessoryView = slider;
            break;
        }

        case kYGRowCorner: {
            NSInteger percent = (NSInteger)lround(config.cornerRatio * 100.0);
            cell.textLabel.text = [NSString stringWithFormat:@"圆角  %ld%%", (long)percent];
            UISlider *slider = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 150, 32)];
            slider.minimumValue = 0.0;
            slider.maximumValue = 50.0;          // 50% ≈ 完整药丸
            slider.value = (float)percent;
            [slider addTarget:self action:@selector(yg_cornerChanged:)
              forControlEvents:UIControlEventValueChanged];
            [slider addTarget:self action:@selector(yg_sliderTouchedUp:)
              forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
            cell.accessoryView = slider;
            break;
        }

        case kYGRowOffset: {
            cell.textLabel.text = [NSString stringWithFormat:@"上下位置  %+.0f", config.topOffset];
            UISlider *slider = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 150, 32)];
            slider.minimumValue = -20.0;
            slider.maximumValue = 60.0;
            slider.value = config.topOffset;
            [slider addTarget:self action:@selector(yg_offsetChanged:)
              forControlEvents:UIControlEventValueChanged];
            [slider addTarget:self action:@selector(yg_sliderTouchedUp:)
              forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
            cell.accessoryView = slider;
            break;
        }

        case kYGRowAlign: {
            cell.textLabel.text = @"对齐系统时间";
            UISwitch *toggle = [[UISwitch alloc] init];
            NSString *mode = config.alignMode ?: @"";
            BOOL clock;
            if ([mode isEqualToString:@"clock"]) clock = YES;
            else if ([mode isEqualToString:@"below"]) clock = NO;
            else clock = YES;      // 自动模式下先按"对齐"显示，用户一拨就写死
            toggle.on = clock;
            [toggle addTarget:self action:@selector(yg_alignChanged:)
              forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            cell.detailTextLabel.text = @"";
            break;
        }

        case kYGRowGlass: {
            cell.textLabel.text = @"液态玻璃";
            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.on = config.glass;
            [toggle addTarget:self action:@selector(yg_glassChanged:)
              forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            break;
        }

        default:
            break;
    }

    return cell;
}

#pragma mark 回调

- (void)yg_haptic {
    if (@available(iOS 10.0, *)) {
        UIImpactFeedbackGenerator *gen =
            [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [gen impactOccurred];
    }
}

- (UITableViewCell *)yg_cellContainingView:(UIView *)view {
    UIView *v = view;
    while (v) {
        if ([v isKindOfClass:[UITableViewCell class]]) return (UITableViewCell *)v;
        v = v.superview;
    }
    return nil;
}

- (void)yg_enabledChanged:(UISwitch *)sender {
    [YGBadgeConfig shared].enabled = sender.on;
    [self yg_pushChange];
    [self yg_scheduleSave];
    [self yg_haptic];
}

- (void)yg_nameChanged:(UITextField *)sender {
    [YGBadgeConfig shared].name = sender.text ?: @"";
    [self yg_pushChange];
}

- (void)yg_nameDone:(UITextField *)sender {
    [YGBadgeConfig shared].name = sender.text ?: @"";
    [self yg_pushChange];
    [self yg_scheduleSave];
}

- (void)yg_iconChanged:(UISegmentedControl *)sender {
    NSInteger index = sender.selectedSegmentIndex;
    NSString *mode = index == 1 ? @"douyin" : (index == 2 ? @"none" : @"app");
    [YGBadgeConfig shared].iconMode = mode;
    [self yg_pushChange];
    [self yg_scheduleSave];
    [self yg_haptic];
}

- (void)yg_sizeChanged:(UISlider *)sender {
    [YGBadgeConfig shared].pillSize = sender.value;
    [self yg_pushChange];

    UITableViewCell *cell = [self yg_cellContainingView:sender];
    cell.textLabel.text = [NSString stringWithFormat:@"大小  %.2f", sender.value];
}

- (void)yg_cornerChanged:(UISlider *)sender {
    NSInteger percent = (NSInteger)lround(sender.value);
    [YGBadgeConfig shared].cornerRatio = percent / 100.0;
    [self yg_pushChange];

    UITableViewCell *cell = [self yg_cellContainingView:sender];
    cell.textLabel.text = [NSString stringWithFormat:@"圆角  %ld%%", (long)percent];
}

- (void)yg_offsetChanged:(UISlider *)sender {
    [YGBadgeConfig shared].topOffset = roundf(sender.value);
    [self yg_pushChange];

    UITableViewCell *cell = [self yg_cellContainingView:sender];
    cell.textLabel.text = [NSString stringWithFormat:@"上下位置  %+.0f", roundf(sender.value)];
}

- (void)yg_sliderTouchedUp:(UISlider *)sender {
    [self yg_scheduleSave];
}

- (void)yg_alignChanged:(UISwitch *)sender {
    [YGBadgeConfig shared].alignMode = sender.on ? @"clock" : @"below";
    [self yg_pushChange];
    [self yg_scheduleSave];
    [self yg_haptic];
}

- (void)yg_glassChanged:(UISwitch *)sender {
    [YGBadgeConfig shared].glass = sender.on;
    [self yg_pushChange];
    [self yg_scheduleSave];
    [self yg_haptic];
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
