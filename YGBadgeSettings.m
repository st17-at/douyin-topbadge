//
//  YGBadgeSettings.m
//  DouyinTopBadge
//
//  入口：hook AWESettingsViewModel 的 -sectionDataArray。
//  抖音「设置」主页靠「账号」这个分组标题认；认出来后在最前面插一个新分组「插件」，
//  分组里一行「顶部徽标」，cellTappedBlock 里 push 自己的二级页。
//
//  这条路线来自两个现成的参考实现，类名和字段都是抖音自己的：
//    huami1314/DYYY       的 DYYYSettings.xm
//    HierarchThurs/DYKiller 的 src/Settings/DKSettingsMenu.xm
//
//  不依赖 Logos：纯 method_setImplementation，属性全走 KVC，避免和抖音的头文件绑死。
//  任何一步拿不到类/方法都安静退回，抖音设置页照常工作。
//

#import "YGBadgeSettings.h"
#import "YGBadgeConfig.h"
#import "YGBadgePanel.h"
#import <objc/runtime.h>

static IMP YGOrigSectionDataArray = NULL;

static NSString *const kYGSectionTitle = @"插件";
static NSString *const kYGRowTitle = @"顶部徽标";
static NSString *const kYGRowIdentifier = @"YGBadgeTopBadge";
static NSString *const kYGEntryIcon = @"ic_gearsimplify_outlined_20";

#pragma mark - 小工具

static id YGSafeValue(id object, NSString *key) {
    if (!object || key.length == 0) return nil;
    @try {
        return [object valueForKey:key];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static void YGSafeSet(id object, NSString *key, id value) {
    if (!object || key.length == 0 || !value) return;
    @try {
        [object setValue:value forKey:key];
    } @catch (__unused NSException *exception) {
    }
}

/// 找当前最上层控制器，push 我们的二级页用
static UIViewController *YGTopController(void) {
    UIApplication *app = [UIApplication sharedApplication];
    UIWindow *window = nil;

    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            UIWindowScene *windowScene = (UIWindowScene *)scene;
            for (UIWindow *candidate in windowScene.windows) {
                if (candidate.isKeyWindow) { window = candidate; break; }
            }
            if (window) break;
        }
    }
    if (!window) window = app.keyWindow;

    UIViewController *top = window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    while (top.navigationController.topViewController) {
        UIViewController *navTop = top.navigationController.topViewController;
        if (navTop == top) break;
        top = navTop;
    }
    return top;
}

#pragma mark - 入口构建

static NSString *YGSectionHeader(id section) {
    id header = YGSafeValue(section, @"sectionHeaderTitle");
    return [header isKindOfClass:NSString.class] ? (NSString *)header : nil;
}

static NSArray *YGSectionItems(id section) {
    id items = YGSafeValue(section, @"itemArray");
    return [items isKindOfClass:NSArray.class] ? (NSArray *)items : nil;
}

/// 主设置页的判定：分组标题含「账号」，或者某一行是「隐私设置 / 账号与安全」。
/// 不同抖音版本分组标题不完全一样，所以用包含判断，不走精确相等。
static BOOL YGIsMainSettingsPage(NSArray *sections) {
    for (id section in sections) {
        NSString *header = YGSectionHeader(section);
        if (header.length && [header containsString:@"账号"]) return YES;

        for (id item in YGSectionItems(section)) {
            NSString *title = YGSafeValue(item, @"title");
            if (![title isKindOfClass:NSString.class]) continue;
            if ([title containsString:@"隐私设置"] || [title containsString:@"账号与安全"]) return YES;
        }
    }
    return NO;
}

static id YGMakeEntry(Class itemClass, id viewModel) {
    id entry = [[itemClass alloc] init];
    YGSafeSet(entry, @"identifier", kYGRowIdentifier);
    YGSafeSet(entry, @"title", kYGRowTitle);
    YGSafeSet(entry, @"detail", [YGBadgePanelController version]);
    YGSafeSet(entry, @"type", @0);
    YGSafeSet(entry, @"svgIconImageName", kYGEntryIcon);
    YGSafeSet(entry, @"cellType", @26);
    YGSafeSet(entry, @"colorStyle", @0);
    YGSafeSet(entry, @"isEnable", @YES);

    __weak id weakViewModel = viewModel;
    void (^tapBlock)(void) = ^{
        id vm = weakViewModel;
        UIViewController *presenter = nil;
        id delegate = YGSafeValue(vm, @"controllerDelegate");
        if ([delegate isKindOfClass:UIViewController.class]) presenter = (UIViewController *)delegate;
        if (!presenter) presenter = YGTopController();
        [YGBadgePanelController openFrom:presenter];
    };
    YGSafeSet(entry, @"cellTappedBlock", tapBlock);
    return entry;
}

