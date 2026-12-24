// 中文站点的公共字段，合并首页、文档页、页脚和 404 文案。
import docs from "./docs.ts";
import home from "./home.ts";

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
	home,
	docs,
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
