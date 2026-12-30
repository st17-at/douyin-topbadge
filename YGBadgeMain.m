//
//  YGBadgeMain.m
//  DouyinTopBadge
//
//  两个教训都写在这儿，别再踩：
//
//  1. 不用第二个 UIWindow。
//     v1.4.x 用一个 windowLevel 很高的 UIWindow 装徽标，结果打开系统相册时整个页面卡死：
//     多出来的窗口会被 iOS 当成"可以承载弹出的窗口"，且那层带玻璃的视图一直在采别人的画面。
//     现在徽标是直接挂在 App 自己 keyWindow 的 rootViewController.view 上——
//     系统弹层天然盖在它上面，我们也不会被卷进任何呈现流程。
//
//  2. 不用 UITableView 的 layoutSubviews 找设置页（v1.5.0 已改）。
//     在布局中途回调 dataSource 会死锁。
//
//  3. 只要 App 弹出自己的页面（相册、相机、分享面板、任何 modal），徽标立刻隐藏。
//     隐藏的视图不参与合成，玻璃层也就不会去采别人的画面——相册那套页面本身很重，
//     少一层东西就少一份风险。
//

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "YGBadgeConfig.h"
#import "YGBadgeSettings.h"
#import "YGBadgeView.h"

static YGBadgeView *YGView  = nil;
static NSTimer     *YGWatch = nil;

static BOOL YGAppearanceHookInstalled = NO;
static IMP  YGOrigViewDidAppear = NULL;

static void YGUpdateVisibility(void);

#pragma mark - 设置页嗅探

static void YGViewDidAppearHook(UIViewController *self, SEL _cmd, BOOL animated) {
    if (YGOrigViewDidAppear) {
        ((void (*)(id, SEL, BOOL))YGOrigViewDidAppear)(self, _cmd, animated);
    }

    // 绝不在 appearance 过程里改 dataSource，推到下一个 runloop 再说
    __weak UIViewController *weakVC = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *vc = weakVC;
        if (!vc) return;
        YGUpdateVisibility();
    });
}

static void YGInstallAppearanceHook(void) {
    if (YGAppearanceHookInstalled) return;
    YGAppearanceHookInstalled = YES;

    Class cls = objc_getClass("UIViewController");
    if (!cls) return;

    Method method = class_getInstanceMethod(cls, @selector(viewDidAppear:));
    if (!method) return;

    YGOrigViewDidAppear = method_setImplementation(method, (IMP)YGViewDidAppearHook);
}

#pragma mark - 找 key window

static UIWindow *YGKeyWindow(void) {
    UIApplication *app = [UIApplication sharedApplication];

    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            UIWindowScene *windowScene = (UIWindowScene *)scene;
            if (windowScene.activationState != UISceneActivationStateForegroundActive &&
                windowScene.activationState != UISceneActivationStateForegroundInactive) {
                continue;
            }
            for (UIWindow *window in windowScene.windows) {
                if (window.isKeyWindow && window.rootViewController) return window;
            }
            for (UIWindow *window in windowScene.windows) {
                if (window.rootViewController) return window;
            }
        }
    }
    return app.keyWindow;
}

#pragma mark - 挂徽标

static void YGAttachBadge(void) {
    UIWindow *keyWindow = YGKeyWindow();
    UIView *host = keyWindow.rootViewController.view;
    if (!host) return;

    if (!YGView) {
        YGView = [[YGBadgeView alloc] initWithFrame:host.bounds];
        YGView.config = [YGBadgeConfig shared];
    }

    if (YGView.superview == host) return;      // 已经挂好了

    [YGView removeFromSuperview];
    YGView.frame = host.bounds;
    YGView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [host addSubview:YGView];
    [YGView refresh];

    NSLog(@"[DouyinTopBadge] 已挂载到 %@，config=%@",
          NSStringFromClass(keyWindow.class),
          YGView.config.sourcePath.length ? YGView.config.sourcePath : @"(默认值)");

    YGUpdateVisibility();
}

