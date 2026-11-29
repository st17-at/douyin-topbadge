# DouyinTopBadge — 抖音顶部徽标 dylib

注入抖音，在状态栏那一条里画一颗胶囊：**App 图标 + 名称**，就是美团、拼多多顶栏的那个样子。
图标、名字、底色、字色、大小、圆角、位置全部来自一个 plist，改完 1.5 秒内自动生效，不用重启 App。

---

---

## 零、已经编好了

GitHub Actions 上跑通，产物在 `dist/`：

| 文件 | 字节 | 说明 |
|---|---|---|
| `dist/DouyinTopBadge.dylib` | 115,520 | arm64 / arm64e，`LC_ID_DYLIB = /usr/lib/TweakInject/DouyinTopBadge.dylib`，不依赖 substrate |
| `dist/com.yg.douyintopbadge_1.1.0_iphoneos-arm64.deb` | 32,632 | 无根越狱布局，postinst 自动 `killall -9 Aweme` |

仓库：<https://github.com/st17-at/douyin-topbadge>（私有，`workflow_dispatch` 可手动重跑）

要改代码重新出包：

```bash
GH_TOKEN=ghp_xxx python3 tools/gh_build.py --repo douyin-topbadge
# 或者本地：./build.sh
```

## 一、它怎么工作

| 步骤 | 发生什么 |
|---|---|
| dylib 被加载 | `+load` 在主线程注册通知，然后开始尝试挂载 |
| 挂载 | 拿当前前台 `UIWindowScene`，新建一个 `windowLevel = 状态栏 + 100` 的透明 `UIWindow` |
| 触摸 | 整个 window `userInteractionEnabled = NO`，手势原样落到抖音，视频照滑 |
| 绘制 | `YGBadgeView` 在 `drawRect` 里画胶囊：底色 → 图标 → 名称 |
| 图标 | `iconMode=app` 时先读抖音 bundle 里的 AppIcon（原图标本尊），读不到就用编进 dylib 的官方图标（180×180 PNG，base64 常驻），两边都拿不到才退回路径画的音符 |
| 落点 | 灵动岛/刘海机型自动放到状态栏**下面**，老机型（SE 那种）正好塞进状态栏行里居中；`topOffset` 可以强制指定 |
| 改配置 | 1.5 秒一次的定时器比对 plist 修改时间，变了就重画 |

**不 hook 抖音任何类**，不改它的视图层级，只多挂一个自己的窗口——这也是为什么它对风控几乎没暴露面。

## 二、文件

| 文件 | 作用 |
|---|---|
| `YGBadgeMain.m` | 入口。`+load` + 构造函数双保险；找场景、建窗口、前后台重建、配置热重载 |
| `YGBadgeView.h/.m` | 全部绘制：胶囊、抖音音符路径、App 图标、文字、自动落点 |
| `YGBadgeConfig.h/.m` | 读 plist、颜色解析、修改时间比对 |
| `BadgeConfig.plist` | 示例配置，覆盖进去就能用 |
| `DouyinTopBadge.plist` | 注入过滤：只认 `com.ss.iphone.ugc.Aweme` |
| `build.sh` | 一条命令：编 dylib → 签名 → 打 deb |
| `tools/mkdeb.py` | 纯 Python 的 deb 打包器，不依赖 `dpkg-deb` / `ar` / `tar` |
| `tools/gh_build.py` | 用 GitHub API 建仓、推代码、跑 Actions、取回产物 |
| `Makefile` / `control` | 有 Theos 的人直接 `make package` |
| `.github/workflows/build.yml` | 推到 GitHub 就自动编出 dylib + deb |

## 三、编译

> 这台 iPhone 上没有 clang / make / Theos，**在手机上编不出来**。下面三条路都能出 dylib。

### 路线 1：macOS 一条命令（最稳）

```bash
./build.sh              # → dist/DouyinTopBadge.dylib + dist/com.yg.douyintopbadge_1.1.0_iphoneos-arm64.deb
./build.sh --rootless   # 无根越狱布局 /var/jb/usr/lib/TweakInject
VERSION=1.0.1 ./build.sh
```

