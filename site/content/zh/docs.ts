// 中文文档页内容（深度模式、隐私说明）。
export default {
	deep: {
		path: "deep-mode/",
		title: "开启深度模式 – AppLocker",
		description: "用电脑上的一条 adb 命令让 AppLocker 成为设备所有者，锁定由系统直接执行。包含开启和退出方法。",
		h1: "开启深度模式",
		lead: "深度模式下，锁定时段内的被锁应用由系统暂停，点图标时系统提示“被工作政策阻止”。AppLocker 被强行停止或重启后，暂停状态不变。",
		blocks: [
			{
				h2: "开始之前",
				html: `<ul>
<li>手机上没有其他设备所有者，也没有已登录的账号。系统提示已有账号时，先移除账号。</li>
<li>电脑已安装 <code>adb</code>，手机已开启 USB 调试并连上电脑。</li>
<li>拿不准就不要开。深度模式只能通过 AppLocker 或电脑退出。</li>
</ul>`,
			},
			{
				h2: "开启",
				html: `<ol>
<li>在电脑上执行下面这条命令。</li>
</ol>
<pre><code>adb shell dpm set-device-owner com.changyo.app_locker/.blocker.LockAdminReceiver</code></pre>
<ol start="2">
<li>回到 AppLocker，进入“加固”页，点“重新检测”。</li>
</ol>`,
			},
			{
				h2: "开启后你会看到",
				html: `<p>状态栏出现“受管理”图标，快捷设置底部显示“此设备属于您的组织”。这是 Android 对设备所有者的固定提示。</p>
<p>AppLocker 只使用“暂停应用”这一项能力，不锁屏、不清除数据、不读取位置。退出深度模式后，这些提示一并消失。</p>`,
			},
			{
				h2: "退出",
				html: `<p>在 AppLocker 里进入“加固”页，点“退出深度模式”。</p>
<p>如果 AppLocker 打不开，被暂停的应用会一直暂停。这时在电脑上执行：</p>
<pre><code>adb shell am broadcast -a com.changyo.app_locker.LEAVE_DEEP_MODE -n com.changyo.app_locker/.blocker.LeaveDeepModeReceiver</code></pre>
<p>这条命令只对 <code>adb shell</code> 有效，其他应用无法用它解除深度模式。</p>`,
			},
			{
				h2: "已知限制",
				html: `<ul>
<li>手机休眠期间，锁定的开始和结束可能推迟。亮屏和解锁时会立刻补一次，所以醒来后再打开应用，状态是正确的。</li>
<li>手边没有电脑，又打不开 AppLocker 时，只能等 AppLocker 恢复可用。</li>
</ul>`,
			},
		],
	},
	privacy: {
		path: "privacy/",
		title: "隐私说明 – AppLocker",
		description: "AppLocker 保存什么、读取什么、什么时候联网，以及官网收集什么。",
		h1: "隐私说明",
		updated: "更新于 2026 年 12 月 24 日",
		blocks: [
			{
				h2: "保存在手机上的内容",
				html: `<p>锁定规则（被锁应用的包名、锁定时间）和你对使用须知的确认状态，只保存在本机。卸载 AppLocker 会清除它们。系统自动备份开着时，重装后可能被恢复。</p>`,
			},
			{
				h2: "读取的内容",
				html: `<ul>
<li>已安装的应用列表，用来让你选择要锁的应用。</li>
<li>无障碍服务只识别屏幕上的窗口属于哪个应用和窗口的位置，不读取窗口里的文字和控件。</li>
</ul>`,
			},
			{
				h2: "联网",
				html: `<p>AppLocker 只在你点“检查更新”之后联网：读取 applocker.changyo.me 上的版本信息，有新版本且你确认后下载安装包。这个过程不上传任何数据。</p>`,
			},
			{
				h2: "官网",
				html: `<p>官网和下载由 Cloudflare 托管，会产生常规的访问日志，包含 IP 地址、时间和请求的路径。官网不使用 Cookie，不使用第三方统计。语言选择只保存在你浏览器的本地存储里。</p>`,
			},
		],
	},
};
