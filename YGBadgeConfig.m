//
//  YGBadgeConfig.m
//  DouyinTopBadge
//

#import "YGBadgeConfig.h"

#pragma mark - 解析小工具

static UIColor *YGColor(id value, UIColor *fallback) {
    if (![value isKindOfClass:NSString.class]) return fallback;
    NSString *s = [(NSString *)value stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];

    // #RGB 缩写成 #RRGGBB
    if (s.length == 3) {
        NSString *r = [s substringWithRange:NSMakeRange(0, 1)];
        NSString *g = [s substringWithRange:NSMakeRange(1, 1)];
        NSString *b = [s substringWithRange:NSMakeRange(2, 1)];
        s = [NSString stringWithFormat:@"%@%@%@%@%@%@", r, r, g, g, b, b];
    }
    if (s.length != 6 && s.length != 8) return fallback;

    unsigned long long raw = 0;
    NSScanner *scanner = [NSScanner scannerWithString:s];
    if (![scanner scanHexLongLong:&raw]) return fallback;

    CGFloat r, g, b, a = 1.0;
    if (s.length == 8) {                       // RRGGBBAA
        r = ((raw >> 24) & 0xFF) / 255.0;
        g = ((raw >> 16) & 0xFF) / 255.0;
        b = ((raw >> 8)  & 0xFF) / 255.0;
        a = ( raw        & 0xFF) / 255.0;
    } else {                                   // RRGGBB
        r = ((raw >> 16) & 0xFF) / 255.0;
        g = ((raw >> 8)  & 0xFF) / 255.0;
        b = ( raw        & 0xFF) / 255.0;
    }
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static CGFloat YGNumber(NSDictionary *d, NSString *key, CGFloat fallback) {
    id v = d[key];
    if (![v isKindOfClass:NSNumber.class]) return fallback;
    return [(NSNumber *)v doubleValue];
}

static BOOL YGBoolean(NSDictionary *d, NSString *key, BOOL fallback) {
    id v = d[key];
    if (![v isKindOfClass:NSNumber.class]) return fallback;
    return [(NSNumber *)v boolValue];
}

static NSString *YGText(NSDictionary *d, NSString *key, NSString *fallback) {
    id v = d[key];
    if (![v isKindOfClass:NSString.class]) return fallback;
    return (NSString *)v;
}

#pragma mark -

@interface YGBadgeConfig ()
@property (nonatomic, strong, nullable) NSDate *stamp;
@end

@implementation YGBadgeConfig

+ (NSArray<NSString *> *)candidatePaths {
    return @[
        // 越狱：Filza 直接改这个，最方便
        @"/var/mobile/Library/Preferences/com.yg.douyintopbadge.plist",
        // 无根越狱的 /var/jb 布局
        @"/var/jb/var/mobile/Library/Preferences/com.yg.douyintopbadge.plist",
        // 越狱通用位置
        @"/Library/Application Support/DouyinTopBadge/BadgeConfig.plist",
        // TrollStore / 侧载：共享可写目录
        @"/var/mobile/Media/DouyinTopBadge/BadgeConfig.plist",
        @"/var/mobile/Documents/DouyinTopBadge.plist",
    ];
}

+ (instancetype)current {
    YGBadgeConfig *config = [[YGBadgeConfig alloc] init];
    [config reloadNow];
    return config;
}

- (void)applyDefaults {
    _enabled     = YES;
    _name        = @"抖音";
    _iconMode    = @"douyin";
    _iconPath    = @"";
    _pillColor   = [UIColor colorWithRed:0.063 green:0.063 blue:0.063 alpha:1.0];  // #101010
    _textColor   = [UIColor whiteColor];
    _pillSize    = 1.0;
    _cornerRatio = 0.30;
    _shadow      = YES;
    _topOffset   = -1.0;
    _centerX     = 0.5;
    _sourcePath  = @"";
    _stamp       = nil;
}

- (void)reloadNow {
    [self applyDefaults];

    for (NSString *path in [YGBadgeConfig candidatePaths]) {
        NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:path];
        if (![dict isKindOfClass:NSDictionary.class]) continue;

        [self applyDictionary:dict];
        _sourcePath = path;
        _stamp = [self modificationDateOf:path];
        break;
    }
}

- (void)applyDictionary:(NSDictionary *)d {
    _enabled = YGBoolean(d, @"enabled", _enabled);

    NSString *name = YGText(d, @"name", _name);
    _name = [name copy];

    _iconMode = [YGText(d, @"iconMode", _iconMode) copy];
    _iconPath = [YGText(d, @"iconPath", _iconPath) copy];

    _pillColor = YGColor(d[@"pillColor"], _pillColor);
    _textColor = YGColor(d[@"textColor"], _textColor);

    _pillSize    = YGNumber(d, @"pillSize",    _pillSize);
    _cornerRatio = YGNumber(d, @"cornerRatio", _cornerRatio);
    _shadow      = YGBoolean(d, @"shadow",     _shadow);
    _topOffset   = YGNumber(d, @"topOffset",   _topOffset);
    _centerX     = YGNumber(d, @"centerX",     _centerX);

    if (_pillSize < 0.4) _pillSize = 0.4;
    if (_pillSize > 2.0) _pillSize = 2.0;
    if (_cornerRatio < 0.0) _cornerRatio = 0.0;
    if (_cornerRatio > 0.5) _cornerRatio = 0.5;
    if (_centerX < 0.0) _centerX = 0.0;
    if (_centerX > 1.0) _centerX = 1.0;
}

- (nullable NSDate *)modificationDateOf:(NSString *)path {
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    return attrs[NSFileModificationDate];
}

- (BOOL)reloadIfChanged {
    if (_sourcePath.length == 0) {
        // 之前没有配置文件，看看现在有没有人放了一份
        for (NSString *path in [YGBadgeConfig candidatePaths]) {
            if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
                [self reloadNow];
                return YES;
            }
        }
        return NO;
    }

    NSDate *now = [self modificationDateOf:_sourcePath];
    if (!now) return NO;                       // 文件被删了，保持现状
    if (!_stamp || ![now isEqualToDate:_stamp]) {
        [self reloadNow];
        return YES;
    }
    return NO;
}

@end