### 路线 2：Linux + Theos

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)
export THEOS=$HOME/theos
./build.sh              # 自动走 Theos 分支，直接出 deb
```

### 路线 3：GitHub Actions（没 Mac 也行）

推上去就编译，Actions 里下 artifact：

```bash
GH_TOKEN=ghp_xxx python3 tools/gh_build.py --repo douyin-topbadge
```

token 需要 `repo` + `workflow` 两个 scope。

## 四、安装

### A. 越狱（Dopamine / palera1n / unc0ver，走 tweak 注入）

```bash
scp dist/com.yg.douyintopbadge_1.1.0_iphoneos-arm64.deb root@设备IP:/var/mobile/
ssh root@设备IP
dpkg -i /var/mobile/com.yg.douyintopbadge_1.1.0_iphoneos-arm64.deb
killall -9 Aweme || true
```

无根越狱用 `./build.sh --rootless` 编的那个包。

### B. TrollStore + TrollFools（免越狱，最省事）

1. 装 `TrollFools`
2. `dist/DouyinTopBadge.dylib` 传到手机，TrollFools 里选中抖音 → 注入这个 dylib
3. 打开抖音

TrollFools 注入的 dylib 不读 `/usr/lib/TweakInject`，配置走下面 `iconMode` 那节里的**可写目录**。

### C. 重签 IPA

```bash
unzip Douyin.ipa -d work
cp dist/DouyinTopBadge.dylib work/Payload/Aweme.app/
# 让主程序加载它（insert_dylib / azule / Sideloadly 的 "inject dylib" 都行）
insert_dylib --strip-codesig --inplace @executable_path/DouyinTopBadge.dylib work/Payload/Aweme.app/Aweme
ldid -S work/Payload/Aweme.app/Aweme
cd work && zip -qr ../Douyin-badge.ipa Payload
```

App Store 下的包是加密的（AppCrypt），重签前需要一份已解密的 IPA。

## 五、配置

dylib 按顺序找第一个存在的文件，读到就用它：

```
/var/mobile/Library/Preferences/com.yg.douyintopbadge.plist      ← 越狱用这个
/var/jb/var/mobile/Library/Preferences/com.yg.douyintopbadge.plist
/Library/Application Support/DouyinTopBadge/BadgeConfig.plist
/var/mobile/Media/DouyinTopBadge/BadgeConfig.plist               ← TrollStore / 侧载用这个
/var/mobile/Documents/DouyinTopBadge.plist
```

放一份进去：

```bash
mkdir -p /var/mobile/Media/DouyinTopBadge
cp BadgeConfig.plist /var/mobile/Media/DouyinTopBadge/BadgeConfig.plist
```

### 键

| 键 | 类型 | 说明 |
|---|---|---|
| `enabled` | bool | 总开关，`false` 就不画 |
| `name` | string | 显示的名字；空字符串则只显示图标 |
| `iconMode` | string | **`app`（默认）抖音原图标** / `douyin` 路径画的音符 / `file` 读 `iconPath` 的 PNG / `none` 不要图标 |
| `iconPath` | string | `iconMode = file` 时的图片路径，PNG 最好（带透明） |
| `pillColor` | string | 胶囊底色，`#RRGGBB` 或 `#RRGGBBAA`，也吃 `#RGB` |
| `textColor` | string | 文字色；`iconMode = douyin` 时音符主体也用它 |
| `pillSize` | number | 0.4–2.0，1.0 是原尺寸（胶囊高约 21.5pt） |
| `cornerRatio` | number | 0–0.5，相对胶囊高度。0.30 是参考图那种，0.5 是完整药丸 |
| `shadow` | bool | 胶囊投影 |
| `topOffset` | number | 距屏幕顶多少 pt，单位已按屏宽缩放；`-1` 表示自动 |
| `centerX` | number | 0–1 横向位置，0.5 居中 |

### 几个现成配方

**要原图标（默认就是这样，写出来只是为了对照）**
```xml
<key>iconMode</key><string>app</string>
<key>pillColor</key><string>#101010</string>
<key>textColor</key><string>#FFFFFF</string>
```

**美团那种白底黑字**
```xml
<key>name</key><string>美团</string>
<key>iconMode</key><string>file</string>
<key>iconPath</key><string>/var/mobile/Media/DouyinTopBadge/meituan.png</string>
<key>pillColor</key><string>#FFFFFF</string>
<key>textColor</key><string>#111111</string>
```

**拼多多那种红底纯文字（不要图标）**
```xml
<key>name</key><string>拼多多</string>
<key>iconMode</key><string>none</string>
<key>pillColor</key><string>#E8342A</string>
<key>textColor</key><string>#FFFFFF</string>
```

**往下挪一点，别跟抖音顶部搜索框打架**
```xml
<key>topOffset</key><real>52</real>
```

## 六、排错

| 现象 | 先看 |
|---|---|
| 什么都没有 | 控制台看 `[DouyinTopBadge] 已挂载` 有没有打印：`log stream --predicate 'eventMessage CONTAINS "DouyinTopBadge"'` |
| 打不到日志、也没徽标 | dylib 根本没被加载。越狱检查 `dpkg -l | grep douyin`；TrollFools 里确认注入成功 |
| 徽标出来但挡住内容 | 调 `topOffset`，或者把 `pillSize` 压到 0.8 |
| 灵动岛上被岛挡住 | 默认就是自动让开的；如果机型判断偏了，直接写死 `topOffset` |
| 改了 plist 没反应 | 路径不在候选列表里，或 plist 语法坏了（`plutil -lint` 一下）；实在不行重开抖音 |
| 侧滑/返回失效 | 不该发生——window 是 `userInteractionEnabled = NO`。如果真遇到，把 `windowLevel` 降到 `Normal + 1` |
