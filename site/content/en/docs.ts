// English documentation pages (deep mode, privacy).
export default {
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
};
