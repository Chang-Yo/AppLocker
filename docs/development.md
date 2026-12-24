# 开发指南

## 环境要求

- Flutter 3.47.9（stable），Dart SDK `^3.13.7`
- JDK 21（CI 使用 temurin 21；Gradle 编译目标为 Java 17）
- Android SDK，`minSdk = 33`（Android 13 及以上）
- Android 13+ 真机或模拟器；目前在 Android 13（API 33）和 Android 17（API 37）模拟器上验证过

## 常用命令

```bash
flutter pub get
flutter run                         # 连接 Android 13+ 设备或模拟器
flutter build apk --debug           # 构建调试包
flutter build apk --release         # 构建发布包（未配置签名时退回 debug 签名）

flutter analyze                     # 静态检查
flutter test                        # Dart 单元/控件测试
cd android && ./gradlew :app:testDebugUnitTest   # Kotlin 单元测试
```

仓库不提交 `android/local.properties` 和 Gradle wrapper 等由 Flutter 生成的文件。第一次跑 Kotlin 单测或从命令行用 Gradle 之前，先执行一次：

```bash
flutter build apk --debug --config-only
```

Gradle 需要能访问 `dl.google.com` / `maven.google.com`；如需代理，在 `~/.gradle/gradle.properties` 里配置 `systemProp.http(s).proxyHost/proxyPort`。

## 本地联调反馈与匿名统计

发布包固定访问 `https://applocker.changyo.me`。调试时：

- **反馈接口**（Flutter 侧）默认也走生产地址，可用 `--dart-define=APP_LOCKER_FEEDBACK_BASE_URL=http://127.0.0.1:8793` 覆盖：

  ```bash
  flutter run --dart-define=APP_LOCKER_FEEDBACK_BASE_URL=http://127.0.0.1:8793
  ```

- **匿名统计**（原生侧）的调试包默认向 `http://127.0.0.1:8793` 上报（`android/app/build.gradle.kts` 里的 `SITE_BASE_URL`），需要先做端口转发：

  ```bash
  adb reverse tcp:8793 tcp:8793
  ```

  调试版 Manifest 允许明文 HTTP；发布版不受影响。

两个地址都需要一个在 `127.0.0.1:8793` 上监听、实现对应接口的本地服务。官网与后端服务单独维护，不在本仓库中；统计上报失败不影响任何功能。单元测试里用本机临时 HTTP 服务器覆盖了反馈和更新接口的流程，不依赖外部服务。

## 目录结构

```
lib/
├── main.dart                       # 入口：组装控制器
└── src/
    ├── app.dart                    # MaterialApp、本地化、路由（条款页 → 引导页 ↔ 主界面）
    ├── core/                       # 主题、常量与展示格式化
    ├── data/                       # 数据模型 + 原生通道封装（LockerApi）+ 版本信息解析
    │   ├── feedback_api.dart       # 反馈提交与状态查询
    │   ├── feedback_models.dart    # 反馈类型、状态、记录与回执
    │   ├── feedback_store.dart     # 本机反馈历史（SharedPreferences）
    │   └── platform/locker_api.dart
    ├── state/                      # ChangeNotifier 控制器
    │   ├── apps_controller.dart
    │   ├── feedback_controller.dart
    │   ├── lock_controller.dart
    │   ├── permission_controller.dart
    │   ├── terms_controller.dart
    │   └── update_controller.dart
    └── features/
        ├── terms/                  # 条款确认页（必须勾选才能进入）
        ├── permission/             # 权限引导页
        ├── home/                   # 应用列表 + 锁定配置面板 + 二次确认面板 + 未读回复铃铛
        ├── hardening/              # 加固页：守护服务、电池优化、通知、设备管理器、深度模式
        ├── about/                  # 关于页（提交反馈、检查更新、匿名统计入口）+ 更新面板
        └── feedback/               # 反馈面板：提交（最多 3 张截图）与反馈记录/回复

android/app/src/main/kotlin/com/changyo/app_locker/
├── MainActivity.kt                 # FlutterActivity + 通道注册
├── channels/LockerChannels.kt      # 全部 MethodChannel / EventChannel 的宿主
├── core/
│   ├── ActivityStats.kt            # 匿名统计：安装存活 / 活跃使用，后台串行上报
│   ├── AppUpdates.kt               # 应用内更新：版本号、安装权限、系统安装器
│   ├── BlockerTexts.kt             # 拦截层文案
│   ├── DeepMode.kt                 # 设备管理器 / 深度模式
│   ├── LockRule.kt                 # 时间计算 + 规则表只增不改
│   ├── LockStore.kt                # 锁定规则持久化（SharedPreferences JSON）
│   ├── Permissions.kt              # 权限状态查询与跳转
│   └── Terms.kt                    # 条款版本与确认状态
├── apps/InstalledAppsRepository.kt # PackageManager 查询与图标
└── blocker/
    ├── AppLockAccessibilityService.kt  # 盯着可见窗口，发现被锁窗口立即拦截
    ├── BlockerOverlay.kt               # 无障碍窗口层（拦截层本体）
    ├── BlockActivity.kt                # 备用拦截页
    ├── GuardService.kt                 # 守护服务（前台服务）；深度模式对齐与统计触发
    ├── BootReceiver.kt                 # 开机后拉起守护服务
    ├── SyncReceiver.kt                 # 系统闹钟到点后对齐深度模式
    ├── LockAdminReceiver.kt            # 设备管理应用的入口
    └── LeaveDeepModeReceiver.kt        # adb 退出深度模式的入口

android/app/src/main/res/
├── drawable/ic_launcher_foreground.xml   # 启动图标前景（矢量图）
├── drawable/ic_launcher_monochrome.xml   # 单色层（系统“主题图标”开启时使用）
├── drawable/ic_stat_guard.xml            # 守护通知的小图标
├── layout/blocker_overlay.xml            # 拦截层版式
├── mipmap-anydpi-v26/ic_launcher.xml     # 自适应图标：背景色 + 前景 + 单色层
├── values/colors.xml                     # 图标底色（纯白）
├── xml/accessibility_service_config.xml  # 无障碍服务配置
├── xml/device_admin.xml                  # 设备管理应用声明
└── xml/file_paths.xml                    # 应用内更新：只把 cache/updates/ 开放给系统安装器

android/app/src/test/             # LockRule 时间计算单元测试（纯 JVM）
test/                             # Dart 测试：模型、格式化、条款页、更新、反馈、锁定面板、关于页
integration_test/                 # 端到端测试（要连设备）：原生真的拒绝覆盖 / 删除规则
.github/workflows/android.yml     # CI：检查 + 按标签构建并发布
branding/                         # 图标与 LOGO 设计稿（纯文本 SVG）
docs/                             # 本目录
```

