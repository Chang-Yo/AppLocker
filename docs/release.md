# 发布流程

## 签名

仓库不保存密钥。`flutter build apk --release` 的规则：

- 存在 `android/key.properties`：用它指定的密钥签名。Android 只允许同一把密钥覆盖安装，换密钥用户必须卸载重装。
- 不存在：退回 debug 签名，只适合自测。

本地配置（两个文件均被忽略）：

```bash
keytool -genkeypair -v -keystore android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

`android/key.properties`：

```properties
storePassword=密钥库口令
keyPassword=密钥口令
keyAlias=upload
storeFile=upload-keystore.jks
```

> **密钥必须备份；丢失后无法更新已安装的用户，泄露后别人可以冒充 AppLocker 发布“更新包”。不要把口令贴到任何地方。**

CI（`.github/workflows/android.yml`）需要 Secrets：`KEYSTORE_BASE64`、`KEYSTORE_PASSWORD`、`KEY_ALIAS`、`KEY_PASSWORD`、`SYNC_TOKEN`。`KEYSTORE_BASE64` 为空时自动退回 debug 签名并在 Release 说明里注明。

## 发布新版本

推送格式为 `v1.2.0` 的纯数字标签即可，CI 自动完成检查和发布：

```bash
git tag v1.1.0
git push origin v1.1.0
```

1. **检查**：`flutter analyze`、`flutter test`、Kotlin 单测（PR、`main` 推送和标签都会跑）。
2. **构建发布**：校验标签 → 用标签设置 `versionName`、用 run number 设置递增的 `versionCode` → 构建 release APK → 创建 GitHub Release（附件 `applocker-v<版本>.apk`）→ 调用 `POST https://applocker.changyo.me/api/sync` 同步到 R2。

验证 Actions 里检查与发布均成功，Releases 出现 `AppLocker v1.1.0`，且 `https://applocker.changyo.me/download/latest.json` 返回新版本。

## 应用内更新

下载目录由 Cloudflare R2 提供，官网和 App 都走 `https://applocker.changyo.me/download/`：

| 路径 | 内容 |
| --- | --- |
| `download/latest.json` | 版本号和更新说明，如 `{"version": "1.1.0", "notes": "..."}` |
| `download/applocker-v1.1.0.apk` | 对应安装包 |

安装包路径不写在 `latest.json` 里，由版本号按规则推导。确认条款后，打开应用和回前台自动检查；发现新版本在前台弹出提示框（手动检查弹出更新面板），只有服务器版本比本机新才提示。

- “以后再说”记录同版本 6 小时静默；首次更新需允许“安装未知应用”，下载完成后打开系统安装器由用户确认。
- 只有同一签名密钥的包才能覆盖安装；安装会结束旧进程，锁定规则保存在本机不受影响。
- 普通模式在旧进程结束到无障碍重连之间可能有短暂空档；深度模式的暂停由系统执行，不依赖 AppLocker 进程。

---

相关文档：[README](../README.md) · [使用说明](usage.md) · [工作原理](how-it-works.md) · [隐私与权限](privacy.md) · [开发指南](development.md)
