# DouyinTopBadge — 抖音顶部徽标 dylib

注入抖音，在状态栏那一条里画一颗胶囊：**App 图标 + 名称**，就是美团、拼多多顶栏的那个样子。
图标、名字、底色、字色、大小、圆角、位置全部来自一个 plist，改完 1.5 秒内自动生效，不用重启 App。

---

---

## 零、已经编好了

GitHub Actions 上跑通，产物在 `dist/`：

| 文件 | 字节 | 说明 |
|---|---|---|
| `dist/DouyinTopBadge.dylib` | 166,800 | arm64，`LC_ID_DYLIB = /usr/lib/TweakInject/DouyinTopBadge.dylib`，不依赖 substrate |
| `dist/com.yg.douyintopbadge_1.8.0_iphoneos-arm64.deb` | 50,xxx | 无根越狱布局，postinst 自动 `killall -9 Aweme` |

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
| 隐藏 | 检测到 App 弹出任何 modal（相册、相机、分享面板）就把徽标 `hidden = YES`；隐藏视图不参与合成，玻璃不会去采别人画面 |
| 挂载 | **不开新窗口**：拿 App 自己的 keyWindow，把徽标视图直接加在 `rootViewController.view` 上。系统弹层（相册、菜单）天然盖在它上面，也彻底避开了"多一个窗口被 iOS 当成呈现承载者"导致的卡死 |
| 触摸 | 整个 window `userInteractionEnabled = NO`，手势原样落到抖音，视频照滑 |
| 绘制 | `YGBadgeView` 在 `drawRect` 里画胶囊：底色 → 图标 → 名称 |
| 图标 | `iconMode=app` 时先读抖音 bundle 里的 AppIcon（原图标本尊），读不到就用编进 dylib 的官方图标（180×180 PNG，base64 常驻），两边都拿不到才退回路径画的音符 |
| 落点 | 灵动岛/刘海机型自动放到状态栏**下面**，老机型（SE 那种）正好塞进状态栏行里居中；`topOffset` 可以强制指定 |
| 改配置 | 1.5 秒一次的定时器比对 plist 修改时间，变了就重画 |
| 设置页入口 | hook `AWESettingsViewModel -sectionDataArray`：主设置页靠「账号」分组标题认出来，在数组第 0 位插一个 `AWESettingSectionModel`（标题「插件」），里面一个 `AWESettingItemModel`（「顶部徽标」），`cellTappedBlock` push 二级页 |
| 液态玻璃 | 胶囊底换成 `UIVisualEffectView`，圆角裁剪成同形状；图标和文字在它上面单独一层，所以不会被玻璃盖住 |

**不 hook 抖音任何类**，不改它的视图层级，只多挂一个自己的窗口——这也是为什么它对风控几乎没暴露面。

## 二、调节项在二级页里

打开 **抖音 → 我 → 右上角设置**，列表最上面多一组「**插件**」，里面一行「**顶部徽标**」——入口走的是抖音自己的 `AWESettingsViewModel.sectionDataArray`（跟 DYYY / DYKiller 同一路子），不是另改 dataSource。点进去是二级页：

**基本**

| 行 | 控件 | 说明 |
|---|---|---|
| 显示徽标 | 开关 | 总开关 |
| 名称 | 输入框 | 清空就只显示图标 |
| 图标 | 分段 | 原图标 / 音符 / 无 |

**尺寸与位置**

| 行 | 控件 | 范围 |
|---|---|---|
| 大小 | 滑杆 | 0.60 – 1.80 |
| 圆角 | 滑杆 | 0 – 50%（按胶囊高度算，50% 是完整药丸） |
| 上下位置 | 滑杆 | −20 … +60 pt |
| 对齐系统时间 | 开关 | 开＝与系统时间同一水平中心；关＝落到状态栏下面 |

**外观**

| 行 | 控件 | 说明 |
|---|---|---|
| 液态玻璃 | 开关 | `UIGlassEffect`（iOS 26）/ 材质模糊（更早） |
| 胶囊底色 | 点了弹系统取色盘 | 右边带色块和 #RRGGBB |
| 文字颜色 | 同上 | 抖音音符模式下主体也吃这个色 |

拨完 0.6 秒自动写回 plist，退出页面时再强制写一次，重启抖音也不会丢。

## 三、文件

