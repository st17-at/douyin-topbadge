//
//  YGBadgeView.m
//  DouyinTopBadge
//
//  画法跟网页版顶栏徽标同一套比例（设计宽度 390pt）：
//  胶囊高 21.5pt，字 0.52 倍高，图标 0.62 倍高，左右留 0.36 倍高的边。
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

    // 符干
    CGPathRef stem = CGPathCreateWithRoundedRect(CGRectMake(0.44, 0.02, 0.17, 0.72),
                                                 0.085, 0.085, NULL);
    CGContextAddPath(ctx, stem);
    CGContextFillPath(ctx);
    CGPathRelease(stem);

    // 符头
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, 0.31, 0.74);
    CGContextRotateCTM(ctx, -0.42);
    CGContextAddEllipseInRect(ctx, CGRectMake(-0.235, -0.175, 0.47, 0.35));
    CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);

    // 符尾
    CGContextSetLineWidth(ctx, 0.155);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextMoveToPoint(ctx, 0.55, 0.10);
    CGContextAddCurveToPoint(ctx, 0.78, 0.12, 0.94, 0.24, 0.96, 0.46);
    CGContextStrokePath(ctx);

    CGContextRestoreGState(ctx);
}

#pragma mark -

@implementation YGBadgeView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = NO;      // 触摸穿透给抖音
        self.contentMode = UIViewContentModeRedraw;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    }
    return self;
}

- (void)refresh {
    [self setNeedsDisplay];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self setNeedsDisplay];
}

#pragma mark - 尺寸

- (CGFloat)scale {
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0) width = CGRectGetWidth([UIScreen mainScreen].bounds);
    return width / 390.0;
}

/// 自动落点：刘海/灵动岛机型放状态栏下面，老机型正好塞进状态栏那一行。
- (CGFloat)resolvedTop:(CGFloat)pillHeight {
    YGBadgeConfig *config = self.config;
    CGFloat scale = [self scale];

    if (config.topOffset >= 0.0) return config.topOffset * scale;

    CGFloat safeTop = self.safeAreaInsets.top;
    if (safeTop <= 0.0 && self.window.windowScene.keyWindow) {
        safeTop = self.window.windowScene.keyWindow.safeAreaInsets.top;
    }
    if (safeTop > 24.0) return safeTop + 2.0 * scale;      // 灵动岛 → 往下让开
    return MAX(0.0, (safeTop - pillHeight) / 2.0);          // 老机型 → 状态栏行里居中
}

#pragma mark - 绘制

- (void)drawRect:(CGRect)rect {
    YGBadgeConfig *config = self.config;
    if (!config || !config.enabled) return;

    BOOL hasName = config.name.length > 0;
    UIImage *iconImage = [self iconImageForConfig:config];
    BOOL hasIcon = NO;
    if ([config.iconMode isEqualToString:@"douyin"] ||
        [config.iconMode isEqualToString:@"app"]) {
        // app 模式就算读不到宿主图标也会退回路径画的音符，所以一定有图标
        hasIcon = YES;
    } else if (![config.iconMode isEqualToString:@"none"] && iconImage) {
        hasIcon = YES;
    }
    if (!hasName && !hasIcon) return;

    CGFloat scale = [self scale];
    CGFloat pillH = 21.5 * scale * config.pillSize;
    UIFont *font = [UIFont systemFontOfSize:pillH * 0.52 weight:UIFontWeightBold];
    CGFloat padX = pillH * 0.36;
    CGFloat gap = pillH * 0.19;
    CGFloat iconSize = pillH * 0.62;

    NSDictionary *attrs = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: config.textColor,
    };
    CGSize textSize = hasName ? [config.name sizeWithAttributes:attrs] : CGSizeZero;

    CGFloat contentW = padX * 2.0;
    if (hasIcon) contentW += iconSize + (hasName ? gap : 0.0);
    contentW += textSize.width;

    CGFloat screenW = CGRectGetWidth(self.bounds);
    CGFloat left = screenW * config.centerX - contentW / 2.0;
    CGFloat top = [self resolvedTop:pillH];

    // ---------- 胶囊 ----------
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIBezierPath *pill = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(left, top, contentW, pillH)
                                                       cornerRadius:pillH * config.cornerRatio];
    if (config.shadow && ctx) {
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, 1.5 * scale),
                                   5.0 * scale,
                                   [UIColor colorWithWhite:0.0 alpha:0.22].CGColor);
    }
    [config.pillColor setFill];
    [pill fill];
    if (config.shadow && ctx) CGContextRestoreGState(ctx);

    // ---------- 图标 ----------
    CGFloat x = left + padX;
    if (hasIcon) {
        CGRect iconRect = CGRectMake(x, top + (pillH - iconSize) / 2.0, iconSize, iconSize);
        [self drawIcon:config image:iconImage inRect:iconRect];
        x += iconSize + (hasName ? gap : 0.0);
    }

    // ---------- 文字 ----------
    if (hasName) {
        [config.name drawInRect:CGRectMake(x,
                                           top + (pillH - textSize.height) / 2.0,
                                           textSize.width,
                                           textSize.height)
                 withAttributes:attrs];
    }
}

#pragma mark - 图标

- (void)drawIcon:(YGBadgeConfig *)config image:(UIImage *)image inRect:(CGRect)r {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    if ([config.iconMode isEqualToString:@"douyin"]) {
        CGFloat s = r.size.width;
        YGDrawNote(ctx, r.origin.x - s * 0.06, r.origin.y, s,
                   [UIColor colorWithRed:0.145 green:0.957 blue:0.933 alpha:1.0]);  // #25F4EE
        YGDrawNote(ctx, r.origin.x + s * 0.06, r.origin.y, s,
                   [UIColor colorWithRed:0.996 green:0.173 blue:0.333 alpha:1.0]);  // #FE2C55
        YGDrawNote(ctx, r.origin.x, r.origin.y, s, config.textColor);
        return;
    }

    if (!image) {
        // app 模式两张图都没拿到（理论上不会），退回路径画的音符，至少不缺一块
        if ([config.iconMode isEqualToString:@"app"]) {
            CGFloat s = r.size.width;
            YGDrawNote(ctx, r.origin.x - s * 0.06, r.origin.y, s,
                       [UIColor colorWithRed:0.145 green:0.957 blue:0.933 alpha:1.0]);
            YGDrawNote(ctx, r.origin.x + s * 0.06, r.origin.y, s,
                       [UIColor colorWithRed:0.996 green:0.173 blue:0.333 alpha:1.0]);
            YGDrawNote(ctx, r.origin.x, r.origin.y, s, config.textColor);
        }
        return;
    }

    CGContextSaveGState(ctx);
    UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:r.size.width * 0.26];
    [clip addClip];

    // aspect fill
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
        // 先读抖音自己 bundle 里的图标，读不到就用编进 dylib 的那张官方图标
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
        // 新系统有时只在 CFBundleIcons 里留一个基名，@2x/@3x 要自己拼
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

/// 编译期嵌进来的抖音官方图标（base64 → PNG），宿主图标读不到时用它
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

