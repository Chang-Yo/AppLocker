<p align="center">
  <img src="branding/applocker-icon.svg" alt="AppLocker 图标" width="128" height="128">
</p>

<h1 align="center">AppLocker</h1>

<p align="center">
  <strong>锁住应用，就只能等到时间结束。</strong><br>
  Android 13+ 的本机应用锁 · Flutter + Kotlin
</p>

<p align="center">
  <a href="https://github.com/Chang-Yo/AppLocker/actions/workflows/android.yml"><img src="https://github.com/Chang-Yo/AppLocker/actions/workflows/android.yml/badge.svg" alt="Android CI"></a>
  <img src="https://img.shields.io/badge/Android-13%2B-3DDC84" alt="Android 13+">
  <img src="https://img.shields.io/badge/Flutter-Material%203-02569B" alt="Flutter">
</p>

<p align="center">
  <a href="https://applocker.changyo.me">官网</a> ·
  <a href="https://github.com/Chang-Yo/AppLocker/releases">下载</a> ·
  <a href="docs/usage.md">文档</a> ·
  <a href="https://github.com/Chang-Yo/AppLocker/issues">反馈</a>
</p>

给手机上的任意应用设一段锁定时间：倒计时、指定时间段，或每天重复的时段。锁定生效期间应用打不开；**确认后不能解除或修改**，只能等到期或卸载 AppLocker。

普通模式用无障碍窗口层拦截；可选设备管理器和深度模式（设备所有者）提高可靠性。锁定规则只保存在本机，无需登录。

## 功能

- **三种锁定方式**：倒计时、时间段、每日重复（可指定星期几）。
- **锁定不可解除**：二次确认后应用内没有解除或修改入口；按包名保存，卸载重装后仍生效。
- **拦截与守护**：支持分屏、画中画和多任务；守护服务常驻，开机自启；无障碍开关开着但服务断开时，通知会明确显示“锁定已失效”并直达设置，不再误报生效中。
- **深度模式（可选）**：AppLocker 成为设备所有者后，由系统直接暂停被锁应用，不依赖 AppLocker 进程；需要电脑执行一条 adb 命令。
- **Material You 界面**：强调色跟随系统壁纸取色，深浅色自动切换，支持 Android 14+ 的预测性返回手势。
- **更新与反馈**：启动及回到前台自动检查更新（“以后再说”静默 6 小时），应用内下载并交给系统安装器；更新说明只显示文字和贡献者，过滤链接；反馈最多附 3 张截图并支持回复通知。
- **隐私优先**：没有账号和广告/统计 SDK；匿名统计只上报两个每日计数，可在关于页关闭。

## 下载与安装

- 官网：[applocker.changyo.me](https://applocker.changyo.me)
- 安装包：[GitHub Releases](https://github.com/Chang-Yo/AppLocker/releases)
- 系统要求：Android 13（API 33）及以上

首次打开需确认风险条款并开启无障碍服务；部分国产系统需要允许受限设置、自启动和后台运行。步骤与已知限制见[使用说明](docs/usage.md)。

## 文档

| 文档 | 内容 |
| --- | --- |
| [使用说明](docs/usage.md) | 锁定方式、权限设置、深度模式、更新/反馈/统计、已知限制 |
| [工作原理](docs/how-it-works.md) | 拦截流程、不可解除、守护与状态检测、深度模式、数据流 |
| [隐私与权限](docs/privacy.md) | 权限清单、联网行为、本地数据 |
| [开发指南](docs/development.md) | 环境、项目结构、测试、日志排查、图标 |
| [发布流程](docs/release.md) | 签名、标签发布、应用内更新与 R2 同步 |

官网另有 [深度模式](https://applocker.changyo.me/deep-mode/) 和 [隐私说明](https://applocker.changyo.me/privacy/)。

## 开发

环境：Flutter 3.47.9（stable）、JDK 21、Android SDK，以及 Android 13+ 真机或模拟器。

```bash
flutter pub get
flutter run
flutter analyze
flutter test
flutter build apk --debug
```

目录结构、端到端测试和日志排查见[开发指南](docs/development.md)。Gradle 需要访问 `dl.google.com` / `maven.google.com`，如需代理可在 `~/.gradle/gradle.properties` 配置。

## 反馈

App 内“关于 → 提交反馈”可直接发送（支持截图和回复通知），也可以到 [GitHub Issues](https://github.com/Chang-Yo/AppLocker/issues) 留言。
