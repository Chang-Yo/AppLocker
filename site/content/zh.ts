// 中文内容。结构和 en.ts 一一对应；正文里可以直接写 HTML。
export default {
	code: "zh",
	htmlLang: "zh-CN",
	ogLocale: "zh_CN",
	prefix: "",
	name: "AppLocker",
	nav: {
		features: "功能",
		protection: "防护",
		faq: "常见问题",
		download: "下载",
		menu: "菜单",
		switchLabel: "English",
		switchTitle: "Switch to English",
		home: "AppLocker 首页",
	},
	downloadTemplate: "v{version} · {size} · 需要 Android 15 或更高版本",
	downloadFallback: "需要 Android 15 或更高版本",
	copy: { label: "复制", done: "已复制" },

	home: {
		title: "AppLocker：按时间锁住应用的 Android 应用锁",
		description:
			"为任意应用设置倒计时、时间段或每天重复的锁定。锁定期间应用无法打开，重启手机后依然有效。需要 Android 15 或更高版本。",
		hero: {
			h1: "AppLocker",
			sub: "给应用设一段锁定时间。选一个应用，设好时长，时间没到，它就打不开。",
			cta: "下载 APK",
			more: "了解防护方式",
			mock: {
				label: "此应用已锁定",
				remaining: "剩余时间",
				until: "锁定至 18:00",
				button: "返回桌面",
			},
		},
		modes: {
			id: "features",
			h2: "三种锁定方式",
			items: [
				{ icon: "timer", title: "倒计时", text: "从现在起锁定一段时间，到点自动解锁。", eg: "例如 45 分钟" },
				{ icon: "clock", title: "时间段", text: "指定开始和结束的时刻。", eg: "例如 14:30 到 16:30" },
				{ icon: "repeat", title: "每天重复", text: "每天固定时段锁定，可以选择星期几。", eg: "例如 22:00 到次日 07:00" },
			],
		},
		more: {
			h2: "更多功能",
			items: [
				{ icon: "grid", title: "所有应用都能锁", text: "包括系统应用。支持按名称或包名搜索。" },
				{ icon: "power", title: "重启后继续生效", text: "守护服务随开机恢复，划掉任务也不会停。" },
				{ icon: "refresh", title: "重装后继续生效", text: "锁定按包名保存，被锁应用卸载重装后依然被锁。" },
				{ icon: "unlock", title: "随时可以解除", text: "在 AppLocker 里解除锁定，或者等时间结束。" },
				{ icon: "split", title: "分屏也能锁", text: "多任务、分屏、画中画里的被锁应用同样会被盖住。" },
				{ icon: "device", title: "数据留在本机", text: "锁定规则只保存在你的手机上，不上传。" },
			],
		},
		protection: {
			id: "protection",
			h2: "按需要选择防护强度",
			lead: "默认只需要开启无障碍服务。想让它更难被绕过，可以再开两项。",
			tiers: [
				{ title: "标准", tag: "默认", text: "无障碍服务发现被锁应用后，在它上面盖一层界面。不需要电脑。" },
				{ title: "设备管理器", tag: "可选", text: "在系统设置里“强行停止”AppLocker 没有反应，卸载前系统会要求先停用它。" },
				{ title: "深度模式", tag: "可选", text: "由系统暂停被锁应用，它根本启动不了。需要在电脑上执行一条命令。" },
			],
			table: {
				head: ["", "标准", "设备管理器", "深度模式"],
				rows: [
					["拦截方式", "盖住被锁应用", "盖住被锁应用", "系统暂停应用"],
					["强行停止 AppLocker", "有效", "无效", "无效"],
					["直接卸载 AppLocker", "可以", "先停用设备管理器", "系统拒绝"],
					["需要电脑", "不需要", "不需要", "需要"],
				],
			},
			link: "开启深度模式",
			linkPath: "deep-mode/",
		},
		privacy: {
			h2: "不上传你的数据",
			text: "锁定规则只保存在本机。AppLocker 只在你点“检查更新”时联网，并且不发送任何数据。",
			link: "隐私说明",
			linkPath: "privacy/",
		},
		install: {
			id: "install",
			h2: "开始使用",
			steps: [
				{ title: "下载并安装", text: "下载 APK。系统询问时，允许当前浏览器安装应用。" },
				{ title: "确认使用须知", text: "首次打开时阅读风险说明，勾选后继续。" },
				{ title: "开启无障碍服务", text: "按引导页的按钮，在系统设置里打开 AppLocker。" },
				{ title: "选择应用，设置时间", text: "点开列表里的应用，选一种锁定方式，确认即可。" },
			],
			req: "需要 Android 15（API 35）或更高版本。",
		},
		faq: {
			id: "faq",
			h2: "常见问题",
			items: [
				{
					q: "为什么需要无障碍服务？",
					a: "Android 不允许普通应用直接阻止别的应用启动。AppLocker 用无障碍服务识别屏幕上的窗口属于哪个应用，然后盖住被锁的那个。它只读取窗口属于哪个应用和窗口位置，不读取窗口里的文字和控件。",
				},
				{
					q: "锁定期间可以解除吗？",
					a: "可以。在 AppLocker 里解除锁定即可。AppLocker 本身不会被锁。",
				},
				{
					q: "手机重启后锁定还有效吗？",
					a: "有效。守护服务会在开机后自动恢复，通知栏里的“AppLocker 守护中”消失就表示守护已经停止。",
				},
				{
					q: "锁错了急用的应用怎么办？",
					a: "在系统设置的“无障碍”里关闭 AppLocker，所有拦截会立刻停止。系统应用也能被锁，建议不要锁紧急情况下要用的应用。",
				},
				{
					q: "怎么卸载 AppLocker？",
					a: "直接卸载即可。如果激活过设备管理器，先在系统设置里停用它；如果开启过深度模式，先在 AppLocker 里退出，或按<a href=\"%PREFIX%/deep-mode/\">深度模式说明</a>用电脑退出。",
				},
				{
					q: "安装包是怎么更新的？",
					a: "在 AppLocker 的关于页点“检查更新”。有新版本时，应用会下载安装包，最后由系统安装器让你确认。",
				},
			],
		},
		final: { h2: "现在就试试", cta: "下载 APK" },
	},

	docs: {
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
	},

	footer: {
		copyright: "© 2026 ChangYo",
		theme: "深色模式",
		links: [
			{ label: "深度模式", path: "deep-mode/" },
			{ label: "隐私说明", path: "privacy/" },
			{ label: "GitHub", href: "https://github.com/Chang-Yo/AppLocker" },
			{ label: "赞助", href: "https://afdian.com/a/ChangYo/plan" },
		],
	},

	notFound: {
		title: "页面不存在 – AppLocker",
		h1: "找不到这个页面",
		text: "链接可能已经变了。",
		home: "回到首页",
	},
};
