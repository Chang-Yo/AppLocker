// English home page content. Mirrors zh/home.ts; body text may contain HTML.
export default {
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
			{ icon: "lock", title: "No unlock after locking", text: "Once confirmed, a lock can’t be removed or changed. Wait for it to expire, or uninstall AppLocker." },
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
				a: "No. Once confirmed, a lock can’t be removed or changed: a countdown or time range ends on its own, and a daily lock never expires. To end a lock early, the only way is to uninstall AppLocker. AppLocker itself is never locked.",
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
	scene: {
		label: "Scroll demo: distracting apps stream in, then a padlock rises and snaps shut",
		a: "The apps that pull you in. One after another.",
		b: "Lock them. And it goes quiet.",
	},
};
