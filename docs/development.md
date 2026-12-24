# 开发指南

## 环境与命令

- Flutter 3.47.9（stable）、Dart SDK `^3.13.7`
- JDK 21（Gradle 编译目标 Java 17）、Android SDK
- `minSdk = 33`；真机/模拟器 Android 13+（API 33、API 37 模拟器验证过）

```bash
flutter pub get
flutter run
flutter build apk --debug
flutter build apk --release
flutter analyze
flutter test
```

Kotlin 单测和命令行 Gradle 需要先生成一次本地配置（仓库不提交 `local.properties` 和 Gradle wrapper）：

```bash
flutter build apk --debug --config-only
cd android && ./gradlew :app:testDebugUnitTest
```

Gradle 需要访问 `dl.google.com` / `maven.google.com`；代理可在 `~/.gradle/gradle.properties` 配置。

## 本地联调

- 反馈接口（Flutter）：`flutter run --dart-define=APP_LOCKER_FEEDBACK_BASE_URL=http://127.0.0.1:8793`
- 匿名统计（原生调试包）：默认向 `http://127.0.0.1:8793` 上报，先执行 `adb reverse tcp:8793 tcp:8793`
- 发布包固定访问 `https://applocker.changyo.me`；后端不在本仓库，上报失败不影响功能

## 目录

- `lib/src/`：`app.dart` 路由；`core/` 主题与格式化；`data/` 模型、反馈接口和 `platform/locker_api.dart`；`state/` 控制器；`features/` 条款、权限、主页、加固、关于和反馈界面。
- `android/app/src/main/kotlin/com/changyo/app_locker/`：
  - `MainActivity.kt`、`channels/LockerChannels.kt`：Flutter 入口与全部通道；
  - `core/`：`LockRule`/`LockStore` 规则、`DeepMode` 设备所有者、`Permissions` 权限状态、`AppUpdates` 更新安装、`ActivityStats` 统计、`Terms` 条款；
  - `blocker/`：`AppLockAccessibilityService` + `BlockerOverlay`/`BlockActivity` 拦截，`GuardService` 守护与通知，`BootReceiver`/`SyncReceiver`/`LockAdminReceiver`/`LeaveDeepModeReceiver` 系统入口。
- `android/app/src/main/res/`：图标、拦截层版式、无障碍配置、设备管理声明和 FileProvider 路径。
- `test/`：Dart 单元与控件测试；`android/app/src/test/`：`LockRule` 时间计算单测；`integration_test/`：连设备的端到端测试；`docs/`：本目录。

## 测试

```bash
flutter analyze
flutter test
cd android && ./gradlew :app:testDebugUnitTest
```

CI 跑这三条（Kotlin 前先执行 `flutter build apk --debug --config-only`）。

- Dart 测试覆盖更新流程（版本比较、`latest.json`、启动/回前台检查、6 小时静默、下载安装）、更新说明 Markdown 渲染与链接过滤、反馈接口与未读回复、无障碍状态误报与守护失败提示、锁定面板、条款门控和关于页。
- Kotlin 单测覆盖 `LockRule` 时间计算和规则只增不改；端到端测试验证原生拒绝覆盖/删除规则和退出深度模式限制，需要设备：

```bash
flutter test integration_test/locks_cannot_be_removed_test.dart -d <设备>
```

## 拦截日志排查

```bash
adb shell setprop log.tag.AppLocker VERBOSE
adb logcat -s AppLocker:V
# 看完调回默认级别
adb shell setprop log.tag.AppLocker INFO
```

日志会输出每次判断（`evaluate[...]`、`overlay show`）、区块拦截/清除、深度模式对齐（`deep sync`）和重连事件；不要设为 `ERROR`，否则默认的拦截日志也会消失。

## 图标与品牌

锁体是挂锁，钥匙孔是沙漏：锁表示“锁定”，沙漏表示“只在一段时间内”。设计稿在 `branding/applocker-icon.svg`（带底色）和 `branding/applocker-mark.svg`（无底色）。

Android 使用自适应图标：背景色 + 前景矢量 + 单色层；图形在 108dp 画布中占 44×50dp，离中心最远 30dp，位于系统安全区内。修改图形时三处矢量资源与设计稿一起改。

---

相关文档：[README](../README.md) · [使用说明](usage.md) · [工作原理](how-it-works.md) · [隐私与权限](privacy.md) · [发布流程](release.md)
