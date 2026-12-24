# 隐私与权限

AppLocker 是只在本机运行的应用锁，没有账号系统，锁定内容不会上传。这份文档列出 App 申请的权限、联网行为和本地保存的内容；官网侧的说明见 [applocker.changyo.me/privacy](https://applocker.changyo.me/privacy/)。

## 数据原则

- 锁定规则（包名、锁定时间）、条款确认状态、反馈记录和统计开关只保存在本机。
- 不需要登录或注册，没有广告 SDK，也没有第三方统计 SDK。
- 联网只访问 `applocker.changyo.me`：检查更新、提交与查询反馈、匿名统计上报。
- 调试包可以把地址指向本机 `127.0.0.1:8793` 便于联调；发布包固定使用 `https://applocker.changyo.me`。

## 敏感权限

| 权限 | 用途 | 授予方式 | 不授予的后果 |
| --- | --- | --- | --- |
| 无障碍服务 | 识别屏幕上可见的窗口属于哪个应用、取窗口位置，并盖拦截层 | 用户在系统设置中手动开启（引导页有直达按钮） | 普通模式下无法使用（页面停在引导页） |
| QUERY_ALL_PACKAGES | 读取已安装应用列表 | 安装时声明（普通权限） | 只能看到本应用自己 |
| FOREGROUND_SERVICE、FOREGROUND_SERVICE_SPECIAL_USE | 守护服务（前台服务；`specialUse` 类型从 Android 14 起必需） | 安装时声明（普通权限） | — |
| POST_NOTIFICATIONS | 显示“AppLocker 守护中”常驻通知 | 确认条款后弹一次授权框，拒绝后只能去系统设置里开 | 守护服务照常运行，只是看不到通知 |
| REQUEST_IGNORE_BATTERY_OPTIMIZATIONS | 弹出系统的“允许后台运行”对话框 | 用户在“加固”页点按钮后选择允许 | 部分系统的一键清理会杀掉 AppLocker |
| RECEIVE_BOOT_COMPLETED | 开机后拉起守护服务 | 安装时声明（普通权限） | 重启后要等 AppLocker 被打开一次 |
| SCHEDULE_EXACT_ALARM | 到锁定时段的开始/结束时刻唤醒 AppLocker 对齐（深度模式） | 系统设置“闹钟和提醒”；拿不到时改用不精确的闹钟 | 见[已知限制](usage.md#已知限制) |
| INTERNET | 检查更新：读取版本信息、下载安装包；提交反馈、查询回复和匿名统计上报 | 安装时声明（普通权限） | 检查更新、反馈和统计上报都会失败 |
| REQUEST_INSTALL_PACKAGES | 安装更新包 | 系统设置“允许来自此来源的应用”（只针对 AppLocker，更新面板有直达按钮） | 能下载，但装不上 |
| 设备管理器（可选） | 让“强行停止”无效、卸载前要求停用 | 应用内点按钮，系统弹窗确认 | 可选功能不可用 |
| 设备所有者 / 深度模式（可选） | 由系统暂停被锁应用 | 电脑上执行 adb 命令 | 可选功能不可用 |

## 联网行为

### 检查更新

确认当前条款后，每次打开 AppLocker 以及每次从后台回到前台时，都会在后台读取 `https://applocker.changyo.me/download/latest.json`（版本号和更新说明），用来检查是否有新版本；这个请求只读取版本信息，不包含本机数据。有新版本时会弹出提示框，只有你点“下载更新”后才下载对应安装包；点“以后再说”只在本机记录该版本 6 小时内不再自动提示。关于页的“检查更新”读取同一个文件。最后一步始终由系统安装器确认。

### 提交反馈与查询回复

只有你点“提交”后，App 才向 `https://applocker.changyo.me/api/feedback` 发送：

- 反馈类型（`bug` / `suggestion` / `other`）、正文（最多 2000 字）、选填的联系方式（最多 100 字）；
- 最多 3 张截图（单张不超过 1.5 MB）；
- AppLocker 版本、Android 版本，以及一个随机的 UUID v4 回执。

打开应用或回到前台时，若本机有反馈记录，App 会用回执向 `POST /api/feedback/status` 批量查询处理状态和回复（每批最多 50 条）；没有反馈记录时不会发起这类请求。反馈记录保存在本机 SharedPreferences，截图不在本机保留副本。

反馈内容和截图保存在服务端的 Cloudflare R2，仅用于排查问题和回复；截图保留 60 天后由定时任务自动清理。

### 匿名使用统计

默认开启，入口在关于页底部的“匿名使用统计”，可以随时关闭。守护服务在后台采集和上报，不依赖打开界面。

- 每天最多发送两次 `POST https://applocker.changyo.me/api/activity`；
- 内容只有北京时间的日期 `day`、当天随机生成的 UUID v4 `id`（零点换新）和 `active` 标记；
- 不含锁定记录、应用列表、账号或设备标识；
- 服务端只保存由日期和当天随机编号计算的 SHA-256 标记，约 180 天后清理；
- 上报失败不影响任何功能，10 分钟后重试；关闭开关或未确认当前条款时不会上报。

### 服务端日志

服务由 Cloudflare 承载，会产生常规的访问日志（IP 地址、时间和请求路径）。详细说明见官网的[隐私说明](https://applocker.changyo.me/privacy/)。

## 本地数据

- SharedPreferences `app_locker_store`：锁定规则、条款确认版本与确认时间。
- SharedPreferences `app_locker_activity`：统计开关、当天随机编号、当天是否已上报存活/活跃、失败重试时间。
- SharedPreferences `applocker-feedback-history`：反馈记录摘要（类型、正文、处理状态、开发者回复、已读时间）。截图不会在本地保留副本。
- 下载的更新包保存在缓存目录 `cache/updates/`，只通过 FileProvider 临时开放给系统安装器。
- 卸载 AppLocker 或清除其数据会删除这些内容；系统自动备份开着时，重装后可能恢复部分数据。

## 条款版本

条款当前版本为 4：除了版本 3 加入的匿名使用统计披露，还新增了打开应用及回到前台时自动检查更新的披露。已确认旧版本的用户更新后需要重新确认一次；确认后才会开始自动检查更新和统计上报。

---

相关文档：[README](../README.md) · [使用说明](usage.md) · [工作原理](how-it-works.md) · [开发指南](development.md) · [发布流程](release.md)
