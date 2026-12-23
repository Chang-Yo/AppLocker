<p align="center">
  <img src="branding/applocker-icon.svg" alt="AppLocker 图标" width="128" height="128">
</p>

<h1 align="center">AppLocker</h1>

Android 应用锁：读取设备上已安装的应用，为任意应用设置**锁定时间**（倒计时 / 时间段 / 每日重复）。
锁定生效期间，该应用无法以任何方式打开。

- 仅支持 **Android 15（API 35）及以上**
- Flutter + Material 3，纯 Android 平台
- 所有锁定数据只保存在本机

## 功能

| 功能 | 说明 |
| --- | --- |
| 应用列表 | 读取设备上所有可启动的应用（含系统应用），支持按名称/包名搜索、按“已锁定/系统应用”过滤 |
| 倒计时锁定 | 从现在起 N 分钟后自动解锁 |
| 时间段锁定 | 指定开始与结束时刻（如 14:30 至 16:30） |
| 每日重复锁定 | 每天固定时段（如 22:00 – 次日 07:00），可指定星期几 |
| 二次确认 | 提交锁定前弹出确认弹窗；锁定是敏感操作，必须确认后才生效 |
| 解除锁定 | 在应用内随时解除（锁定期间打开被锁应用才会被拦截，本应用本身不受影响） |
| 卸载重装 | 锁定记录按包名保存在本机，应用卸载后重新安装，锁定依然有效 |
| 权限引导 | 无障碍服务未开启时页面锁定在引导页；悬浮窗权限为可选项，随时可撤回 |

## 工作原理

### 拦截机制

Android 不允许普通应用直接知道“现在打开了哪个应用”，也不允许直接阻止别的应用启动。
唯一入口是**无障碍服务**（`AccessibilityService`）——系统会把窗口切换事件发给已授权的服务。

```
用户点开被锁应用
   ↓
AppLockAccessibilityService 收到窗口切换事件（事件携带包名）
   ↓
查询 LockStore：该包名是否处于锁定时段？
   ↓ 是
显示拦截层（按优先级）：
   1. 悬浮窗（有悬浮窗权限）：BlockerOverlay 直接覆盖在被锁应用上
   2. 备用拦截页：BlockActivity 全屏页面（不进最近任务，切走自动关闭）
   3. 兜底：拦截页也被系统“后台启动限制”挡住时，performGlobalAction(HOME) 送回桌面
```

拦截层每秒刷新剩余时间，锁定时段结束自动消失（此时用户看到的就是已解锁的应用）。

### 数据流

- 锁定规则的**权威数据在原生侧**（`LockStore`，本机 SharedPreferences，JSON 存储），
  无障碍服务与 Flutter 界面读同一份数据，因此界面没打开时服务也照常工作；
- Flutter 通过 MethodChannel 读写规则、读取应用列表与图标（宿主类 `LockerChannels`）；
- 原生按“查询那一刻”算好 `activeNow` / `currentWindowEndMillis` / `nextStartMillis` 返回给界面：
  **时间计算只有原生这一份实现**（`LockRule.kt`，有单元测试覆盖），界面只做展示格式化。

### 敏感权限

| 权限 | 用途 | 授予方式 | 不授予的后果 |
| --- | --- | --- | --- |
| 无障碍服务 | 识别前台应用并拦截 | 用户在系统设置中手动开启（引导页提供直达按钮） | 无法使用本应用（页面锁定在引导页） |
| 悬浮窗（可选） | 拦截层覆盖在被锁应用上 | 用户在系统设置中手动开启 | 改用备用拦截页，效果相同 |
| QUERY_ALL_PACKAGES | 读取已安装应用列表 | 安装时声明（普通权限） | 只能看到本应用自己 |

本应用不申请网络权限，锁定数据不联网、不上传。

## 目录结构

