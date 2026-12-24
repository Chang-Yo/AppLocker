// 页面骨架：<head> 元信息、顶栏、页脚。
import { type Assets, type Lang, esc, MARK, ORIGIN, other, pagePath, pageUrl } from "./shared.ts";

export type LayoutOptions = {
	lang: Lang;
	key: string;
	path: string;
	title: string;
	description: string;
	body: string;
	jsonLd?: Record<string, unknown>;
	assets: Assets;
	noindex?: boolean;
	alternates?: boolean;
};

export function layout(opts: LayoutOptions): string {
	const { lang, key, path, title, description, body, jsonLd, assets, noindex = false, alternates = true } = opts;
	const alt = other(lang);
	const url = pageUrl(lang, path);
	const zhUrl = pageUrl(lang.code === "zh" ? lang : alt, path);
	const enUrl = pageUrl(lang.code === "zh" ? alt : lang, path);
	const links = alternates
		? [
				`<link rel="alternate" hreflang="zh-CN" href="${zhUrl}">`,
				`<link rel="alternate" hreflang="en" href="${enUrl}">`,
				`<link rel="alternate" hreflang="x-default" href="${zhUrl}">`,
			].join("\n")
		: "";
	const autoLang = key === "home" && lang.code === "zh" ? `<script src="${assets.langJs}"></script>` : "";
	return `<!doctype html>
<html lang="${lang.htmlLang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<meta name="description" content="${esc(description)}">
${noindex ? '<meta name="robots" content="noindex">' : `<link rel="canonical" href="${url}">`}
${links}
<meta name="theme-color" content="#ffffff" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#202124" media="(prefers-color-scheme: dark)">
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<link rel="icon" href="/icon-192.png" type="image/png" sizes="192x192">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<meta property="og:type" content="website">
<meta property="og:site_name" content="AppLocker">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(description)}">
<meta property="og:url" content="${url}">
<meta property="og:locale" content="${lang.ogLocale}">
<meta property="og:locale:alternate" content="${alt.ogLocale}">
<meta property="og:image" content="${ORIGIN}/og.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="${esc(title)}">
<meta name="twitter:description" content="${esc(description)}">
<meta name="twitter:image" content="${ORIGIN}/og.png">
<script src="${assets.themeJs}"></script>
<link rel="stylesheet" href="${assets.css}">
${autoLang}
${jsonLd ? `<script type="application/ld+json">${JSON.stringify(jsonLd)}</script>` : ""}
</head>
<body>
${header(lang, path)}
<main id="main">
${body}
</main>
${footer(lang)}
<script src="${assets.js}" defer></script>
<script src="${assets.canvasJs}" defer></script>
${key === "home" ? `<script type="module" src="${assets.lock3dJs}"></script>` : ""}
</body>
</html>
`;
}

function header(lang: Lang, path: string): string {
	const home = pagePath(lang);
	const alt = other(lang);
	const t = lang.nav;
	return `<header class="site-header">
<div class="container header-inner">
<a class="brand" href="${home}" aria-label="${esc(t.home)}">${MARK}<span>AppLocker</span></a>
<nav class="nav" aria-label="${esc(t.menu)}">
<a href="${home}#features">${t.features}</a>
<a href="${home}#protection">${t.protection}</a>
<a href="${home}#faq">${t.faq}</a>
</nav>
<div class="header-actions">
<a class="lang-switch" href="${pagePath(alt, path)}" hreflang="${alt.htmlLang}" lang="${alt.htmlLang}" title="${esc(t.switchTitle)}" data-lang="${alt.code}">${t.switchLabel}</a>
<a class="btn btn-primary btn-small" href="/download/applocker-latest.apk" data-download>${t.download}</a>
</div>
</div>
</header>`;
}

function footer(lang: Lang): string {
	const f = lang.footer;
	const links = (f.links as { label: string; path?: string; href?: string }[])
		.map((l) => {
			const href = l.path ? pagePath(lang, l.path) : l.href;
			const ext = l.href ? ' rel="noopener" target="_blank"' : "";
			return `<a href="${href}"${ext}>${l.label}</a>`;
		})
		.join("\n");
	return `<footer class="site-footer">
<div class="container footer-inner">
<p>${f.copyright}</p>
<div class="footer-actions">
<nav class="footer-links">
${links}
</nav>
<button class="theme-toggle" type="button" role="switch" aria-checked="false" data-theme-toggle><span class="theme-toggle-track" aria-hidden="true"><span class="theme-toggle-thumb"></span></span><span>${f.theme}</span></button>
</div>
</div>
</footer>`;
}
