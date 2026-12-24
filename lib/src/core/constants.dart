/// 应用级常量。（版本号不写死在这里：关于页和检查更新用的都是系统里实际安装的版本。）
const String appName = 'AppLocker';

/// 应用自己的包名（权限引导页顶部显示应用图标用）。
const String appPackageName = 'com.changyo.app_locker';

/// 检查更新用的版本信息文件，和安装包放在同一个目录；格式见 docs/release.md“应用内更新”。
const String latestVersionUrl =
    'https://applocker.changyo.me/download/latest.json';

/// 反馈接口（/api/feedback、/api/feedback/status）所在的站点。
/// 本地联调可以用 --dart-define=APP_LOCKER_FEEDBACK_BASE_URL=http://127.0.0.1:8793 覆盖。
const String feedbackBaseUrl = String.fromEnvironment(
  'APP_LOCKER_FEEDBACK_BASE_URL',
  defaultValue: 'https://applocker.changyo.me',
);

/// 项目主页（关于页里的“GitHub 项目”会打开它）。
const String projectUrl = 'https://github.com/Chang-Yo/AppLocker';

/// 赞助作者（爱发电）。
const String sponsorUrl = 'https://afdian.com/a/ChangYo/plan';