```
lib/
├── main.dart                       # 入口：组装控制器
├── src/
│   ├── app.dart                    # MaterialApp、本地化、权限路由（引导页 ↔ 主界面）
│   ├── core/                       # 主题与展示格式化
│   ├── data/                       # 数据模型 + 原生通道封装（LockerApi）
│   ├── state/                      # ChangeNotifier 控制器（权限/锁定/应用列表）
│   └── features/                   # 界面
│       ├── permission/             # 权限引导页
│       ├── home/                   # 应用列表 + 锁定配置面板 + 二次确认弹窗
│       └── about/                  # 关于弹窗
android/app/src/main/kotlin/com/changyo/app_locker/
├── MainActivity.kt                 # FlutterActivity + 通道注册
├── channels/LockerChannels.kt      # 全部 MethodChannel / EventChannel 的宿主
├── core/                           # LockRule（时间计算）、LockStore（持久化）、Permissions、BlockerTexts
├── apps/InstalledAppsRepository.kt # PackageManager 查询与图标
└── blocker/                        # 无障碍服务、悬浮窗拦截层、备用拦截页
android/app/src/main/res/
├── drawable/ic_launcher_foreground.xml   # 启动图标前景（矢量图）
├── drawable/ic_launcher_monochrome.xml   # 单色层（系统“主题图标”开启时使用）
├── mipmap-anydpi-v26/ic_launcher.xml     # 自适应图标：背景色 + 前景 + 单色层
└── values/colors.xml                     # 图标底色（纯白）
android/app/src/test/               # LockRule 时间计算单元测试（纯 JVM）
test/                               # Dart 模型解析与格式化单元测试
branding/                           # 图标与 LOGO 设计稿（纯文本 SVG）
```

## 应用图标

图标是一枚挂锁，钥匙孔的位置是一个沙漏：锁表示“锁定”，沙漏表示“只在一段时间内”。
画法参照 Google 自家产品的图标：白色圆形底，图形只用 Google 调色板里的纯色块
（蓝 `#4285F4`、深蓝 `#1967D2`、黄 `#FBBC04`），没有描线和渐变。
图形在 108dp 画布里占 44×50dp，和 Calendar、Contacts 等图标的图形处于同一范围。

- `branding/applocker-icon.svg` 是设计稿（页首的图标就是它）；`branding/applocker-mark.svg` 是不带底色的纯标志（适合浅色背景）。
- Android 侧是**自适应图标**，由背景色、前景矢量图、单色层三部分组成。图形离画布中心最远 30dp，
  在系统规定的安全区（半径 33dp）以内，所以桌面无论把图标裁成圆形还是圆角方形都切不到它。
- 三个矢量文件与设计稿出自同一组图形数据，坐标单位是 dp，全部是可读的文本，没有图片生成步骤；要改图形时四处一起改。

## 开发与构建

```bash
flutter pub get
flutter run                         # 连接 Android 15+ 设备或模拟器
flutter build apk --debug           # 构建调试包
flutter build apk --release         # 构建发布包（当前使用 debug 签名）
```

Gradle 需要能访问 `dl.google.com` / `maven.google.com`；
如需代理，在 `~/.gradle/gradle.properties` 里配置 `systemProp.http(s).proxyHost/proxyPort`。

## 测试

```bash
flutter test                                     # Dart 单元测试
cd android && ./gradlew :app:testDebugUnitTest    # Kotlin 单元测试
```

Kotlin 单元测试覆盖的时间计算要点：倒计时/时间段的生效与过期、每日时段跨午夜、
按星期过滤、跨午夜窗口归属开始日、“开始与结束时刻相同”等非法输入、JSON 往返一致性。

## 已知限制

- 只支持 Android 15 及以上（`minSdk = 35`）。
- 无障碍服务必须由用户在系统设置中手动开启，这是 Android 的强制要求。
- 若在系统设置中关闭无障碍服务或撤回悬浮窗权限，拦截会立即失效（本应用回到引导页）。
- 系统应用（如“设置”）也可以锁定，锁定时同样会被拦截。
- `QUERY_ALL_PACKAGES` 在 Google Play 上架时属于需申报权限；本应用定位为本机工具，未做上架适配。
