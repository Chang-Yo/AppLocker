# 隐私与权限

AppLocker 没有账号系统，锁定内容不会上传。官网侧说明见 [applocker.changyo.me/privacy](https://applocker.changyo.me/privacy/)。

- 锁定规则、条款状态、反馈记录和统计开关只保存在本机。
- 没有广告或第三方统计 SDK；联网只访问 `applocker.changyo.me`（调试包可指向本机 `127.0.0.1:8793`）。
- 联网仅用于检查更新、提交与查询反馈、匿名统计上报。

## 权限

| 权限 | 用途 | 不授予的后果 |
| --- | --- | --- |
| 无障碍服务 | 识别可见窗口属于哪个应用并盖拦截层；不读取文字和控件 | 普通模式不可用 |
| `QUERY_ALL_PACKAGES` | 读取已安装应用列表 | 只能看到本应用 |
| `FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_SPECIAL_USE` | 守护服务（`specialUse`，Android 14+ 必需） | — |
| `POST_NOTIFICATIONS` | 显示守护通知和断连提醒 | 守护照常运行，但看不到提醒 |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | 弹出“允许后台运行”对话框 | 部分系统清理会杀掉 AppLocker |
| `RECEIVE_BOOT_COMPLETED` | 开机后拉起守护服务 | 重启后需手动打开一次 |
| `SCHEDULE_EXACT_ALARM` | 深度模式时段边界精确唤醒；没有时用不精确闹钟 | 休眠期间时段切换可能推迟 |
| `INTERNET` | 检查更新、下载安装包、反馈、匿名统计 | 这些功能失败 |
| `REQUEST_INSTALL_PACKAGES` | 安装应用内更新 | 能下载但装不上 |
| 设备管理器（可选） | 让“强行停止”无效、卸载前要求停用 | 可选功能不可用 |
| 设备所有者 / 深度模式（可选） | 由系统暂停被锁应用 | 可选功能不可用 |

所有敏感权限都由用户在系统界面亲自授予；应用不会自动开启无障碍服务。

## 联网

### 检查更新

确认条款后，每次打开 AppLocker 以及从后台回到前台时，会读取 `https://applocker.changyo.me/download/latest.json`（版本号和更新说明），不包含本机数据。只有点“下载更新”才下载安装包；点“以后再说”只在本机记录 6 小时静默。安装前还要允许“安装未知应用”，最后始终由系统安装器确认。

### 提交反馈与查询回复

只有用户点“提交”才向 `https://applocker.changyo.me/api/feedback` 发送：

- 类型（`bug` / `suggestion` / `other`）、正文（≤2000 字）、联系方式（≤100 字）；
- 最多 3 张截图（单张 ≤1.5 MB）；
- AppLocker 版本、Android 版本、随机 UUID v4 回执。

打开应用或回前台时，如果有本机反馈记录，会用回执向 `POST /api/feedback/status` 批量查询状态和回复（每批 ≤50 条）；没有记录时不请求。反馈内容和截图存于服务端 Cloudflare R2，仅用于排查和回复；截图 60 天后自动清理，本地不保留截图副本。

### 匿名使用统计

默认开启，可在关于页底部关闭。守护服务后台运行，不依赖界面：

- 每天最多两次 `POST https://applocker.changyo.me/api/activity`；
- 内容只有北京时间日期 `day`、当天随机 UUID v4 `id` 和 `active` 标记；
- 不含锁定记录、应用列表、账号或设备标识；
- 服务端只保存日期与随机编号的 SHA-256 标记，约 180 天后清理；
- 上报失败不影响功能，10 分钟后重试；关闭开关或未确认条款时不上报。

服务端常规访问日志（IP、时间、请求路径）见官网隐私说明。

## 本地数据与条款

- `app_locker_store`：锁定规则、条款确认版本与时间。
- `app_locker_activity`：统计开关、当天随机编号、上报状态和重试时间。
- `applocker-feedback-history`：反馈摘要、处理状态和回复已读时间。
- 更新包保存在 `cache/updates/`，只通过 FileProvider 临时交给系统安装器。

卸载 AppLocker 或清除数据会删除以上内容；系统自动备份开启时重装后可能恢复部分数据。

条款当前版本为 4（新增自动检查更新披露；旧版本确认用户更新后需重新确认）。

---

相关文档：[README](../README.md) · [使用说明](usage.md) · [工作原理](how-it-works.md) · [开发指南](development.md) · [发布流程](release.md)
