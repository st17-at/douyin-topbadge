//
//  YGBadgeMain.m
//  DouyinTopBadge
//
//  入口三个约束（跟 DouyinBlur 一致）：
//    1. 不依赖 Logos / substrate —— 一个 dylib 就够，TrollStore / TrollFools 注入也能跑
//    2. 不用 constructor 当唯一入口 —— 主入口是 ObjC +load，镜像加载后 runtime 一定调它
//    3. 只在 UIViewController 的 viewDidAppear 上嗅探设置页，不碰 layoutSubviews
//       （v1.4.x 用 UITableView 的 layoutSubviews 嗅探，会在布局中途去问 dataSource
//         要 numberOfSections，相册这种一边加载缩略图一边切主线程的页面会被拖死）
//

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "YGBadgeConfig.h"
#import "YGBadgeSettings.h"
#import "YGBadgeView.h"

static UIWindow    *YGWindow = nil;
static YGBadgeView *YGView   = nil;
static NSTimer     *YGWatch  = nil;

static BOOL YGAppearanceHookInstalled = NO;
static IMP  YGOrigViewDidAppear = NULL;

#pragma mark - 只做一件事的窗口：画徽标，绝不接触摸

@interface YGBadgeWindow : UIWindow
@end

@implementation YGBadgeWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil;          // 连 hitTest 都不进，触摸一定落到下面的窗口
}

- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeFocused { return NO; }

@end

#pragma mark - 设置页嗅探

static void YGViewDidAppearHook(UIViewController *self, SEL _cmd, BOOL animated) {
    if (YGOrigViewDidAppear) {
        ((void (*)(id, SEL, BOOL))YGOrigViewDidAppear)(self, _cmd, animated);
    }

    // 绝不在 appearance 过程里改 dataSource，推到下一个 runloop 再说
    __weak UIViewController *weakVC = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *vc = weakVC;
        if (!vc || !vc.isViewLoaded) return;
        [[YGBadgeSettings shared] inspectViewController:vc];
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

    YGBadgeWindow *window = [[YGBadgeWindow alloc] initWithWindowScene:scene];
    window.frame = scene.coordinateSpace.bounds;
    // 只比抖音自己的窗口高一层：系统弹出的相册/菜单在更高层，会盖住我们，
    // 既不会有一层玻璃在别人画面上一直采背景，也不会挡住系统交互
    window.windowLevel = UIWindowLevelNormal + 1.0;
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = NO;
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

#pragma mark - 配置热重载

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

            [center addObserverForName:YGBadgeConfigChangedNotification
                                object:nil queue:nil
                            usingBlock:^(NSNotification *note) {
                [YGView refresh];
            }];

            YGInstallAppearanceHook();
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
            YGInstallAppearanceHook();
            YGRetryInstall(0);
        });
    }
}
