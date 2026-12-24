// English content. Mirrors zh.ts; body text may contain HTML.
export default {
	code: "en",
	htmlLang: "en",
	ogLocale: "en_US",
	prefix: "/en",
	name: "AppLocker",
	nav: {
		features: "Features",
		protection: "Protection",
		faq: "FAQ",
		download: "Download",
		menu: "Menu",
		switchLabel: "中文",
		switchTitle: "切换到中文",
		home: "AppLocker home",
	},
	downloadTemplate: "v{version} · {size} · Requires Android 15 or later",
	downloadFallback: "Requires Android 15 or later",
	copy: { label: "Copy", done: "Copied" },

	home: {
		title: "AppLocker – Lock any Android app for a set time",
		description:
			"Lock any app with a countdown, a time range, or a daily schedule. The app can’t be opened while locked, even after a restart. Requires Android 15 or later.",
		hero: {
			h1: "AppLocker",
			sub: "Lock an app for a set time. Pick one and choose how long; until the time is up, it won’t open.",
			cta: "Download APK",
			more: "How protection works",
			mock: {
				label: "This app is locked",
				remaining: "Time left",
				until: "Locked until 18:00",
				button: "Go home",
			},
		},
		modes: {
			id: "features",
			h2: "Three ways to lock",
			items: [
				{ icon: "timer", title: "Countdown", text: "Lock for a length of time starting now. It unlocks by itself.", eg: "For example, 45 minutes" },
				{ icon: "clock", title: "Time range", text: "Choose when the lock starts and ends.", eg: "For example, 14:30 to 16:30" },
				{ icon: "repeat", title: "Daily", text: "Lock the same hours every day, on the days you choose.", eg: "For example, 22:00 to 07:00 the next day" },
			],
		},
		more: {
			h2: "More features",
			items: [
				{ icon: "grid", title: "Lock any app", text: "System apps included. Search by name or package." },
				{ icon: "power", title: "Survives a restart", text: "The guard service resumes at boot and keeps running after you swipe it away." },
				{ icon: "refresh", title: "Survives a reinstall", text: "Locks are saved by package name, so a reinstalled app is still locked." },
				{ icon: "unlock", title: "Unlock any time", text: "Unlock from inside AppLocker, or wait for the time to end." },
				{ icon: "split", title: "Works in split screen", text: "Locked apps are covered in recents, split screen, and picture-in-picture." },
				{ icon: "device", title: "Your data stays on your phone", text: "Lock rules are stored on the device and never uploaded." },
			],
		},
		protection: {
			id: "protection",
			h2: "Choose how strong the lock is",
			lead: "The accessibility service is all you need by default. Turn on two more options to make the lock harder to get around.",
			tiers: [
				{ title: "Standard", tag: "Default", text: "The accessibility service spots a locked app and covers it. No computer needed." },
				{ title: "Device admin", tag: "Optional", text: "Force stop does nothing to AppLocker in system settings, and uninstalling requires turning it off first." },
				{ title: "Deep mode", tag: "Optional", text: "The system suspends locked apps, so they can’t start at all. Needs one command on a computer." },
			],
			table: {
				head: ["", "Standard", "Device admin", "Deep mode"],
				rows: [
					["How apps are blocked", "Covered by AppLocker", "Covered by AppLocker", "Suspended by the system"],
					["Force-stop AppLocker", "Works", "Does nothing", "Does nothing"],
					["Uninstall AppLocker", "Allowed", "Turn off device admin first", "Refused by the system"],
					["Computer needed", "No", "No", "Yes"],
				],
			},
			link: "Set up deep mode",
			linkPath: "deep-mode/",
		},
		privacy: {
			h2: "Your data isn’t uploaded",
			text: "Lock rules stay on the device. AppLocker connects to the internet only when you tap Check for updates, and sends no data.",
			link: "Privacy",
			linkPath: "privacy/",
		},
		install: {
			id: "install",
			h2: "Get started",
			steps: [
				{ title: "Download and install", text: "Download the APK. When asked, allow your browser to install apps." },
				{ title: "Read the notice", text: "On first launch, read the risk notice and tick the box to continue." },
				{ title: "Turn on the accessibility service", text: "Follow the button on the setup screen and switch on AppLocker in system settings." },
				{ title: "Pick an app and a time", text: "Tap an app in the list, choose a lock type, and confirm." },
			],
			req: "Requires Android 15 (API 35) or later.",
		},
		faq: {
			id: "faq",
			h2: "FAQ",
			items: [
				{
					q: "Why does AppLocker need the accessibility service?",
					a: "Android doesn’t let an ordinary app stop another app from launching. AppLocker uses the accessibility service to see which app owns each window on screen, then covers the locked one. It only reads which app a window belongs to and where it is, not the text or controls inside.",
				},
				{
					q: "Can I unlock during a lock?",
					a: "Yes. Unlock from inside AppLocker. AppLocker itself is never locked.",
				},
				{
					q: "Does the lock survive a restart?",
					a: "Yes. The guard service resumes at boot. If the AppLocker guard notification disappears, the guard has stopped.",
				},
				{
					q: "What if I lock an app I need urgently?",
					a: "Turn off AppLocker in system settings under Accessibility, and all blocking stops at once. System apps can be locked too, so avoid locking anything you may need in an emergency.",
				},
				{
					q: "How do I uninstall AppLocker?",
					a: "Just uninstall it. If you activated device admin, turn it off in system settings first. If you turned on deep mode, leave it in AppLocker, or follow the <a href=\"%PREFIX%/deep-mode/\">deep mode guide</a> to leave it from a computer.",
				},
				{
					q: "How does the app update?",
					a: "Tap Check for updates on the About screen. If there’s a new version, the app downloads the package and Android’s installer asks you to confirm.",
				},
			],
		},
		final: { h2: "Give it a try", cta: "Download APK" },
	},

	docs: {
		deep: {
			path: "deep-mode/",
			title: "Set up deep mode – AppLocker",
			description: "Make AppLocker the device owner with one adb command so the system enforces locks. Covers setup and how to leave.",
			h1: "Set up deep mode",
			lead: "In deep mode, the system suspends locked apps during a lock, and tapping one shows a message that it’s blocked by your work policy. The suspension holds even if AppLocker is force-stopped or the phone restarts.",
			blocks: [
				{
					h2: "Before you start",
					html: `<ul>
<li>The phone has no other device owner and no signed-in accounts. If the system says an account exists, remove it first.</li>
<li><code>adb</code> is installed on your computer, and the phone has USB debugging on and is connected.</li>
<li>If you aren’t sure, don’t turn it on. Deep mode can only be turned off from AppLocker or a computer.</li>
</ul>`,
				},
				{
					h2: "Turn on",
					html: `<ol>
<li>Run this command on your computer.</li>
</ol>
<pre><code>adb shell dpm set-device-owner com.changyo.app_locker/.blocker.LockAdminReceiver</code></pre>
<ol start="2">
<li>Back in AppLocker, open the Hardening screen and tap Check again.</li>
</ol>`,
				},
				{
					h2: "What you’ll see",
					html: `<p>A “managed” icon appears in the status bar, and Quick Settings shows “This device belongs to your organization”. Android shows this for every device owner.</p>
<p>AppLocker only uses the ability to suspend apps. It doesn’t lock the screen, erase data, or read your location. These notices go away when you leave deep mode.</p>`,
				},
				{
					h2: "Turn off",
					html: `<p>In AppLocker, open the Hardening screen and tap Leave deep mode.</p>
<p>If AppLocker won’t open, suspended apps stay suspended. Run this on your computer:</p>
<pre><code>adb shell am broadcast -a com.changyo.app_locker.LEAVE_DEEP_MODE -n com.changyo.app_locker/.blocker.LeaveDeepModeReceiver</code></pre>
<p>This only works from <code>adb shell</code>. No other app can use it to leave deep mode.</p>`,
				},
				{
					h2: "Known limits",
					html: `<ul>
<li>While the phone sleeps, a lock may start or end late. It catches up as soon as you turn on or unlock the screen, so the state is correct when you open an app.</li>
<li>If you have no computer and AppLocker won’t open, you’ll have to wait until AppLocker works again.</li>
</ul>`,
				},
			],
		},
		privacy: {
			path: "privacy/",
			title: "Privacy – AppLocker",
			description: "What AppLocker stores, what it reads, when it goes online, and what the website collects.",
			h1: "Privacy",
			updated: "Updated December 24, 2026",
			blocks: [
				{
					h2: "What stays on your phone",
					html: `<p>Lock rules (the package names of locked apps and the lock times) and your acknowledgement of the notice are stored on the device only. Uninstalling AppLocker removes them. If system backup is on, they may be restored after a reinstall.</p>`,
				},
				{
					h2: "What it reads",
					html: `<ul>
<li>The list of installed apps, so you can choose which to lock.</li>
<li>The accessibility service only identifies which app a window on screen belongs to and where the window is. It doesn’t read the text or controls inside.</li>
</ul>`,
				},
				{
					h2: "Network use",
					html: `<p>AppLocker goes online only after you tap Check for updates. It reads the version information on applocker.changyo.me, and downloads the package if there’s a new version and you confirm. No data is uploaded.</p>`,
				},
				{
					h2: "This website",
					html: `<p>The website and downloads are hosted on Cloudflare, which keeps ordinary access logs with the IP address, time, and requested path. The site uses no cookies and no third-party analytics. Your language choice is stored only in your browser’s local storage.</p>`,
				},
			],
		},
	},

	footer: {
		copyright: "© 2026 ChangYo",
		theme: "Dark mode",
		links: [
			{ label: "Deep mode", path: "deep-mode/" },
			{ label: "Privacy", path: "privacy/" },
			{ label: "GitHub", href: "https://github.com/Chang-Yo/AppLocker" },
			{ label: "Sponsor", href: "https://afdian.com/a/ChangYo/plan" },
		],
	},

	notFound: {
		title: "Page not found – AppLocker",
		h1: "This page doesn’t exist",
		text: "The link may have changed.",
		home: "Back to home",
	},
};
