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

static NSArray *YGSectionDataArrayHook(id self, SEL _cmd) {
    if (!YGOrigSectionDataArray) return nil;
    NSArray *sections = ((NSArray *(*)(id, SEL))YGOrigSectionDataArray)(self, _cmd);
    if (![sections isKindOfClass:NSArray.class]) return sections;

    BOOL isMainSettingsPage = NO;
    BOOL alreadyThere = NO;
    for (id section in sections) {
        NSString *header = YGSafeValue(section, @"sectionHeaderTitle");
        if (![header isKindOfClass:NSString.class]) continue;
        if ([header isEqualToString:@"账号"]) isMainSettingsPage = YES;
        if ([header isEqualToString:kYGSectionTitle]) alreadyThere = YES;
    }
    if (!isMainSettingsPage || alreadyThere) return sections;

    Class itemClass = NSClassFromString(@"AWESettingItemModel");
    Class sectionClass = NSClassFromString(@"AWESettingSectionModel");
    if (!itemClass || !sectionClass) return sections;

    id entry = [[itemClass alloc] init];
    YGSafeSet(entry, @"identifier", kYGRowIdentifier);
    YGSafeSet(entry, @"title", kYGRowTitle);
    YGSafeSet(entry, @"detail", [YGBadgePanelController version]);
    YGSafeSet(entry, @"type", @0);
    YGSafeSet(entry, @"svgIconImageName", kYGEntryIcon);
    YGSafeSet(entry, @"cellType", @26);
    YGSafeSet(entry, @"colorStyle", @0);
    YGSafeSet(entry, @"isEnable", @YES);

    __weak id weakViewModel = self;
    void (^tapBlock)(void) = ^{
        id viewModel = weakViewModel;
        UIViewController *presenter = nil;
        id delegate = YGSafeValue(viewModel, @"controllerDelegate");
        if ([delegate isKindOfClass:UIViewController.class]) presenter = (UIViewController *)delegate;
        if (!presenter) presenter = YGTopController();
        [YGBadgePanelController openFrom:presenter];
    };
    YGSafeSet(entry, @"cellTappedBlock", tapBlock);

    id newSection = [[sectionClass alloc] init];
    YGSafeSet(newSection, @"itemArray", @[ entry ]);
    YGSafeSet(newSection, @"type", @0);
    YGSafeSet(newSection, @"sectionHeaderHeight", @40);
    YGSafeSet(newSection, @"sectionHeaderTitle", kYGSectionTitle);

    NSMutableArray *result = [sections mutableCopy];
    [result insertObject:newSection atIndex:0];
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

    // class_replaceMethod：如果 sectionDataArray 是从父类继承来的，只在 AWESettingsViewModel
    // 上加自己的实现，不会动到父类；method_setImplementation 则会改到父类那份。
    YGOrigSectionDataArray = method_getImplementation(method);
    class_replaceMethod(viewModelClass, @selector(sectionDataArray), (IMP)YGSectionDataArrayHook,
                        method_getTypeEncoding(method));
    NSLog(@"[DouyinTopBadge] 设置入口已挂上（AWESettingsViewModel.sectionDataArray）");
}

@end
