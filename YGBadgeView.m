//
//  YGBadgeView.m
//  DouyinTopBadge
//
//  画法跟网页版顶栏徽标同一套比例（设计宽度 390pt）：
//  胶囊高 21.5pt，字 0.52 倍高，图标 0.62 倍高，左右留 0.36 倍高的边。
//
//  层级（从下到上）：
//    本视图 drawRect  → 胶囊底色（液态玻璃打开时什么都不画）
//    glassView        → 液态玻璃材质底
//    contentView      → 图标 + 名称（必须在玻璃之上，否则会被盖住）
//

#import "YGBadgeView.h"
#import "YGIconData.h"

// 图标解码一次就缓存，别每帧都读盘
static UIImage *YGCachedIcon = nil;
static NSString *YGCachedIconKey = nil;

#pragma mark - 抖音音符（路径画的，任意尺寸都不糊）

static void YGDrawNote(CGContextRef ctx, CGFloat x, CGFloat y, CGFloat size, UIColor *color) {
    if (!ctx || size <= 0.5 || !color) return;

    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, x, y);
    CGContextScaleCTM(ctx, size, size);
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);

    CGPathRef stem = CGPathCreateWithRoundedRect(CGRectMake(0.44, 0.02, 0.17, 0.72),
                                                 0.085, 0.085, NULL);
    CGContextAddPath(ctx, stem);
    CGContextFillPath(ctx);
    CGPathRelease(stem);

    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, 0.31, 0.74);
    CGContextRotateCTM(ctx, -0.42);
    CGContextAddEllipseInRect(ctx, CGRectMake(-0.235, -0.175, 0.47, 0.35));
    CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);

    CGContextSetLineWidth(ctx, 0.155);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextMoveToPoint(ctx, 0.55, 0.10);
    CGContextAddCurveToPoint(ctx, 0.78, 0.12, 0.94, 0.24, 0.96, 0.46);
    CGContextStrokePath(ctx);

    CGContextRestoreGState(ctx);
}

static void YGDrawNoteTinted(CGContextRef ctx, CGRect r, UIColor *core) {
    CGFloat s = r.size.width;
    YGDrawNote(ctx, r.origin.x - s * 0.06, r.origin.y, s,
               [UIColor colorWithRed:0.145 green:0.957 blue:0.933 alpha:1.0]);  // #25F4EE
    YGDrawNote(ctx, r.origin.x + s * 0.06, r.origin.y, s,
               [UIColor colorWithRed:0.996 green:0.173 blue:0.333 alpha:1.0]);  // #FE2C55
    YGDrawNote(ctx, r.origin.x, r.origin.y, s, core);
}

#pragma mark - 内容层（图标 + 文字，压在玻璃之上）

@class YGBadgeView;

@interface YGBadgeContentLayerView : UIView
@property (nonatomic, weak) YGBadgeView *host;
@end

#pragma mark -

@interface YGBadgeView ()
@property (nonatomic, strong, nullable) UIVisualEffectView *glassView;
@property (nonatomic, strong, nullable) YGBadgeContentLayerView *contentView;
@end

@implementation YGBadgeView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:nil];
        glass.userInteractionEnabled = NO;
        glass.hidden = YES;
        glass.clipsToBounds = YES;
        [self addSubview:glass];
        _glassView = glass;

        YGBadgeContentLayerView *content = [[YGBadgeContentLayerView alloc] initWithFrame:self.bounds];
        content.backgroundColor = [UIColor clearColor];
        content.opaque = NO;
        content.userInteractionEnabled = NO;
        content.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        content.host = self;
        [self addSubview:content];
        _contentView = content;
    }
    return self;
}

- (void)refresh {
    [self setNeedsDisplay];
    [self setNeedsLayout];
    [self.contentView setNeedsDisplay];
}

- (void)setConfig:(YGBadgeConfig *)config {
    _config = config;
    [self refresh];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateGlass];
    [self setNeedsDisplay];
    [self.contentView setNeedsDisplay];
}

#pragma mark - 尺寸

