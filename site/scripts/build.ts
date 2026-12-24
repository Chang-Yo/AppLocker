// 生成 public/：把 content/ 里的中英文内容套进模板，输出静态页面、站点地图和响应头。
// wrangler.jsonc 的 build.command 会在 dev / deploy 前自动运行它。
import { createHash } from "node:crypto";
import { cp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import en from "../content/en.ts";
import zh from "../content/zh.ts";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const out = join(root, "public");
const ORIGIN = "https://applocker.changyo.me";

type Lang = typeof zh;
type Assets = { css: string; js: string; langJs: string; themeJs: string };
type Doc = {
	path: string;
	title: string;
	description: string;
	h1: string;
	lead?: string;
	updated?: string;
	blocks: { h2: string; html: string }[];
};

const LANGS: Lang[] = [zh, en];

// ---------------------------------------------------------------------------
// 小工具

const esc = (s: string): string =>
	String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const fill = (html: string, lang: Lang): string => html.replaceAll("%PREFIX%", lang.prefix);
const pagePath = (lang: Lang, path = ""): string => `${lang.prefix}/${path}`;
const pageUrl = (lang: Lang, path = ""): string => ORIGIN + pagePath(lang, path);
const other = (lang: Lang): Lang => (lang === zh ? en : zh);

const ICONS = {
	timer: '<circle cx="12" cy="13" r="8"/><path d="M12 9v4l2.5 2.5M9.5 2.5h5"/>',
	clock: '<rect x="3" y="4.5" width="18" height="16" rx="3"/><path d="M3 9.5h18M8 2.5v4M16 2.5v4M12 12.5v3l2 1.5"/>',
	repeat: '<path d="M4 12a8 8 0 0 1 14-5.3l2 2M20 12a8 8 0 0 1-14 5.3l-2-2M20 4v5h-5M4 20v-5h5"/>',
	grid: '<rect x="4" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.5"/>',
	power: '<path d="M12 3v8M6.3 6.8a8 8 0 1 0 11.4 0"/>',
	refresh: '<path d="M20 11a8 8 0 0 0-14.3-4M4 4v4h4M4 13a8 8 0 0 0 14.3 4M20 20v-4h-4"/>',
	unlock: '<rect x="4.5" y="10.5" width="15" height="10" rx="2.5"/><path d="M8 10.5V8a4 4 0 0 1 7.6-1.7"/>',
	split: '<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><path d="M12 4.5v15M3.5 12h8.5"/>',
	device: '<rect x="7" y="2.5" width="10" height="19" rx="2.5"/><path d="M11 18.5h2"/>',
	download: '<path d="M12 4v11M7.5 11l4.5 4.5 4.5-4.5M5 20h14"/>',
} as const;
type IconName = keyof typeof ICONS;
const icon = (name: string): string =>
	`<svg class="icon" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[name as IconName]}</svg>`;

// 标志：来自 branding/applocker-mark.svg。
const MARK = `<svg class="mark" viewBox="22 19 64 70" width="32" height="35" aria-hidden="true"><path d="M40 51V43A14 14 0 0 1 68 43V51H60.25V43A6.25 6.25 0 0 0 47.75 43V51Z" fill="#1967D2"/><path d="M32 51V71A8 8 0 0 0 40 79H68A8 8 0 0 0 76 71V51A8 8 0 0 0 68 43H40A8 8 0 0 0 32 51Z" fill="#4285F4"/><path d="M46.8 51L61.2 51Q63 51 61.993 52.492L56.865 60.088Q56.25 61 56.865 61.912L61.993 69.508Q63 71 61.2 71L46.8 71Q45 71 46.007 69.508L51.135 61.912Q51.75 61 51.135 60.088L46.007 52.492Q45 51 46.8 51Z" fill="#FBBC04"/></svg>`;

// ---------------------------------------------------------------------------
// 页面骨架

type LayoutOptions = {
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

function layout(opts: LayoutOptions): string {
	const { lang, key, path, title, description, body, jsonLd, assets, noindex = false, alternates = true } = opts;
	const alt = other(lang);
	const url = pageUrl(lang, path);
	const links = alternates
		? [
				`<link rel="alternate" hreflang="zh-CN" href="${pageUrl(zh, path)}">`,
				`<link rel="alternate" hreflang="en" href="${pageUrl(en, path)}">`,
				`<link rel="alternate" hreflang="x-default" href="${pageUrl(zh, path)}">`,
			].join("\n")
		: "";
	const autoLang = key === "home" && lang === zh ? `<script src="${assets.langJs}"></script>` : "";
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

// ---------------------------------------------------------------------------
// 首页

function homePage(lang: Lang, assets: Assets): string {
	const h = lang.home;
	const mock = h.hero.mock;

	const cards = (items: { icon: string; title: string; text: string; eg?: string }[], withExample: boolean): string =>
		items
			.map(
				(c) => `<li class="card">
<span class="icon-wrap">${icon(c.icon)}</span>
<h3>${c.title}</h3>
<p>${c.text}</p>
${withExample ? `<p class="card-eg">${c.eg}</p>` : ""}
</li>`,
			)
			.join("\n");

	const tiers = h.protection.tiers
		.map(
			(x) => `<li class="card tier">
<span class="tag">${x.tag}</span>
<h3>${x.title}</h3>
<p>${x.text}</p>
</li>`,
		)
		.join("\n");

	const tbl = h.protection.table;
	const table = `<div class="table-wrap"><table>
<thead><tr>${tbl.head.map((c) => `<th scope="col">${c}</th>`).join("")}</tr></thead>
<tbody>
${tbl.rows.map((r) => `<tr>${r.map((c, i) => (i === 0 ? `<th scope="row">${c}</th>` : `<td>${c}</td>`)).join("")}</tr>`).join("\n")}
</tbody>
</table></div>`;

	const steps = h.install.steps
		.map((s) => `<li><h3>${s.title}</h3><p>${s.text}</p></li>`)
		.join("\n");

	const faq = h.faq.items
		.map((f) => `<details><summary>${f.q}</summary><p>${fill(f.a, lang)}</p></details>`)
		.join("\n");

	const dl = (cls = ""): string =>
		`<a class="btn btn-primary ${cls}" href="/download/applocker-latest.apk" data-download>${icon("download")}<span>${h.hero.cta}</span></a>`;
	const meta = `<p class="meta" data-release data-template="${esc(lang.downloadTemplate)}">${lang.downloadFallback}</p>`;

	const body = `<section class="hero">
<div class="container hero-grid">
<div class="hero-copy">
<h1>${h.hero.h1}</h1>
<p class="lead">${h.hero.sub}</p>
<div class="hero-actions">
${dl()}
<a class="btn btn-text" href="#protection">${h.hero.more}</a>
</div>
${meta}
</div>
<div class="phone" aria-hidden="true">
<div class="phone-screen">
${MARK.replace('class="mark"', 'class="mark phone-mark"').replace('width="32" height="35"', 'width="64" height="70"')}
<p class="phone-label">${mock.label}</p>
<p class="phone-time" data-countdown="5076">01:24:36</p>
<p class="phone-sub">${mock.remaining} · ${mock.until}</p>
<span class="phone-btn">${mock.button}</span>
</div>
</div>
</div>
</section>

<section class="section" id="${h.modes.id}">
<div class="container">
<h2>${h.modes.h2}</h2>
<ul class="cards cards-3">
${cards(h.modes.items, true)}
</ul>
</div>
</section>

<section class="section section-alt">
<div class="container">
<h2>${h.more.h2}</h2>
<ul class="cards cards-3">
${cards(h.more.items, false)}
</ul>
</div>
</section>

<section class="section" id="${h.protection.id}">
<div class="container">
<h2>${h.protection.h2}</h2>
<p class="section-lead">${h.protection.lead}</p>
<ul class="cards cards-3">
${tiers}
</ul>
${table}
<p class="section-link"><a href="${pagePath(lang, h.protection.linkPath)}">${h.protection.link}</a></p>
</div>
</section>

<section class="section section-alt">
<div class="container band">
<div>
<h2>${h.privacy.h2}</h2>
<p class="section-lead">${h.privacy.text}</p>
</div>
<a class="btn btn-outline" href="${pagePath(lang, h.privacy.linkPath)}">${h.privacy.link}</a>
</div>
</section>

<section class="section" id="${h.install.id}">
<div class="container">
<h2>${h.install.h2}</h2>
<ol class="steps">
${steps}
</ol>
<p class="req">${h.install.req}</p>
</div>
</section>

<section class="section section-alt" id="${h.faq.id}">
<div class="container narrow">
<h2>${h.faq.h2}</h2>
<div class="faq">
${faq}
</div>
</div>
</section>

<section class="section final">
<div class="container final-inner">
<h2>${h.final.h2}</h2>
${dl("btn-large")}
${meta}
</div>
</section>`;

	const jsonLd = {
		"@context": "https://schema.org",
		"@type": "SoftwareApplication",
		name: "AppLocker",
		applicationCategory: "UtilitiesApplication",
		operatingSystem: "Android 15+",
		description: h.description,
		url: pageUrl(lang),
		downloadUrl: `${ORIGIN}/download/applocker-latest.apk`,
		image: `${ORIGIN}/og.png`,
		inLanguage: lang.htmlLang,
		author: { "@type": "Person", name: "ChangYo", url: "https://changyo.me" },
		offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
	};
	return layout({ lang, key: "home", path: "", title: h.title, description: h.description, body, jsonLd, assets });
}

// ---------------------------------------------------------------------------
// 文档页（深度模式、隐私）

function docPage(lang: Lang, key: "deep" | "privacy", assets: Assets): string {
	const d: Doc = lang.docs[key];
	const blocks = d.blocks.map((b) => `<section><h2>${b.h2}</h2>\n${fill(b.html, lang)}</section>`).join("\n");
	const body = `<article class="doc">
<div class="container narrow">
<nav class="crumbs" aria-label="breadcrumb"><a href="${pagePath(lang)}">AppLocker</a></nav>
<h1>${d.h1}</h1>
${d.lead ? `<p class="lead">${d.lead}</p>` : ""}
${d.updated ? `<p class="meta">${d.updated}</p>` : ""}
${blocks}
</div>
</article>`;
	const jsonLd = {
		"@context": "https://schema.org",
		"@type": "BreadcrumbList",
		itemListElement: [
			{ "@type": "ListItem", position: 1, name: "AppLocker", item: pageUrl(lang) },
			{ "@type": "ListItem", position: 2, name: d.h1, item: pageUrl(lang, d.path) },
		],
	};
	return layout({ lang, key, path: d.path, title: d.title, description: d.description, body, jsonLd, assets });
}

function notFoundPage(assets: Assets): string {
	const body = `<section class="doc not-found">
<div class="container narrow">
<h1>${zh.notFound.h1}</h1>
<p class="lead">${zh.notFound.text}</p>
<p><a class="btn btn-primary" href="/">${zh.notFound.home}</a></p>
<hr>
<h1 lang="en">${en.notFound.h1}</h1>
<p class="lead" lang="en">${en.notFound.text}</p>
<p><a class="btn btn-outline" href="/en/" lang="en">${en.notFound.home}</a></p>
</div>
</section>`;
	return layout({
		lang: zh,
		key: "404",
		path: "",
		title: zh.notFound.title,
		description: zh.home.description,
		body,
		assets,
		noindex: true,
		alternates: false,
	});
}

// ---------------------------------------------------------------------------
// 构建

const hash = (buf: Uint8Array): string => createHash("sha256").update(buf).digest("hex").slice(0, 10);

async function write(file: string, content: string | Uint8Array): Promise<void> {
	const target = join(out, file);
	await mkdir(dirname(target), { recursive: true });
	await writeFile(target, content);
}

async function main(): Promise<void> {
	await rm(out, { recursive: true, force: true });
	await mkdir(out, { recursive: true });

	const [css, js, langJs, themeJs] = await Promise.all(
		["style.css", "main.js", "lang.js", "theme.js"].map((f) => readFile(join(root, "static", f))),
	);
	const assets: Assets = {
		css: `/assets/style.${hash(css)}.css`,
		js: `/assets/main.${hash(js)}.js`,
		langJs: `/assets/lang.${hash(langJs)}.js`,
		themeJs: `/assets/theme.${hash(themeJs)}.js`,
	};
	await write(assets.css.slice(1), css);
	await write(assets.js.slice(1), js);
	await write(assets.langJs.slice(1), langJs);
	await write(assets.themeJs.slice(1), themeJs);

	for (const f of ["favicon.svg", "icon-192.png", "apple-touch-icon.png", "og.png"]) {
		await cp(join(root, "static", f), join(out, f));
	}

	for (const lang of LANGS) {
		await write(join(lang.prefix.slice(1), "index.html"), homePage(lang, assets));
		for (const key of ["deep", "privacy"] as const) {
			const d: Doc = lang.docs[key];
			await write(join(lang.prefix.slice(1), d.path, "index.html"), docPage(lang, key, assets));
		}
	}
	await write("404.html", notFoundPage(assets));

	const paths = ["", zh.docs.deep.path, zh.docs.privacy.path];
	const today = new Date().toISOString().slice(0, 10);
	const entries = paths
		.flatMap((p) => LANGS.map((lang) => ({ lang, p })))
		.map(
			({ lang, p }) => `<url>
<loc>${pageUrl(lang, p)}</loc>
<lastmod>${today}</lastmod>
<xhtml:link rel="alternate" hreflang="zh-CN" href="${pageUrl(zh, p)}"/>
<xhtml:link rel="alternate" hreflang="en" href="${pageUrl(en, p)}"/>
<xhtml:link rel="alternate" hreflang="x-default" href="${pageUrl(zh, p)}"/>
</url>`,
		)
		.join("\n");
	await write(
		"sitemap.xml",
		`<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">\n${entries}\n</urlset>\n`,
	);
	await write("robots.txt", `User-agent: *\nAllow: /\nDisallow: /api/\n\nSitemap: ${ORIGIN}/sitemap.xml\n`);
	await write(
		"_headers",
		`/*
  X-Content-Type-Options: nosniff
  Referrer-Policy: strict-origin-when-cross-origin
  X-Frame-Options: DENY
  Permissions-Policy: camera=(), microphone=(), geolocation=()
  Content-Security-Policy: default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; base-uri 'self'; form-action 'none'; frame-ancestors 'none'

/assets/*
  Cache-Control: public, max-age=31536000, immutable

/*.png
  Cache-Control: public, max-age=86400

/favicon.svg
  Cache-Control: public, max-age=86400
`,
	);
	console.log(`site built: ${LANGS.length * 3 + 1} pages -> ${out}`);
}

await main();
