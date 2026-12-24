<p align="center">
  <img src="branding/applocker-icon.svg" alt="AppLocker 图标" width="128" height="128">
</p>

<h1 align="center">AppLocker</h1>

<p align="center">
  <strong>锁住应用，就只能等到时间结束。</strong><br>
  Android 15+ 的本机应用锁 · Flutter + Kotlin
</p>

<p align="center">
  <a href="https://github.com/Chang-Yo/AppLocker/actions/workflows/android.yml"><img src="https://github.com/Chang-Yo/AppLocker/actions/workflows/android.yml/badge.svg" alt="Android CI"></a>
  <img src="https://img.shields.io/badge/Android-15%2B-3DDC84" alt="Android 15+">
  <img src="https://img.shields.io/badge/Flutter-Material%203-02569B" alt="Flutter">
</p>

<p align="center">
  <a href="https://applocker.changyo.me">官网</a> ·
  <a href="https://github.com/Chang-Yo/AppLocker/releases">下载</a> ·
  <a href="docs/usage.md">文档</a> ·
  <a href="https://github.com/Chang-Yo/AppLocker/issues">反馈</a>
</p>

AppLocker 让你给手机上的任意应用设一段锁定时间：倒计时、指定时间段，或每天重复的时段。锁定生效期间，那个应用打不开；**锁定一经确认就不能解除、不能修改**，只能等它到期，或者卸载 AppLocker。

普通模式下，拦截通过 Android 无障碍服务用窗口层盖住被锁应用；另外提供可选的设备管理器和深度模式（设备所有者），让锁定不容易被系统清理或顺手关掉。

- 仅支持 **Android 15（API 35）及以上**
- 锁定规则只保存在本机；联网仅用于检查更新、提交与查询反馈，以及可关闭的匿名使用统计
- 官网、下载同步、反馈接收和统计服务单独维护，不在本仓库中

## 核心特性

- **三种锁定方式**：从现在起 N 分钟（倒计时）、固定起止时刻（时间段）、每天重复的时段（可指定星期几）。
- **锁定不可解除**：提交前有二次确认；确认之后应用内没有任何解除或修改入口，每日重复的锁定不会到期。锁定按包名保存，被锁应用卸载重装后仍然生效。
- **拦截与保活**：无障碍窗口层盖住被锁应用，支持分屏、画中画和多任务切换；前台守护服务与开机自启让拦截在划掉任务、重启后继续工作。
- **更难被绕过**：可选设备管理器让系统设置里的“强行停止”无效；可选深度模式让 AppLocker 成为设备所有者，被锁应用在时段内由系统直接暂停，进程根本不会启动。
- **应用内更新与反馈**：打开应用及回到前台时自动检查新版本，发现更新时弹出提示框（点“以后再说”后同一版本 6 小时内不再自动提示），确认后自动下载并在下载完成后打开系统安装器（关于页也可以手动检查更新）；提交问题反馈、功能建议或其他，最多附 3 张截图；可以查看反馈历史和开发者回复，有新回复时主页顶部会出现小铃铛。
- **隐私优先**：没有账号，也不需要联网才能上锁。匿名使用统计默认开启，可在关于页底部关闭，只上报“安装存活”和“活跃使用”两个每日计数，不包含锁定记录、应用列表或设备标识。

## 下载与安装

- 官网：[applocker.changyo.me](https://applocker.changyo.me)
- 安装包：[GitHub Releases](https://github.com/Chang-Yo/AppLocker/releases)
- 系统要求：Android 15（API 35）及以上

首次打开需要确认风险条款并开启无障碍服务；使用深度模式需要电脑执行一条 adb 命令，步骤见[使用说明](docs/usage.md#深度模式设备所有者)。

## 文档

| 文档 | 内容 |
| --- | --- |
| [使用说明](docs/usage.md) | 锁定方式、权限设置、深度模式开关、检查更新、提交反馈、匿名统计、已知限制 |
| [工作原理](docs/how-it-works.md) | 拦截流程、锁定为什么不能解除、保活、深度模式、数据流 |
| [隐私与权限](docs/privacy.md) | 申请的权限、联网访问的地址、反馈和匿名统计具体发送什么 |
| [开发指南](docs/development.md) | 环境要求、项目结构、构建、测试、拦截日志排查、图标资源 |
| [发布流程](docs/release.md) | 签名密钥、版本标签、CI 发布、应用内更新与 R2 同步 |

官网还有两份面向用户的说明：[深度模式](https://applocker.changyo.me/deep-mode/) · [隐私说明](https://applocker.changyo.me/privacy/)。

## 快速开始

环境：Flutter 3.47.9（stable）、JDK 21、Android SDK，以及 Android 15+ 真机或模拟器。

```bash
flutter pub get
flutter run                         # 连接 Android 15+ 设备或模拟器
flutter build apk --debug           # 构建调试包
flutter build apk --release         # 构建发布包（未配置签名时退回 debug 签名）
```

常用检查：

```bash
flutter analyze
flutter test
cd android && ./gradlew :app:testDebugUnitTest
```

Gradle 需要能访问 `dl.google.com` / `maven.google.com`；如需代理，在 `~/.gradle/gradle.properties` 中配置 `systemProp.http(s).proxyHost/proxyPort`。目录结构、端到端测试和日志排查见[开发指南](docs/development.md)。

## 参与反馈

使用中遇到问题或有功能建议，可以在 App 的“关于 → 提交反馈”里直接发送（支持截图和回复通知），也可以到 [GitHub Issues](https://github.com/Chang-Yo/AppLocker/issues) 留言。
