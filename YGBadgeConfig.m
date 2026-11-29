//
//  YGBadgeConfig.m
//  DouyinTopBadge
//

#import "YGBadgeConfig.h"

NSString *const YGBadgeConfigChangedNotification = @"YGBadgeConfigChangedNotification";

#pragma mark - 解析小工具

static UIColor *YGColor(id value, UIColor *fallback) {
    if (![value isKindOfClass:NSString.class]) return fallback;
    NSString *s = [(NSString *)value stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];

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
    if (s.length == 8) {
        r = ((raw >> 24) & 0xFF) / 255.0;
        g = ((raw >> 16) & 0xFF) / 255.0;
        b = ((raw >> 8)  & 0xFF) / 255.0;
        a = ( raw        & 0xFF) / 255.0;
    } else {
        r = ((raw >> 16) & 0xFF) / 255.0;
        g = ((raw >> 8)  & 0xFF) / 255.0;
        b = ( raw        & 0xFF) / 255.0;
    }
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static NSString *YGHexFromColor(UIColor *color) {
    CGFloat r = 1.0, g = 1.0, b = 1.0, a = 1.0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) {
        const CGFloat *parts = CGColorGetComponents(color.CGColor);
        if (parts && CGColorGetNumberOfComponents(color.CGColor) >= 3) {
            r = parts[0]; g = parts[1]; b = parts[2];
        }
    }
    if (a >= 0.999) {
        return [NSString stringWithFormat:@"#%02X%02X%02X",
                (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
    }
    return [NSString stringWithFormat:@"#%02X%02X%02X%02X",
            (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255), (int)lround(a * 255)];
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

+ (instancetype)shared {
    static YGBadgeConfig *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[YGBadgeConfig alloc] init];
        [instance applyDefaults];
        [instance reload];
    });
    return instance;
}

+ (NSArray<NSString *> *)candidatePaths {
    return @[
        // 越狱：Filza 直接改这个，也是设置页默认写回的位置
        @"/var/mobile/Library/Preferences/com.yg.douyintopbadge.plist",
        // 无根越狱
        @"/var/jb/var/mobile/Library/Preferences/com.yg.douyintopbadge.plist",
        @"/Library/Application Support/DouyinTopBadge/BadgeConfig.plist",
        // TrollStore / 侧载：共享可写目录
        @"/var/mobile/Media/DouyinTopBadge/BadgeConfig.plist",
        @"/var/mobile/Documents/DouyinTopBadge.plist",
    ];
}

#pragma mark - 默认值

- (void)applyDefaults {
    _enabled     = YES;
    _name        = @"抖音";
    _iconMode    = @"app";
    _iconPath    = @"";
    _pillColor   = [UIColor colorWithRed:0.063 green:0.063 blue:0.063 alpha:1.0];
    _textColor   = [UIColor whiteColor];
    _pillSize    = 1.0;
    _cornerRatio = 0.30;
    _shadow      = YES;
    _alignMode   = @"";
    _topOffset   = 0.0;
    _centerX     = 0.5;
    _glass       = NO;
    _sourcePath  = @"";
    _stamp       = nil;
}

#pragma mark - 读

- (void)reload {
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
    _alignMode = [YGText(d, @"alignMode", _alignMode) copy];

    _pillColor = YGColor(d[@"pillColor"], _pillColor);
    _textColor = YGColor(d[@"textColor"], _textColor);

    _pillSize    = YGNumber(d, @"pillSize",    _pillSize);
    _cornerRatio = YGNumber(d, @"cornerRatio", _cornerRatio);
    _shadow      = YGBoolean(d, @"shadow",     _shadow);
    _topOffset   = YGNumber(d, @"topOffset",   _topOffset);
    _centerX     = YGNumber(d, @"centerX",     _centerX);
    _glass       = YGBoolean(d, @"glass",      _glass);

    [self clamp];
}

- (void)clamp {
    if (_pillSize < 0.4) _pillSize = 0.4;
    if (_pillSize > 2.0) _pillSize = 2.0;
    if (_cornerRatio < 0.0) _cornerRatio = 0.0;
    if (_cornerRatio > 0.5) _cornerRatio = 0.5;
    if (_centerX < 0.0) _centerX = 0.0;
    if (_centerX > 1.0) _centerX = 1.0;
    if (_topOffset < -120.0) _topOffset = -120.0;
    if (_topOffset > 200.0) _topOffset = 200.0;
    if (![_alignMode isEqualToString:@"clock"] &&
        ![_alignMode isEqualToString:@"below"]) {
        _alignMode = @"";
    }
}

- (nullable NSDate *)modificationDateOf:(NSString *)path {
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    return attrs[NSFileModificationDate];
}

- (BOOL)reloadIfChanged {
    if (_sourcePath.length == 0) {
        for (NSString *path in [YGBadgeConfig candidatePaths]) {
            if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
                [self reload];
                return YES;
            }
        }
        return NO;
    }

    NSDate *now = [self modificationDateOf:_sourcePath];
    if (!now) return NO;
    if (!_stamp || ![now isEqualToDate:_stamp]) {
        [self reload];
        return YES;
    }
    return NO;
}

#pragma mark - 写

- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"enabled":     @(_enabled),
        @"name":        _name ?: @"",
        @"iconMode":    _iconMode ?: @"app",
        @"iconPath":    _iconPath ?: @"",
        @"pillColor":   YGHexFromColor(_pillColor),
        @"textColor":   YGHexFromColor(_textColor),
        @"pillSize":    @(_pillSize),
        @"cornerRatio": @(_cornerRatio),
        @"shadow":      @(_shadow),
        @"alignMode":   _alignMode ?: @"",
        @"topOffset":   @(_topOffset),
        @"centerX":     @(_centerX),
        @"glass":       @(_glass),
    };
}

- (NSArray<NSString *> *)writeOrder {
    NSMutableArray *order = [NSMutableArray array];
    if (_sourcePath.length > 0) [order addObject:_sourcePath];
    for (NSString *path in [YGBadgeConfig candidatePaths]) {
        if (![order containsObject:path]) [order addObject:path];
    }
    return order;
}

- (BOOL)save {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDictionary *dict = [self dictionaryRepresentation];

    for (NSString *path in [self writeOrder]) {
        NSString *dir = [path stringByDeletingLastPathComponent];
        if (dir.length > 0) {
            [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        }
        // 先探一下写权限，免得写一半留下空文件
        if (![fm isWritableFileAtPath:dir] && ![fm fileExistsAtPath:path]) continue;

        if ([dict writeToFile:path atomically:YES]) {
            if (![_sourcePath isEqualToString:path]) _sourcePath = [path copy];
            _stamp = [self modificationDateOf:path];
            return YES;
        }
    }
    NSLog(@"[DouyinTopBadge] 配置写回失败：没有可写目录");
    return NO;
}

- (void)commit {
    [self clamp];
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:YGBadgeConfigChangedNotification
                                                        object:self];
}

@end