- (CGFloat)scale {
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0) width = CGRectGetWidth([UIScreen mainScreen].bounds);
    return width / 390.0;
}

/// 状态栏的真实高度（跟系统时间那一行同高）
- (CGFloat)statusBarHeight {
    if (@available(iOS 13.0, *)) {
        UIStatusBarManager *manager = self.window.windowScene.statusBarManager;
        if (manager) {
            CGFloat h = CGRectGetHeight(manager.statusBarFrame);
            if (h > 0) return h;
        }
    }
    CGFloat safe = self.safeAreaInsets.top;
    if (safe <= 0 && self.window.windowScene.keyWindow) {
        safe = self.window.windowScene.keyWindow.safeAreaInsets.top;
    }
    return safe;
}

- (CGFloat)resolvedTop:(CGFloat)pillHeight {
    YGBadgeConfig *config = self.config;
    CGFloat scale = [self scale];

    CGFloat safeTop = self.safeAreaInsets.top;
    if (safeTop <= 0 && self.window.windowScene.keyWindow) {
        safeTop = self.window.windowScene.keyWindow.safeAreaInsets.top;
    }

    NSString *mode = config.alignMode ?: @"";
    if (mode.length == 0) {
        // 自动：有刘海/灵动岛就落到状态栏下面；老机型正好跟系统时间同一水平中心
        mode = safeTop > 24.0 ? @"below" : @"clock";
    }

    CGFloat top;
    if ([mode isEqualToString:@"clock"]) {
        top = [self statusBarHeight] / 2.0 - pillHeight / 2.0;
    } else {
        top = safeTop + 2.0 * scale;
    }
    return top + config.topOffset * scale;
}

#pragma mark - 几何

- (CGRect)pillFrameForConfig:(YGBadgeConfig *)config {
    if (!config) return CGRectZero;

    BOOL hasName = config.name.length > 0;
    UIImage *iconImage = [self iconImageForConfig:config];
    BOOL hasIcon = [self hasIconForConfig:config image:iconImage];
    if (!hasName && !hasIcon) return CGRectZero;

    CGFloat scale = [self scale];
    CGFloat pillH = 21.5 * scale * config.pillSize;
    UIFont *font = [UIFont systemFontOfSize:pillH * 0.52 weight:UIFontWeightBold];
    CGFloat padX = pillH * 0.36;
    CGFloat gap = pillH * 0.19;
    CGFloat iconSize = pillH * 0.62;

    NSDictionary *attrs = @{ NSFontAttributeName: font };
    CGSize textSize = hasName ? [config.name sizeWithAttributes:attrs] : CGSizeZero;

    CGFloat contentW = padX * 2.0;
    if (hasIcon) contentW += iconSize + (hasName ? gap : 0.0);
    contentW += textSize.width;

    CGFloat screenW = CGRectGetWidth(self.bounds);
    CGFloat left = screenW * config.centerX - contentW / 2.0;
    CGFloat top = [self resolvedTop:pillH];
    return CGRectMake(left, top, contentW, pillH);
}

- (BOOL)hasIconForConfig:(YGBadgeConfig *)config image:(nullable UIImage *)image {
    NSString *mode = config.iconMode ?: @"";
    if ([mode isEqualToString:@"douyin"] || [mode isEqualToString:@"app"]) return YES;
    if ([mode isEqualToString:@"none"]) return NO;
    return image != nil;
}

#pragma mark - 液态玻璃

- (void)updateGlass {
    YGBadgeConfig *config = self.config;
    UIVisualEffectView *glass = self.glassView;
    if (!glass) return;

    if (!config || !config.enabled || !config.glass) {
        glass.hidden = YES;
        glass.effect = nil;
        return;
    }

    CGRect frame = [self pillFrameForConfig:config];
    if (CGRectIsEmpty(frame)) {
        glass.hidden = YES;
        return;
    }

    CGFloat radius = frame.size.height * config.cornerRatio;

    glass.hidden = NO;
    glass.frame = frame;
    glass.layer.cornerRadius = radius;
    glass.layer.masksToBounds = YES;
    if (@available(iOS 13.0, *)) {
        glass.layer.cornerCurve = kCACornerCurveContinuous;
    }
    glass.layer.borderWidth = 0.5;
    glass.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.28].CGColor;
    if (!glass.effect) glass.effect = [self glassEffectForConfig:config];

    // 玻璃底下再压一层很淡的着色，纯玻璃在纯色背景上边界会发虚
    glass.contentView.backgroundColor = [config.pillColor colorWithAlphaComponent:0.22];
}

