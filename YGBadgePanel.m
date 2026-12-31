//
//  YGBadgePanel.m
//  DouyinTopBadge
//
//  自己的二级页：分组表 + 系统取色盘。
//  分组：
//    基本   —— 开关 / 名称 / 图标
//    尺寸与位置 —— 大小 / 圆角 / 上下位置 / 对齐系统时间
//    外观   —— 液态玻璃 / 胶囊底色 / 文字颜色
//    关于   —— 版本和当前配置路径
//

#import "YGBadgePanel.h"
#import "YGBadgeConfig.h"

static NSString *const kYGPanelTitle = @"顶部徽标";
static NSString *const kYGVersion = @"1.8.2";

typedef NS_ENUM(NSInteger, YGPanelSection) {
    YGSectionBasic = 0,
    YGSectionLayout,
    YGSectionAppearance,
    YGSectionAbout,
    YGSectionCount,
};

typedef NS_ENUM(NSInteger, YGBasicRow) {
    YGRowEnabled = 0,
    YGRowName,
    YGRowIcon,
};

typedef NS_ENUM(NSInteger, YGLayoutRow) {
    YGRowSize = 0,
    YGRowCorner,
    YGRowOffset,
    YGRowAlign,
};

typedef NS_ENUM(NSInteger, YGAppearanceRow) {
    YGRowGlass = 0,
    YGRowPillColor,
    YGRowTextColor,
};

@interface YGBadgePanelController () <UIColorPickerViewControllerDelegate>
@property (nonatomic, assign) BOOL editingTextColor;
@end

@implementation YGBadgePanelController

+ (instancetype)panel {
    YGBadgePanelController *panel = [[YGBadgePanelController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    return panel;
}

+ (NSString *)version {
    return kYGVersion;
}

+ (void)openFrom:(nullable UIViewController *)presenter {
    if (!presenter) return;

    YGBadgePanelController *panel = [self panel];
    UINavigationController *nav = presenter.navigationController;
    if (nav) {
        [nav pushViewController:panel animated:YES];
        return;
    }
    UINavigationController *wrapper = [[UINavigationController alloc] initWithRootViewController:panel];
    wrapper.modalPresentationStyle = UIModalPresentationFormSheet;
    [presenter presentViewController:wrapper animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = kYGPanelTitle;
    self.tableView.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self yg_save];
    if (self.hostTableView) [self.hostTableView reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

#pragma mark - 变更推送 / 延迟写盘

- (void)yg_pushChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:YGBadgeConfigChangedNotification
                                                        object:[YGBadgeConfig shared]];
}

- (void)yg_scheduleSave {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(yg_save)
                                               object:nil];
    [self performSelector:@selector(yg_save) withObject:nil afterDelay:0.6];
}

- (void)yg_save {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(yg_save)
                                               object:nil];
    [[YGBadgeConfig shared] save];
}

- (void)yg_haptic {
    if (@available(iOS 10.0, *)) {
        UIImpactFeedbackGenerator *gen =
            [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [gen impactOccurred];
    }
}

#pragma mark - 数据源

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return YGSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case YGSectionBasic:      return 3;
        case YGSectionLayout:     return 4;
        case YGSectionAppearance: return 3;
        default:                  return 1;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case YGSectionBasic:      return @"基本";
        case YGSectionLayout:     return @"尺寸与位置";
        case YGSectionAppearance: return @"外观";
        default:                  return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section != YGSectionAbout) return nil;

    YGBadgeConfig *config = [YGBadgeConfig shared];
    NSString *path = config.sourcePath.length ? config.sourcePath : @"还没写盘，改动后自动创建";
    return [NSString stringWithFormat:@"DouyinTopBadge %@ · 配置：%@", kYGVersion, path];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 50.0;
}