## 测试

```bash
flutter analyze
flutter test
cd android && ./gradlew :app:testDebugUnitTest
```

CI 跑的就是这三条命令（Kotlin 单测前先执行 `flutter build apk --debug --config-only`）。

- Dart 测试里有一组用本机临时服务器跑的检查更新流程（版本比较、`latest.json` 解析、启动及回到前台的静默检查、提示框与“以后再说”的 6 小时静默、下载、授权、点击后自动下载并交给系统安装器、下载到一半取消），以及反馈接口（multipart 提交、状态查询、429/422 提示、回执重试、最多 3 张截图、未读回复和铃铛），以及关于页底部匿名统计入口与开关。
- Kotlin 单元测试覆盖时间计算要点：倒计时/时间段的生效与过期、每日时段跨午夜、按星期过滤、跨午夜窗口归属开始日、“开始与结束时刻相同”等非法输入、JSON 往返一致性。

“锁定不能解除”在三层各有测试：

- Dart 控件测试（`test/lock_config_sheet_test.dart`）：已锁定应用的面板里没有任何能解除或修改的按钮，确认面板写明“不能解除”，有锁定没到期时加固页没有“退出深度模式”；
- Kotlin 单元测试（`LockRuleTest` 里的 `withAdded_*`）：已有的规则不会被覆盖，到期之后才能重新锁定；
- 端到端测试（`integration_test/locks_cannot_be_removed_test.dart`）：在真实系统上绕过界面直接调原生接口，确认原生真的拒绝覆盖、没有删除接口、有锁定时拒绝退出深度模式。

端到端测试要先启动模拟器或接上真机，不在 CI 里：

```bash
flutter test integration_test/locks_cannot_be_removed_test.dart -d <设备>
```

## 拦截日志排查

拦截服务的详细日志默认关闭。打开它不用重新编译：

```bash
adb shell setprop log.tag.AppLocker VERBOSE
adb logcat -s AppLocker:V
```

会看到每次判断的输入和结论（`evaluate[...] windows=[...]`、`overlay show: ... frame=...`）、深度模式的每次对齐（`deep sync: ...`）和触发对齐的事件（`resync trigger: ...`）。

看完关掉：

```bash
adb shell setprop log.tag.AppLocker INFO
```

要设回系统的默认级别；不要设成 `ERROR`，那样连“拦了谁 / 为什么撤掉拦截层”这些默认就有的日志也会消失。

## 图标与品牌资源

图标是一枚挂锁，钥匙孔的位置是一个沙漏：锁表示“锁定”，沙漏表示“只在一段时间内”。画法参照 Google 自家产品的图标：白色圆形底，图形只用 Google 调色板里的纯色块（蓝 `#4285F4`、深蓝 `#1967D2`、黄 `#FBBC04`），没有描线和渐变。图形在 108dp 画布里占 44×50dp，和 Calendar、Contacts 等图标的图形处于同一范围。

- `branding/applocker-icon.svg` 是设计稿（README 页首的图标就是它）；`branding/applocker-mark.svg` 是不带底色的纯标志（适合浅色背景）。
- Android 侧是**自适应图标**，由背景色、前景矢量图、单色层三部分组成。图形离画布中心最远 30dp，在系统规定的安全区（半径 33dp）以内，所以桌面无论把图标裁成圆形还是圆角方形都切不到它。
- 三个矢量文件与设计稿出自同一组图形数据，坐标单位是 dp，全部是可读的文本，没有图片生成步骤；要改图形时四处一起改。

---

相关文档：[README](../README.md) · [使用说明](usage.md) · [工作原理](how-it-works.md) · [隐私与权限](privacy.md) · [发布流程](release.md)