#pragma mark - 系统页面出现时隐藏徽标

/// 最上层被 present 出来的控制器（一层层往里找），没有就返回 nil
static UIViewController *YGTopPresented(void) {
    UIWindow *keyWindow = YGKeyWindow();
    UIViewController *presented = keyWindow.rootViewController.presentedViewController;
    UIViewController *top = nil;
    NSInteger guard = 0;
    while (presented && guard++ < 6) {
        top = presented;
        presented = presented.presentedViewController;
    }
    return top;
}

static void YGUpdateVisibility(void) {
    if (!YGView) return;

    UIViewController *top = YGTopPresented();
    BOOL systemPage = (top != nil);
    // 我们自己的二级页是 push 进导航栈的，不会命中；万一是 modal 弹出来的就放行
    if (systemPage && [top isKindOfClass:NSClassFromString(@"YGBadgePanelController")]) {
        systemPage = NO;
    }

    BOOL shouldHide = systemPage;
    if (YGView.hidden == shouldHide) return;

    YGView.hidden = shouldHide;
    NSLog(@"[DouyinTopBadge] 徽标%@（%@）", shouldHide ? @"隐藏" : @"恢复",
          top ? NSStringFromClass(top.class) : @"前台");
}

/// 抖音换场景 / 换根控制器的窗口重建后要重新挂，重试到挂上为止
static void YGRetryAttach(int attempt) {
    YGAttachBadge();
    if (YGView.superview || attempt > 60) return;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        YGRetryAttach(attempt + 1);
    });
}

#pragma mark - 配置热重载

static void YGStartWatching(void) {
    if (YGWatch) return;

    YGWatch = [NSTimer scheduledTimerWithTimeInterval:1.5
                                              repeats:YES
                                                block:^(NSTimer *timer) {
        // 抖音某些页面会重建视图树，徽标掉了就补回去；顺手按顶层页面决定显隐
        YGAttachBadge();
        YGUpdateVisibility();

        YGBadgeConfig *config = [YGBadgeConfig shared];
        if (![config reloadIfChanged]) return;

        [YGView refresh];
        NSLog(@"[DouyinTopBadge] 配置重载：%@", config.sourcePath);
    }];
    YGWatch.tolerance = 0.5;
}

#pragma mark - 前后台

static void YGHandleActivation(void) {
    [[YGBadgeConfig shared] reloadIfChanged];
    if (YGView) YGView.config = [YGBadgeConfig shared];
    [YGView refresh];
    YGRetryAttach(0);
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
                YGRetryAttach(0);
            }];

            [center addObserverForName:UIApplicationDidBecomeActiveNotification
                                object:nil queue:nil
                            usingBlock:^(NSNotification *note) {
                YGHandleActivation();
            }];

            [center addObserverForName:UISceneDidActivateNotification
                                object:nil queue:nil
                            usingBlock:^(NSNotification *note) {
                YGRetryAttach(0);
            }];

            [center addObserverForName:UIApplicationDidEnterBackgroundNotification
                                object:nil queue:nil
                            usingBlock:^(NSNotification *note) {
                YGUpdateVisibility();
            }];

            [center addObserverForName:YGBadgeConfigChangedNotification
                                object:nil queue:nil
                            usingBlock:^(NSNotification *note) {
                if (YGView) YGView.config = [YGBadgeConfig shared];
                [YGView refresh];
            }];

            [[YGBadgeSettings shared] install];
            YGInstallAppearanceHook();
            YGStartWatching();
            YGRetryAttach(0);
        });
    }
}

@end

#pragma mark - 兜底：构造函数

__attribute__((constructor))
static void YGBadgeConstructor(void) {
    @autoreleasepool {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[YGBadgeSettings shared] install];
            YGInstallAppearanceHook();
            YGRetryAttach(0);
        });
    }
}