- (UIVisualEffect *)glassEffectForConfig:(YGBadgeConfig *)config {
    // iOS 26 有 UIGlassEffect 就用它；用 NSClassFromString 取，老 SDK 也编得过
    Class glassClass = NSClassFromString(@"UIGlassEffect");
    if (glassClass) {
        id effect = [[glassClass alloc] init];
        if ([effect isKindOfClass:UIVisualEffect.class]) return (UIVisualEffect *)effect;
    }

    BOOL dark = [self isDarkColor:config.pillColor];
    if (@available(iOS 13.0, *)) {
        return [UIBlurEffect effectWithStyle:dark ? UIBlurEffectStyleSystemUltraThinMaterialDark
                                                 : UIBlurEffectStyleSystemUltraThinMaterialLight];
    }
    return [UIBlurEffect effectWithStyle:dark ? UIBlurEffectStyleDark : UIBlurEffectStyleLight];
}

- (BOOL)isDarkColor:(UIColor *)color {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return NO;
    return (0.299 * r + 0.587 * g + 0.114 * b) < 0.5;
}

#pragma mark - 背景（本视图）

- (void)drawRect:(CGRect)rect {
    YGBadgeConfig *config = self.config;
    if (!config || !config.enabled) return;
    if (config.glass) return;          // 玻璃模式下底由 glassView 负责

    CGRect pillFrame = [self pillFrameForConfig:config];
    if (CGRectIsEmpty(pillFrame)) return;

    CGFloat scale = [self scale];
    CGFloat pillH = pillFrame.size.height;
    UIBezierPath *pill = [UIBezierPath bezierPathWithRoundedRect:pillFrame
                                                       cornerRadius:pillH * config.cornerRatio];

    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (config.shadow && ctx) {
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, 1.5 * scale),
                                   5.0 * scale,
                                   [UIColor colorWithWhite:0.0 alpha:0.22].CGColor);
    }
    [config.pillColor setFill];
    [pill fill];
    if (config.shadow && ctx) CGContextRestoreGState(ctx);
}

#pragma mark - 内容（图标 + 文字）

- (void)drawBadgeContentInRect:(CGRect)rect {
    YGBadgeConfig *config = self.config;
    if (!config || !config.enabled) return;

    BOOL hasName = config.name.length > 0;
    UIImage *iconImage = [self iconImageForConfig:config];
    BOOL hasIcon = [self hasIconForConfig:config image:iconImage];
    if (!hasName && !hasIcon) return;

    CGRect pillFrame = [self pillFrameForConfig:config];
    if (CGRectIsEmpty(pillFrame)) return;

    CGFloat pillH = pillFrame.size.height;
    CGFloat padX = pillH * 0.36;
    CGFloat gap = pillH * 0.19;
    CGFloat iconSize = pillH * 0.62;

    UIFont *font = [UIFont systemFontOfSize:pillH * 0.52 weight:UIFontWeightBold];
    NSDictionary *attrs = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: config.textColor,
    };
    CGSize textSize = hasName ? [config.name sizeWithAttributes:attrs] : CGSizeZero;

    CGFloat x = pillFrame.origin.x + padX;
    CGFloat top = pillFrame.origin.y;

    if (hasIcon) {
        CGRect iconRect = CGRectMake(x, top + (pillH - iconSize) / 2.0, iconSize, iconSize);
        [self drawIcon:config image:iconImage inRect:iconRect];
        x += iconSize + (hasName ? gap : 0.0);
    }

    if (hasName) {
        [config.name drawInRect:CGRectMake(x,
                                           top + (pillH - textSize.height) / 2.0,
                                           textSize.width,
                                           textSize.height)
                 withAttributes:attrs];
    }
}

