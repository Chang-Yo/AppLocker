// Common fields for the English site, combining home, docs, footer and 404 copy.
import docs from "./docs.ts";
import home from "./home.ts";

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
	home,
	docs,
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
