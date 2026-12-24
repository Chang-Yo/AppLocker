# 发布流程

## 本地签名

仓库里不保存任何密钥。`flutter build apk --release` 的规则：

- `android/key.properties` 存在：用它指定的密钥签名。发给别人安装时必须这样，因为 Android 只允许**同一把密钥**签名的包覆盖安装，换一把密钥就得先卸载。
- 不存在：退回 debug 签名，只适合自己装着试。

本地配置（两个文件都已被 `android/.gitignore` 忽略，不会进仓库）：

```bash
keytool -genkeypair -v -keystore android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

`android/key.properties`：

```properties
storePassword=密钥库口令
keyPassword=密钥口令
keyAlias=upload
storeFile=upload-keystore.jks     # 相对 android/ 目录
```

> **密钥要备份到不会丢的地方。丢了就永远无法再更新已安装的应用；泄露了，别人就能做一个“更新包”冒充 AppLocker。** `key.properties` 里是明文口令，不要贴到任何地方。

## 发布新版本

推送 `v` 开头的纯数字标签会触发 `.github/workflows/android.yml`：

```bash
git tag v1.0.1
git push origin v1.0.1
```

1. **检查**（每次推送 main、每个 PR、每个标签都会跑）：`flutter analyze`、`flutter test`、Kotlin 单元测试。
2. **构建并发布**（只在标签上跑，且检查通过后）：
   - 校验标签符合 `v1.2.0` 这种格式（应用只认纯数字版本号）；
   - 用标签设置 `versionName`（去掉 `v`），用工作流运行序号设置单调递增的 `versionCode`；
   - `flutter build apk --release`，发布成 GitHub Release，附件名 `applocker-v<标签小写>.apk`；
   - 调用 `POST https://applocker.changyo.me/api/sync`，把安装包和 `latest.json` 同步到官网的 R2 下载目录。

GitHub Actions Secrets 需要配置：

| Secret | 用途 |
| --- | --- |
| `KEYSTORE_BASE64` | 签名密钥库文件（base64 编码） |
| `KEYSTORE_PASSWORD` | 密钥库口令 |
| `KEY_ALIAS` | 密钥别名 |
| `KEY_PASSWORD` | 密钥口令 |
| `SYNC_TOKEN` | 发布后同步下载目录到官网服务的口令（官网与后端单独维护，不在本仓库） |

没有配置签名 Secret（`KEYSTORE_BASE64` 为空）时，工作流会退回 debug 签名，并在 Release 说明里注明。

```bash
base64 android/upload-keystore.jks > keystore.b64          # macOS / Linux / Git Bash
gh secret set KEYSTORE_BASE64 --repo Chang-Yo/AppLocker < keystore.b64
gh secret set KEYSTORE_PASSWORD --repo Chang-Yo/AppLocker --body "密钥库口令"
gh secret set KEY_ALIAS --repo Chang-Yo/AppLocker --body "upload"
gh secret set KEY_PASSWORD --repo Chang-Yo/AppLocker --body "密钥口令"
rm keystore.b64
```

验证：推送标签后，仓库的 Actions 页面里“检查”和“构建并发布 APK”依次变绿，Releases 页面出现 `AppLocker v1.0.1` 和 APK 附件。

## 应用内更新

安装包和版本信息放在 Cloudflare R2，通过 `https://applocker.changyo.me/download/` 对外访问（官网的下载链接用的也是这个路径）。“关于 → 检查更新”读的就是这里的 `latest.json`。

| 路径 | 内容 |
| --- | --- |
| `download/latest.json` | 最新版本号和更新说明，例如 `{"version": "1.0.1", "notes": "修复了一些问题"}` |
| `download/applocker-v1.0.1.apk` | 该版本的安装包。安装包统一命名为 `applocker-v<版本>.apk` |

安装包的地址不写在 `latest.json` 里，而是按上面的命名规则由 `version` 推出来，所以两者不会对不上。`notes` 可以不写。发布新版本时推送 `v*` 标签即可：GitHub Actions 会构建并上传按规则命名的 APK、创建 Release，再把文件和 `latest.json` 同步到 R2。

流程：确认条款后，打开应用及从后台回到前台时后台自动检查版本信息（关于页的“检查更新”也会手动检查）→ 服务器上的版本比本机新时，前台弹出提示框（手动检查时弹出更新面板）→ 点“下载更新” →（第一次要先允许 AppLocker“安装未知应用”，应用会直接打开系统设置页，回来后自动继续）→ 下载 → 下载完成后自动打开系统安装器，由用户确认后安装。点“以后再说”后同一版本 6 小时内不再自动提示。

- 只有服务器版本**比本机新**才提示更新；相同或更旧显示“已最新”。检查失败时，原因直接显示在这一行下面。
- Android 只允许**同一把密钥**签名的包覆盖安装：传到 R2 的包必须和用户手机上装的是同一把密钥签的，否则系统会拒绝安装，用户只能卸载重装（锁定记录会丢）。
- 安装新版本时系统会结束 AppLocker 的旧进程，锁定规则存在本机，不受影响。模拟器（API 37）上实测：应用在前台时自己更新，系统装完会把它重新打开，锁定接着生效；别的系统版本可能是安装器里显示“打开”按钮。普通模式下，从旧进程被结束到系统重新绑定无障碍服务之间有短暂的空档（深度模式的暂停由系统执行，不依赖 AppLocker 的进程，但没有在更新场景下单独实测）。

---

相关文档：[README](../README.md) · [使用说明](usage.md) · [工作原理](how-it-works.md) · [隐私与权限](privacy.md) · [开发指南](development.md)
