//
//  YGBadgeMain.m
//  DouyinTopBadge
//
//  入口三个约束（跟 DouyinBlur 一致）：
//    1. 不依赖 Logos / substrate —— 一个 dylib 就够，TrollStore / TrollFools 注入也能跑
//    2. 不用 constructor 当唯一入口 —— 主入口是 ObjC +load，镜像加载后 runtime 一定调它
//    3. 不 hook 抖音自己的类 —— 只在 UITableView 的 layoutSubviews 上嗅探设置页，
//       徽标本身是自己加的一个 UIWindow
//

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "YGBadgeConfig.h"
#import "YGBadgeSettings.h"
#import "YGBadgeView.h"

static UIWindow    *YGWindow = nil;
static YGBadgeView *YGView   = nil;
static NSTimer     *YGWatch  = nil;

static BOOL  YGLayoutHookInstalled = NO;
static IMP   YGOrigLayoutSubviews = NULL;

#pragma mark - 设置页嗅探

static void YGLayoutSubviewsHook(UITableView *self, SEL _cmd) {
    if (YGOrigLayoutSubviews) {
        ((void (*)(id, SEL))YGOrigLayoutSubviews)(self, _cmd);
    }
    [[YGBadgeSettings shared] inspectTableView:self];
}

static void YGInstallLayoutHook(void) {
    if (YGLayoutHookInstalled) return;
    YGLayoutHookInstalled = YES;

    Class tableViewClass = objc_getClass("UITableView");
    if (!tableViewClass) return;

    Method method = class_getInstanceMethod(tableViewClass, @selector(layoutSubviews));
    if (!method) return;

    YGOrigLayoutSubviews = method_setImplementation(method, (IMP)YGLayoutSubviewsHook);
}

#pragma mark - 找场景

static UIWindowScene *YGForegroundScene(void) {
    UIApplication *app = [UIApplication sharedApplication];
    UIWindowScene *fallback = nil;

    for (UIScene *scene in app.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        if (windowScene.activationState == UISceneActivationStateForegroundActive) {
            return windowScene;
        }
        if (!fallback) fallback = windowScene;
    }
    return fallback;
}

#pragma mark - 装窗口

static BOOL YGInstallBadge(void) {
    if (YGWindow) {
        YGWindow.hidden = NO;
        return YES;
    }

    UIWindowScene *scene = YGForegroundScene();
    if (!scene) return NO;

    UIWindow *window = [[UIWindow alloc] initWithWindowScene:scene];
    window.frame = scene.coordinateSpace.bounds;
    window.windowLevel = UIWindowLevelStatusBar + 100.0;    // 压在状态栏之上
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = NO;                     // 手势全部落回抖音
    window.rootViewController = [[UIViewController alloc] init];
    window.rootViewController.view.backgroundColor = [UIColor clearColor];
    window.rootViewController.view.userInteractionEnabled = NO;

    YGBadgeView *view = [[YGBadgeView alloc] initWithFrame:window.bounds];
    view.config = [YGBadgeConfig shared];
    [window.rootViewController.view addSubview:view];

    // 只显示，不 makeKeyWindow —— 抖音自己的 window 仍然是 key
    window.hidden = NO;

    YGWindow = window;
    YGView = view;
    [view refresh];

    NSLog(@"[DouyinTopBadge] 已挂载：name=%@ icon=%@ config=%@",
          view.config.name, view.config.iconMode,
          view.config.sourcePath.length ? view.config.sourcePath : @"(默认值)");
    return YES;
}

static void YGRetryInstall(int attempt) {
    if (YGWindow || attempt > 60) return;
    if (YGInstallBadge()) return;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        YGRetryInstall(attempt + 1);
    });
}

#pragma mark - 热重载

static void YGStartWatching(void) {
    if (YGWatch) return;

    YGWatch = [NSTimer scheduledTimerWithTimeInterval:1.5
                                              repeats:YES
                                                block:^(NSTimer *timer) {
        YGBadgeConfig *config = [YGBadgeConfig shared];
        if (![config reloadIfChanged]) return;

        [YGView refresh];
        NSLog(@"[DouyinTopBadge] 配置重载：%@", config.sourcePath);
    }];
    YGWatch.tolerance = 0.5;
}

#pragma mark - 前后台

static void YGHandleActivation(void) {
    // 场景被系统换掉（内存吃紧 / 切号）时，我们的 window 会失效，重建一个
    if (YGWindow && YGWindow.windowScene == nil) {
        YGWindow.hidden = YES;
        YGWindow = nil;
        YGView = nil;
    }

    [[YGBadgeConfig shared] reloadIfChanged];
    [YGView refresh];
    YGRetryInstall(0);
}

#pragma mark - 主入口：+load

@interface YGBadgeBootstrap : NSObject
@end

@implementation YGBadgeBootstrap

+ (void)load {
    @autoreleasepool {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

            [center addObserverForName:UIApplicationDidFinishLaunchingNotification
                                object:nil queue:nil
                            usingBlock:^(NSNotification *note) {
                YGRetryInstall(0);
            }];

            [center addObserverForName:UIApplicationDidBecomeActiveNotification
                                object:nil queue:nil
                            usingBlock:^(NSNotification *note) {
                YGHandleActivation();
            }];

            [center addObserverForName:UISceneDidActivateNotification
                                object:nil queue:nil
                            usingBlock:^(NSNotification *note) {
                YGRetryInstall(0);
            }];

            // 设置页里拨了开关 / 拖了滑杆
            [center addObserverForName:YGBadgeConfigChangedNotification
                                object:nil queue:nil
                            usingBlock:^(NSNotification *note) {
                [YGView refresh];
            }];

            YGInstallLayoutHook();
            YGStartWatching();
            YGRetryInstall(0);
        });
    }
}

@end

#pragma mark - 兜底：构造函数

__attribute__((constructor))
static void YGBadgeConstructor(void) {
    @autoreleasepool {
        dispatch_async(dispatch_get_main_queue(), ^{
            YGInstallLayoutHook();
            YGRetryInstall(0);
        });
    }
}
