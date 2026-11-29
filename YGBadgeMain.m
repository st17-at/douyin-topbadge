//
//  YGBadgeMain.m
//  DouyinTopBadge
//
//  入口三个约束（跟 DouyinBlur 一致）：
//    1. 不依赖 Logos / substrate —— 一个 dylib 就够，TrollStore / TrollFools 注入也能跑
//    2. 不用 constructor 当唯一入口 —— 主入口是 ObjC +load，镜像加载后 runtime 一定调它
//    3. 不 hook 抖音任何类 —— 只加一个自己的 UIWindow，风控面上改动最小
//

#import <UIKit/UIKit.h>
#import "YGBadgeConfig.h"
#import "YGBadgeView.h"

static UIWindow       *YGWindow = nil;
static YGBadgeView    *YGView   = nil;
static YGBadgeConfig  *YGConfig = nil;
static NSTimer        *YGWatch  = nil;

#pragma mark - 配置单例

static YGBadgeConfig *YGCurrentConfig(void) {
    if (!YGConfig) YGConfig = [YGBadgeConfig current];
    return YGConfig;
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
    window.windowLevel = UIWindowLevelStatusBar + 100.0;   // 压在状态栏之上
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = NO;                    // 手势全部落回抖音
    window.rootViewController = [[UIViewController alloc] init];
    window.rootViewController.view.backgroundColor = [UIColor clearColor];
    window.rootViewController.view.userInteractionEnabled = NO;

    YGBadgeView *view = [[YGBadgeView alloc] initWithFrame:window.bounds];
    view.config = YGCurrentConfig();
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
        YGBadgeConfig *config = YGCurrentConfig();
        if (![config reloadIfChanged]) return;

        if (YGView) {
            YGView.config = config;
            [YGView refresh];
        }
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

    // 顺手看一眼配置有没有在外头被改过
    if ([YGCurrentConfig() reloadIfChanged] && YGView) {
        YGView.config = YGConfig;
        [YGView refresh];
    }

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
            YGRetryInstall(0);
        });
    }
}