| 文件 | 作用 |
|---|---|
| `YGBadgeMain.m` | 入口。`+load` + 构造函数双保险；找场景、建窗口、前后台重建、配置热重载 |
| `YGBadgeView.h/.m` | 全部绘制：胶囊、抖音音符路径、App 图标、文字、自动落点 |
| `YGBadgeConfig.h/.m` | 单例配置：读 plist、颜色解析、写回、修改时间比对 |
| `YGBadgeSettings.h/.m` | 抖音设置页注入：数据源中转 + 7 行控件 |
| `BadgeConfig.plist` | 示例配置，覆盖进去就能用 |
| `DouyinTopBadge.plist` | 注入过滤：只认 `com.ss.iphone.ugc.Aweme` |
| `build.sh` | 一条命令：编 dylib → 签名 → 打 deb |
| `tools/mkdeb.py` | 纯 Python 的 deb 打包器，不依赖 `dpkg-deb` / `ar` / `tar` |
| `tools/gh_build.py` | 用 GitHub API 建仓、推代码、跑 Actions、取回产物 |
| `Makefile` / `control` | 有 Theos 的人直接 `make package` |
| `.github/workflows/build.yml` | 推到 GitHub 就自动编出 dylib + deb |

## 四、编译

> 这台 iPhone 上没有 clang / make / Theos，**在手机上编不出来**。下面三条路都能出 dylib。

### 路线 1：macOS 一条命令（最稳）

```bash
./build.sh              # → dist/DouyinTopBadge.dylib + dist/com.yg.douyintopbadge_1.8.0_iphoneos-arm64.deb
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

## 五、安装

### A. 越狱（Dopamine / palera1n / unc0ver，走 tweak 注入）

```bash
scp dist/com.yg.douyintopbadge_1.8.0_iphoneos-arm64.deb root@设备IP:/var/mobile/
ssh root@设备IP
dpkg -i /var/mobile/com.yg.douyintopbadge_1.8.0_iphoneos-arm64.deb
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

## 六、配置

**权威配置在抖音自己的容器里**——dylib 跑在抖音的沙盒里，写共享目录会被 `EPERM` 挡掉（v1.4.0 及之前就是这么丢配置的）：

```
<抖音容器>/Library/Preferences/com.yg.douyintopbadge.plist       ← 读写都在这，沙盒一定放行
```

其余路径只在读的时候兜底（旧版本迁移、手写配置），写的时候最多镜像一份过去，失败不影响结果：

```
/var/mobile/Library/Preferences/com.yg.douyintopbadge.plist      ← 镜像，Filza 可改
/var/jb/var/mobile/Library/Preferences/com.yg.douyintopbadge.plist
/Library/Application Support/DouyinTopBadge/BadgeConfig.plist
/var/mobile/Media/DouyinTopBadge/BadgeConfig.plist
/var/mobile/Documents/DouyinTopBadge.plist
```

⚠️ 卸载抖音会连带删掉容器里的配置。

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
| `cornerRatio` | number | 0–0.5，相对胶囊高度；设置页里显示成 0–50% 的滑杆。0.30 是参考图那种，0.5 是完整药丸 |
| `shadow` | bool | 胶囊投影 |
| `alignMode` | string | `""` 自动（老机型对齐时间、刘海机型让开）/ `clock` 对齐系统时间 / `below` 放在状态栏下面 |
| `topOffset` | number | **在落点基础上**的上下微调，单位 pt，默认 0 |
| `glass` | bool | 液态玻璃底 |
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

## 七、排错

| 现象 | 先看 |
|---|---|
| 什么都没有 | 控制台看 `[DouyinTopBadge] 已挂载` 有没有打印：`log stream --predicate 'eventMessage CONTAINS "DouyinTopBadge"'` |
| 打不到日志、也没徽标 | dylib 根本没被加载。越狱检查 `dpkg -l | grep douyin`；TrollFools 里确认注入成功 |
| 徽标出来但挡住内容 | 调 `topOffset`，或者把 `pillSize` 压到 0.8 |
| 设置页没有那一组 | 抖音版本把设置页换成了非 UITableView（SwiftUI 列表）就嗅探不到；此时改用 plist 调，功能完全一样 |
| 玻璃开关拨了没变化 | 检查是否同时开着「顶部徽标」；玻璃在纯色背景上本来就看不明显，动一下页面再看 |
| 灵动岛上被岛挡住 | 默认就是自动让开的；如果机型判断偏了，直接写死 `topOffset` |
| 打开相册整个页面卡死 | v1.6.0 已修：徽标不再单独开窗口，也不再挂在高层窗口上做玻璃采样 |
| 关掉抖音设置就重置 | v1.4.1 已修：旧版只往共享目录写，沙盒拒绝。升级后看日志 `读取配置：<容器路径>` 才对 |
| 改了 plist 没反应 | 路径不在候选列表里，或 plist 语法坏了（`plutil -lint` 一下）；实在不行重开抖音 |
| 侧滑/返回失效 | 不该发生——window 是 `userInteractionEnabled = NO`。如果真遇到，把 `windowLevel` 降到 `Normal + 1` |