static NSArray *YGSectionDataArrayHook(id self, SEL _cmd) {
    if (!YGOrigSectionDataArray) return nil;
    NSArray *sections = ((NSArray *(*)(id, SEL))YGOrigSectionDataArray)(self, _cmd);
    if (![sections isKindOfClass:NSArray.class] || sections.count == 0) return sections;

    if (!YGIsMainSettingsPage(sections)) return sections;

    Class itemClass = NSClassFromString(@"AWESettingItemModel");
    Class sectionClass = NSClassFromString(@"AWESettingSectionModel");
    if (!itemClass || !sectionClass) return sections;

    // 找现成的「插件」分组：DouyinBlur / DYYY 等也会建同名分组，
    // 这时要往它里面加一行，而不是直接跳过。
    NSUInteger pluginIndex = NSNotFound;
    for (NSUInteger i = 0; i < sections.count; i++) {
        NSString *header = YGSectionHeader(sections[i]);
        if (header && [header isEqualToString:kYGSectionTitle]) {
            pluginIndex = i;
            break;
        }
    }

    id entry = YGMakeEntry(itemClass, self);
    NSMutableArray *result = [sections mutableCopy];

    if (pluginIndex != NSNotFound) {
        id existingSection = sections[pluginIndex];
        NSArray *items = YGSectionItems(existingSection) ?: @[];

        // 已经有我们这一行了就别重复加
        for (id item in items) {
            NSString *identifier = YGSafeValue(item, @"identifier");
            if ([identifier isKindOfClass:NSString.class] && [identifier isEqualToString:kYGRowIdentifier]) {
                return sections;
            }
        }

        id merged = [[[existingSection class] alloc] init];
        id type = YGSafeValue(existingSection, @"type");
        id headerHeight = YGSafeValue(existingSection, @"sectionHeaderHeight");
        id footerTitle = YGSafeValue(existingSection, @"sectionFooterTitle");
        id newFooter = YGSafeValue(existingSection, @"useNewFooterLayout");
        if (type) YGSafeSet(merged, @"type", type);
        if (headerHeight) YGSafeSet(merged, @"sectionHeaderHeight", headerHeight);
        if (footerTitle) YGSafeSet(merged, @"sectionFooterTitle", footerTitle);
        if (newFooter) YGSafeSet(merged, @"useNewFooterLayout", newFooter);
        YGSafeSet(merged, @"sectionHeaderTitle", kYGSectionTitle);
        YGSafeSet(merged, @"itemArray", [items arrayByAddingObject:entry]);

        result[pluginIndex] = merged;
        NSLog(@"[DouyinTopBadge] 入口并入已有「插件」分组（第 %lu 组）", (unsigned long)pluginIndex);
        return result;
    }

    id newSection = [[sectionClass alloc] init];
    YGSafeSet(newSection, @"itemArray", @[ entry ]);
    YGSafeSet(newSection, @"type", @0);
    YGSafeSet(newSection, @"sectionHeaderHeight", @40);
    YGSafeSet(newSection, @"sectionHeaderTitle", kYGSectionTitle);

    [result insertObject:newSection atIndex:0];
    NSLog(@"[DouyinTopBadge] 已插入「插件」分组");
    return result;
}

#pragma mark -

@implementation YGBadgeSettings

+ (instancetype)shared {
    static YGBadgeSettings *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[YGBadgeSettings alloc] init];
    });
    return instance;
}

- (void)install {
    if (YGOrigSectionDataArray) return;

    Class viewModelClass = NSClassFromString(@"AWESettingsViewModel");
    if (!viewModelClass) {
        // 类还没注册好就下一拍再试（只试 20 次，失败就算了）
        static NSInteger attempts = 0;
        if (attempts++ < 20) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [self install];
            });
        }
        return;
    }

    Method method = class_getInstanceMethod(viewModelClass, @selector(sectionDataArray));
    if (!method) return;

    YGOrigSectionDataArray = method_getImplementation(method);
    class_replaceMethod(viewModelClass, @selector(sectionDataArray), (IMP)YGSectionDataArrayHook,
                        method_getTypeEncoding(method));
    NSLog(@"[DouyinTopBadge] 设置入口已挂上（AWESettingsViewModel.sectionDataArray）");
}

@end