#pragma mark - 单元格

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                                   reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.font = [UIFont systemFontOfSize:16.0];

    YGBadgeConfig *config = [YGBadgeConfig shared];

    if (indexPath.section == YGSectionBasic) {
        switch (indexPath.row) {
            case YGRowEnabled: {
                cell.textLabel.text = @"显示徽标";
                UISwitch *toggle = [[UISwitch alloc] init];
                toggle.on = config.enabled;
                [toggle addTarget:self action:@selector(yg_enabledChanged:)
                 forControlEvents:UIControlEventValueChanged];
                cell.accessoryView = toggle;
                break;
            }
            case YGRowName: {
                cell.textLabel.text = @"名称";
                UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 170, 32)];
                field.text = config.name;
                field.textAlignment = NSTextAlignmentRight;
                field.placeholder = @"抖音";
                field.font = [UIFont systemFontOfSize:16.0];
                field.returnKeyType = UIReturnKeyDone;
                field.clearButtonMode = UITextFieldViewModeWhileEditing;
                [field addTarget:self action:@selector(yg_nameChanged:)
                forControlEvents:UIControlEventEditingChanged];
                cell.accessoryView = field;
                break;
            }
            case YGRowIcon: {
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
            default: break;
        }
        return cell;
    }

    if (indexPath.section == YGSectionLayout) {
        switch (indexPath.row) {
            case YGRowSize: {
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
            case YGRowCorner: {
                NSInteger percent = (NSInteger)lround(config.cornerRatio * 100.0);
                cell.textLabel.text = [NSString stringWithFormat:@"圆角  %ld%%", (long)percent];
                UISlider *slider = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 150, 32)];
                slider.minimumValue = 0.0;
                slider.maximumValue = 50.0;      // 50% ≈ 完整药丸
                slider.value = (float)percent;
                [slider addTarget:self action:@selector(yg_cornerChanged:)
                  forControlEvents:UIControlEventValueChanged];
                [slider addTarget:self action:@selector(yg_sliderTouchedUp:)
                  forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
                cell.accessoryView = slider;
                break;
            }
            case YGRowOffset: {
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
            case YGRowAlign: {
                cell.textLabel.text = @"对齐系统时间";
                UISwitch *toggle = [[UISwitch alloc] init];
                NSString *mode = config.alignMode ?: @"";
                BOOL clock;
                if ([mode isEqualToString:@"clock"]) clock = YES;
                else if ([mode isEqualToString:@"below"]) clock = NO;
                else clock = YES;      // 自动模式先按"对齐"显示，一拨就写死
                toggle.on = clock;
                [toggle addTarget:self action:@selector(yg_alignChanged:)
                  forControlEvents:UIControlEventValueChanged];
                cell.accessoryView = toggle;
                break;
            }
            default: break;
        }
        return cell;
    }

    if (indexPath.section == YGSectionAppearance) {
        switch (indexPath.row) {
            case YGRowGlass: {
                cell.textLabel.text = @"液态玻璃";
                UISwitch *toggle = [[UISwitch alloc] init];
                toggle.on = config.glass;
                [toggle addTarget:self action:@selector(yg_glassChanged:)
                 forControlEvents:UIControlEventValueChanged];
                cell.accessoryView = toggle;
                break;
            }
            case YGRowPillColor: {
                cell.textLabel.text = @"胶囊底色";
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
                cell.detailTextLabel.text = [self yg_hexOfColor:config.pillColor];
                cell.accessoryView = [self yg_swatchForColor:config.pillColor];
                break;
            }
            case YGRowTextColor: {
                cell.textLabel.text = @"文字颜色";
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
                cell.detailTextLabel.text = [self yg_hexOfColor:config.textColor];
                cell.accessoryView = [self yg_swatchForColor:config.textColor];
                break;
            }
            default: break;
        }
        return cell;
    }

    // 关于
    cell.textLabel.text = @"版本";
    cell.detailTextLabel.text = kYGVersion;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

- (UIView *)yg_swatchForColor:(UIColor *)color {
    UIView *swatch = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 44, 28)];
    swatch.backgroundColor = color;
    swatch.layer.cornerRadius = 7.0;
    swatch.layer.borderWidth = 1.0;
    swatch.layer.borderColor = [UIColor separatorColor].CGColor;
    swatch.layer.masksToBounds = YES;
    return swatch;
}

- (NSString *)yg_hexOfColor:(UIColor *)color {
    CGFloat r = 1, g = 1, b = 1, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return @"#FFFFFF";
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}

#pragma mark - 点击

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section != YGSectionAppearance) return;
    if (indexPath.row != YGRowPillColor && indexPath.row != YGRowTextColor) return;

    self.editingTextColor = (indexPath.row == YGRowTextColor);

    Class pickerClass = NSClassFromString(@"UIColorPickerViewController");
    if (!pickerClass) return;

    if (@available(iOS 14.0, *)) {
        UIColorPickerViewController *picker = [[UIColorPickerViewController alloc] init];
        picker.delegate = self;
        picker.supportsAlpha = NO;
        YGBadgeConfig *config = [YGBadgeConfig shared];
        picker.selectedColor = self.editingTextColor ? config.textColor : config.pillColor;
        [self presentViewController:picker animated:YES completion:nil];
    }
}

#pragma mark - UIColorPickerViewControllerDelegate

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController {
    [self yg_applyPickedColor:viewController.selectedColor];

    // 取色时表格在下面，顺手把色块和 hex 也刷了
    [self.tableView reloadRowsAtIndexPaths:@[ [NSIndexPath indexPathForRow:(self.editingTextColor ? YGRowTextColor : YGRowPillColor)
                                                                 inSection:YGSectionAppearance] ]
                          withRowAnimation:UITableViewRowAnimationNone];
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController {
    [self yg_applyPickedColor:viewController.selectedColor];
    [self yg_save];
}

- (void)yg_applyPickedColor:(UIColor *)color {
    if (!color) return;
    YGBadgeConfig *config = [YGBadgeConfig shared];
    if (self.editingTextColor) config.textColor = color;
    else config.pillColor = color;

    [self yg_pushChange];
    [self yg_scheduleSave];
}

#pragma mark - 回调

- (void)yg_enabledChanged:(UISwitch *)sender {
    [YGBadgeConfig shared].enabled = sender.on;
    [self yg_pushChange];
    [self yg_scheduleSave];
    [self yg_haptic];
}

- (void)yg_nameChanged:(UITextField *)sender {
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

- (UITableViewCell *)yg_cellContainingView:(UIView *)view {
    UIView *v = view;
    while (v) {
        if ([v isKindOfClass:[UITableViewCell class]]) return (UITableViewCell *)v;
        v = v.superview;
    }
    return nil;
}

@end
