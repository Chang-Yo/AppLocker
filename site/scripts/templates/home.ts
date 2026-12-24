// 首页模板：hero、功能面板、滚动叙事、防护强度、安装步骤、FAQ、结尾。
import type { AppIcon } from "../app-icons.ts";
import { type Assets, type Lang, esc, fill, icon, MARK, ORIGIN, pagePath, pageUrl } from "./shared.ts";
import { layout } from "./layout.ts";

export function homePage(lang: Lang, assets: Assets, apps: AppIcon[]): string {
	const h = lang.home;
	const mock = h.hero.mock;

	// 滚动叙事区里飞来飞去的应用图标（圆角方块品牌色底 + 白色/深色字形）
	const tile = (a: AppIcon): string =>
		`<span class="app-tile"><svg viewBox="0 0 48 48" aria-hidden="true"><rect width="48" height="48" rx="13" fill="#${a.hex}"/><path transform="translate(10 10) scale(1.1667)" d="${a.path}" fill="${a.dark ? "#202124" : "#ffffff"}"/></svg></span>`;
	const tiles = apps.map(tile).join("\n");

	// 面板里的格子；invert 指定哪个格子用反色块（-1 表示没有）。
	const cells = (
		items: { icon: string; title: string; text: string; eg?: string }[],
		withExample: boolean,
		invert = -1,
	): string =>
		items
			.map(
				(c, i) => `<li class="panel-cell${i === invert ? " is-feature" : ""}">
<span class="cell-icon">${icon(c.icon)}</span>
<h3>${c.title}</h3>
<p>${c.text}</p>
${withExample ? `<p class="card-eg">${c.eg}</p>` : ""}
</li>`,
			)
			.join("\n");

	const tiers = h.protection.tiers
		.map(
			(x, i) => `<li class="panel-cell tier${i === 0 ? " is-feature" : ""}">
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
		.map(
			(s, i) =>
				`<li class="panel-cell step"><span class="step-num" aria-hidden="true">${String(i + 1).padStart(2, "0")}</span><h3>${s.title}</h3><p>${s.text}</p></li>`,
		)
		.join("\n");

	const faq = h.faq.items
		.map((f) => `<details><summary>${f.q}</summary><p>${fill(f.a, lang)}</p></details>`)
		.join("\n");

	const dl = (cls = ""): string =>
		`<a class="btn btn-primary ${cls}" href="/download/applocker-latest.apk" data-download>${icon("download")}<span>${h.hero.cta}</span></a>`;
	const meta = `<p class="meta" data-release data-template="${esc(lang.downloadTemplate)}">${lang.downloadFallback}</p>`;

	const body = `<section class="hero">
<canvas class="ambient-canvas" data-canvas="dial" aria-hidden="true"></canvas>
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

<section class="scene" data-lock-scene aria-label="${esc(h.scene.label)}">
<div class="scene-sticky">
<canvas class="scene-canvas" data-lock-scene-canvas aria-hidden="true"></canvas>
<span class="scene-fallback" aria-hidden="true"><svg viewBox="0 0 64 64" width="160" height="160" fill="none"><path d="M20 28V22a12 12 0 0 1 24 0v6" stroke="#1967d2" stroke-width="5" stroke-linecap="round"/><rect x="12" y="28" width="40" height="28" rx="7" fill="#1a73e8"/><circle cx="32" cy="40" r="4.5" fill="#fbbc04"/><path d="M30 43h4l2 8h-8z" fill="#fbbc04"/></svg></span>
<div class="scene-apps" aria-hidden="true">
${tiles}
</div>
<p class="scene-line scene-line-a" aria-hidden="true">${h.scene.a}</p>
<p class="scene-line scene-line-b" aria-hidden="true">${h.scene.b}</p>
<span class="scene-ring" aria-hidden="true"></span>
</div>
</section>

<section class="section" id="${h.modes.id}">
<div class="container">
<h2>${h.modes.h2}</h2>
<ul class="panel panel-3">
${cells(h.modes.items, true)}
</ul>
</div>
</section>

<section class="section section-alt">
<div class="container">
<h2>${h.more.h2}</h2>
<ul class="panel panel-6">
${cells(h.more.items, false, h.more.items.length - 1)}
</ul>
</div>
</section>

<section class="section" id="${h.protection.id}">
<div class="container">
<h2>${h.protection.h2}</h2>
<p class="section-lead">${h.protection.lead}</p>
<ul class="panel panel-3">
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
<ol class="panel panel-4">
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
<canvas class="ambient-canvas" data-canvas="pulse" aria-hidden="true"></canvas>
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
