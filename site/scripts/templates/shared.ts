// 模板共用：类型、转义和路径小工具、图标与标志。
import en from "../../content/en/index.ts";
import zh from "../../content/zh/index.ts";

export type Lang = typeof zh;
export type Assets = {
	css: string;
	js: string;
	langJs: string;
	themeJs: string;
	canvasJs: string;
	lock3dJs: string;
};
export type Doc = {
	path: string;
	title: string;
	description: string;
	h1: string;
	lead?: string;
	updated?: string;
	blocks: { h2: string; html: string }[];
};

export const ORIGIN = "https://applocker.changyo.me";

export const esc = (s: string): string =>
	String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
export const fill = (html: string, lang: Lang): string => html.replaceAll("%PREFIX%", lang.prefix);
export const pagePath = (lang: Lang, path = ""): string => `${lang.prefix}/${path}`;
export const pageUrl = (lang: Lang, path = ""): string => ORIGIN + pagePath(lang, path);
export const other = (lang: Lang): Lang => (lang === zh ? en : zh);

export const ICONS = {
	timer: '<circle cx="12" cy="13" r="8"/><path d="M12 9v4l2.5 2.5M9.5 2.5h5"/>',
	clock: '<rect x="3" y="4.5" width="18" height="16" rx="3"/><path d="M3 9.5h18M8 2.5v4M16 2.5v4M12 12.5v3l2 1.5"/>',
	repeat: '<path d="M4 12a8 8 0 0 1 14-5.3l2 2M20 12a8 8 0 0 1-14 5.3l-2-2M20 4v5h-5M4 20v-5h5"/>',
	grid: '<rect x="4" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.5"/>',
	power: '<path d="M12 3v8M6.3 6.8a8 8 0 1 0 11.4 0"/>',
	refresh: '<path d="M20 11a8 8 0 0 0-14.3-4M4 4v4h4M4 13a8 8 0 0 0 14.3 4M20 20v-4h-4"/>',
	unlock: '<rect x="4.5" y="10.5" width="15" height="10" rx="2.5"/><path d="M8 10.5V8a4 4 0 0 1 7.6-1.7"/>',
	lock: '<rect x="4.5" y="10.5" width="15" height="10" rx="2.5"/><path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/>',
	shield: '<path d="M12 3l7 3v5.5c0 4.3-2.8 7.4-7 9.5-4.2-2.1-7-5.2-7-9.5V6z"/><path d="M9 12l2 2 4-4"/>',
	split: '<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><path d="M12 4.5v15M3.5 12h8.5"/>',
	device: '<rect x="7" y="2.5" width="10" height="19" rx="2.5"/><path d="M11 18.5h2"/>',
	download: '<path d="M12 4v11M7.5 11l4.5 4.5 4.5-4.5M5 20h14"/>',
} as const;
export type IconName = keyof typeof ICONS;
export const icon = (name: string): string =>
	`<svg class="icon" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[name as IconName]}</svg>`;

// 标志：来自 branding/applocker-mark.svg。
export const MARK = `<svg class="mark" viewBox="22 19 64 70" width="32" height="35" aria-hidden="true"><path d="M40 51V43A14 14 0 0 1 68 43V51H60.25V43A6.25 6.25 0 0 0 47.75 43V51Z" fill="#1967D2"/><path d="M32 51V71A8 8 0 0 0 40 79H68A8 8 0 0 0 76 71V51A8 8 0 0 0 68 43H40A8 8 0 0 0 32 51Z" fill="#4285F4"/><path d="M46.8 51L61.2 51Q63 51 61.993 52.492L56.865 60.088Q56.25 61 56.865 61.912L61.993 69.508Q63 71 61.2 71L46.8 71Q45 71 46.007 69.508L51.135 61.912Q51.75 61 51.135 60.088L46.007 52.492Q45 51 46.8 51Z" fill="#FBBC04"/></svg>`;