#pragma mark - 图标

- (void)drawIcon:(YGBadgeConfig *)config image:(nullable UIImage *)image inRect:(CGRect)r {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    if ([config.iconMode isEqualToString:@"douyin"]) {
        YGDrawNoteTinted(ctx, r, config.textColor);
        return;
    }

    if (!image) {
        if ([config.iconMode isEqualToString:@"app"]) {
            YGDrawNoteTinted(ctx, r, config.textColor);
        }
        return;
    }

    CGContextSaveGState(ctx);
    UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:r
                                                        cornerRadius:r.size.width * 0.26];
    [clip addClip];

    CGFloat ratio = image.size.height > 0 ? image.size.width / image.size.height : 1.0;
    CGFloat drawW = r.size.width;
    CGFloat drawH = drawW / MAX(0.01, ratio);
    if (drawH < r.size.height) {
        drawH = r.size.height;
        drawW = drawH * ratio;
    }
    [image drawInRect:CGRectMake(r.origin.x + (r.size.width - drawW) / 2.0,
                                 r.origin.y + (r.size.height - drawH) / 2.0,
                                 drawW, drawH)];
    CGContextRestoreGState(ctx);
}

- (nullable UIImage *)iconImageForConfig:(YGBadgeConfig *)config {
    NSString *mode = config.iconMode ?: @"";

    if ([mode isEqualToString:@"app"]) {
        if (YGCachedIcon && [YGCachedIconKey isEqualToString:@"@app"]) return YGCachedIcon;
        UIImage *icon = [YGBadgeView applicationIcon] ?: [YGBadgeView bundledIcon];
        YGCachedIcon = icon;
        YGCachedIconKey = @"@app";
        return icon;
    }

    if ([mode isEqualToString:@"file"] && config.iconPath.length > 0) {
        if (YGCachedIcon && [YGCachedIconKey isEqualToString:config.iconPath]) return YGCachedIcon;
        UIImage *icon = [UIImage imageWithContentsOfFile:config.iconPath];
        YGCachedIcon = icon;
        YGCachedIconKey = [config.iconPath copy];
        return icon;
    }

    return nil;
}

/// 拿宿主 App（抖音）自己的图标
+ (nullable UIImage *)applicationIcon {
    NSDictionary *info = [NSBundle mainBundle].infoDictionary;
    NSDictionary *icons = info[@"CFBundleIcons"];
    if ([icons isKindOfClass:NSDictionary.class]) {
        NSArray *files = icons[@"CFBundlePrimaryIcon"][@"CFBundleIconFiles"];
        if ([files isKindOfClass:NSArray.class]) {
            for (NSString *name in [files reverseObjectEnumerator]) {
                UIImage *image = [UIImage imageNamed:name];
                if (image) return image;
            }
        }
        NSString *base = icons[@"CFBundlePrimaryIcon"][@"CFBundleIconName"];
        if ([base isKindOfClass:NSString.class] && base.length > 0) {
            UIImage *image = [UIImage imageNamed:base];
            if (image) return image;
        }
    }
    UIImage *fallback = [UIImage imageNamed:@"AppIcon60x60"];
    if (!fallback) fallback = [UIImage imageNamed:@"AppIcon"];
    return fallback;
}

/// 编译期嵌进来的抖音官方图标（base64 → PNG）
+ (nullable UIImage *)bundledIcon {
    static UIImage *cached = nil;
    static BOOL tried = NO;
    if (tried) return cached;
    tried = YES;

    NSData *data = [[NSData alloc] initWithBase64EncodedString:kYGIconBase64 options:0];
    if (data.length > 0) {
        cached = [UIImage imageWithData:data scale:3.0];
    }
    return cached;
}

@end

#pragma mark - 内容层的实现

@implementation YGBadgeContentLayerView

- (void)drawRect:(CGRect)rect {
    [self.host drawBadgeContentInRect:rect];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil;    // 任何点击都穿透
}

@end
