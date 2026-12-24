# AppLocker 官网（site/）

Cloudflare Worker 托管的官网、APK 下载和应用内更新的版本信息。

## 目录

- `content/zh/`、`content/en/` —— 中英文文案：`home.ts` 首页、`docs.ts` 文档页、`index.ts` 公共字段（导航、页脚、404）
- `static/css/` —— 样式按层拆开：`base.css` 变量与基础、`layout.css` 布局、`components.css` 组件、`motion.css` 动效、`responsive.css` 响应式；构建时按这个顺序拼成一个 `style.css`
- `static/js/` —— 浏览器脚本（`main.js`、`lang.js`、`theme.js`、`canvas.js` 表盘/波纹与滚动叙事区图标动画、`lock3d.js` 滚动叙事区的 3D 挂锁）
- `static/img/` —— 图标和分享图
- `scripts/build.ts` —— 生成 `public/`：把文案套进模板、拼接样式、给资源名加哈希；dev / deploy 前自动运行
- `scripts/app-icons.ts` —— 滚动叙事区飞入的应用图标数据（来自 `simple-icons`）
- `scripts/templates/` —— 页面模板：`layout.ts` 骨架/顶栏/页脚、`home.ts` 首页、`docs.ts` 文档与 404、`shared.ts` 类型与工具
- `scripts/dev.ps1` —— 本地开发服务器的启停脚本（需要 PowerShell 7 / `pwsh`）
- `scripts/mock-github.test.mjs` —— 本地模拟 GitHub API，测试 `/api/sync` 用
- `src/worker.ts` —— Worker：`/download/*` 从 R2 读文件，`/api/sync` 把 GitHub Release 同步到 R2
- `wrangler.jsonc` —— Worker 配置（路由、R2 绑定、静态资源、定时任务）

`public/` 是生成产物，不提交。

## 本地开发

需要 Node 24+ 和 PowerShell 7（`pwsh`）。

```powershell
pwsh -File site/scripts/dev.ps1 start    # 启动，默认 http://127.0.0.1:8787
pwsh -File site/scripts/dev.ps1 status   # 看状态
pwsh -File site/scripts/dev.ps1 stop     # 停止
```

常用参数：

- `-Port 8793` —— 换端口（默认 8787 被占用时会拒绝启动并提示占用者）
- `-Fresh` —— 启动前清空本地 R2 数据（`.wrangler/state-dev`）
- `-Var KEY:VALUE,KEY2:VALUE2` —— 追加 Worker 变量

检查：

```powershell
cd site
npm run typecheck    # tsc --noEmit，检查 src/worker.ts 和 scripts/、content/ 的 TS
npm run check        # wrangler 构建 + 打包预演，不部署
node scripts/build.ts    # 只生成 public/
```

本地测试同步接口（`/api/sync`）：

```powershell
# 终端 A：模拟 GitHub API（固定 127.0.0.1:8799，仓库名用 x/y）
node site/scripts/mock-github.test.mjs

# 终端 B：启动 dev，把 GitHub API 指到 mock，本地 SYNC_TOKEN 见 site/.dev.vars
pwsh -File site/scripts/dev.ps1 start -Port 8793 -Fresh -Var GITHUB_API:http://127.0.0.1:8799,GITHUB_REPO:x/y
curl -X POST http://127.0.0.1:8793/api/sync -H "Authorization: Bearer local-test-token" -H "Content-Type: application/json" --data '{}'
```

`.dev.vars` 只用于本地，已在 `.gitignore` 里（内容：`SYNC_TOKEN=local-test-token`）。

## 部署

推送到 `main` 且改动在 `site/` 下时，`.github/workflows/site.yml` 自动执行：
`npm ci` → `npm run typecheck` → `wrangler deploy`。

需要的仓库 Secret：`CLOUDFLARE_API_TOKEN`

- 权限：Account → Workers Scripts → Edit，外加 User → User → Read（wrangler 校验账号用）
- 账号 ID 已写在 `wrangler.jsonc`，不需要额外 Secret

手动部署（需要本机 wrangler 已登录）：`cd site && npm run deploy`。

## 发布流程与应用内更新

1. 给 `main` 打标签（如 `v1.2.0`）并推送。
2. `.github/workflows/android.yml` 的 release 任务构建 APK，上传 Release 附件 `applocker-v1.2.0.apk`。
3. 同一任务接着调用 `POST https://applocker.changyo.me/api/sync`，带上本次工作流的临时
   GitHub token，Worker 从中读取 Release 并写入 R2：
   - `download/applocker-v1.2.0.apk` —— 每个版本一个文件，内容不变
   - `download/latest.json` —— 版本清单，应用内更新读它
4. 下载地址：
   - `GET /download/latest.json`
   - `GET /download/applocker-latest.apk` → 302 跳到最新版
   - `GET /download/applocker-v<版本>.apk`

Secrets / 变量：

- `SYNC_TOKEN` —— CI 调 `/api/sync` 的口令，**Workers secret 与 GitHub 仓库 secret 保持一致**
  （`cd site && npx wrangler secret put SYNC_TOKEN` 与 `gh secret set SYNC_TOKEN`）
- `GITHUB_TOKEN`（可选）—— 仓库是私有的，Worker 的定时兜底同步（每 6 小时）需要它才能读
  Release；只读 Contents 的 fine-grained PAT 即可。日常发布由 CI 带临时 token 同步，不依赖它。
