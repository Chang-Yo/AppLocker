// 首页模板：hero、滚动叙事、锁定方式、更多功能、防护强度、隐私、安装步骤、FAQ、结尾。
import type { AppIcon } from "../app-icons.ts";
import { type Assets, type Lang, esc, fill, icon, MARK, ORIGIN, pagePath, pageUrl } from "./shared.ts";
import { layout } from "./layout.ts";

export function homePage(lang: Lang, assets: Assets, apps: AppIcon[]): string {
	const h = lang.home;
	const mock = h.hero.mock;

	// 滚动叙事区里飞来飞去的应用图标（圆角方块品牌色底 + 白色/深色字形）
	const tile = (a: AppIcon): string =>
		`<span class="app-tile"><svg viewBox="0 0 48 48" aria-hidden="true"><rect width="48" height="48" rx="13" fill="#${a.hex}"/><path transform="translate(10 10) scale(1.1667)" d="${a.path}" fill="${a.dark ? "#202124" : "#ffffff"}"/></svg></span>`;
	// 更多功能第一格里的迷你图标
	const miniTile = (a: AppIcon): string =>
		`<span class="bento-app"><svg viewBox="0 0 48 48" aria-hidden="true"><rect width="48" height="48" rx="13" fill="#${a.hex}"/><path transform="translate(10 10) scale(1.1667)" d="${a.path}" fill="${a.dark ? "#202124" : "#ffffff"}"/></svg></span>`;
	const tiles = apps.map(tile).join("\n");

	// 三种锁定方式：蓝 / 黄 / 墨三块大色块卡片
	const modeClasses = ["mode-blue", "mode-yellow", "mode-ink"];
	const modes = h.modes.items
		.map(
			(c, i) => `<li class="mode spot ${modeClasses[i] ?? "mode-ink"}">
<span class="mode-icon">${icon(c.icon)}</span>
<span class="block-art" aria-hidden="true">${icon(c.icon)}</span>
<h3>${c.title}</h3>
<p class="mode-text">${c.text}</p>
<p class="mode-eg">${c.eg}</p>
</li>`,
		)
		.join("\n");

	// 更多功能：12 列拼贴，三格重点块（蓝 / 黄 / 墨）打破节奏
	const bentoClasses = [
		"bento-blue span-6 is-big",
		"span-3",
		"span-3",
		"bento-yellow span-4 is-big",
		"span-4",
		"bento-ink span-4 is-big",
	];
	const more = h.more.items
		.map((c, i) => {
			let art = "";
			if (i === 0) art = `<div class="bento-apps" aria-hidden="true">${apps.slice(0, 8).map(miniTile).join("")}</div>`;
			else if (i === 3 || i === 5) art = `<span class="block-art" aria-hidden="true">${icon(c.icon)}</span>`;
			return `<li class="bento-cell spot ${bentoClasses[i] ?? "span-4"}">
<span class="cell-icon">${icon(c.icon)}</span>
<h3>${c.title}</h3>
<p>${c.text}</p>
${art}
</li>`;
		})
		.join("\n");

	// 黄色斜向滚动的关键词条（纯装饰，内容取自上面的功能标题）
	const tickerItems = [...h.modes.items, ...h.more.items]
		.map((x) => `<span class="ticker-item">${x.title}</span><span class="ticker-sep" aria-hidden="true">${MARK}</span>`)
		.join("");
	const ticker = `<div class="ticker-wrap" aria-hidden="true">
<div class="ticker">
<div class="ticker-track">
<div class="ticker-group">${tickerItems}</div>
<div class="ticker-group">${tickerItems}</div>
</div>
</div>
</div>`;

	// 防护强度：三档大卡片，底部三格能量条表示强度
	const tierClasses = ["tier-blue", "tier-yellow", "tier-ink"];
	const tierIcons = ["shield", "power", "lock"];
	const tiers = h.protection.tiers
		.map(
			(x, i) => `<li class="tier spot ${tierClasses[i] ?? "tier-ink"}" data-level="${i + 1}">
<span class="tier-icon">${icon(tierIcons[i] ?? "lock")}</span>
<span class="tag">${x.tag}</span>
<h3>${x.title}</h3>
<p>${x.text}</p>
<span class="tier-meter" aria-hidden="true"><span></span><span></span><span></span></span>
</li>`,
		)
		.join("\n");

	const tbl = h.protection.table;
	const table = `<div class="compare"><table>
<thead><tr>${tbl.head.map((c) => `<th scope="col">${c}</th>`).join("")}</tr></thead>
<tbody>
${tbl.rows.map((r) => `<tr>${r.map((c, i) => (i === 0 ? `<th scope="row">${c}</th>` : `<td>${c}</td>`)).join("")}</tr>`).join("\n")}
</tbody>
</table></div>`;

	const steps = h.install.steps
		.map(
			(s, i) =>
				`<li class="step"><span class="step-num" aria-hidden="true">${String(i + 1).padStart(2, "0")}</span><h3>${s.title}</h3><p>${s.text}</p></li>`,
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
<div class="section-head">
<h2>${h.modes.h2}</h2>
</div>
<ul class="modes">
${modes}
</ul>
</div>
</section>

<section class="section section-alt">
<div class="container">
<div class="section-head">
<h2>${h.more.h2}</h2>
</div>
<ul class="bento">
${more}
</ul>
</div>
</section>

${ticker}

<section class="section" id="${h.protection.id}">
<div class="container">
<div class="section-head">
<h2>${h.protection.h2}</h2>
<p class="section-lead">${h.protection.lead}</p>
</div>
<ul class="tiers">
${tiers}
</ul>
${table}
<p class="section-link"><a class="arrow-link" href="${pagePath(lang, h.protection.linkPath)}"><span>${h.protection.link}</span><span aria-hidden="true">→</span></a></p>
</div>
</section>

<section class="section section-slim">
<div class="container">
<div class="privacy-banner spot">
<div class="privacy-copy">
<h2>${h.privacy.h2}</h2>
<p class="privacy-text">${h.privacy.text}</p>
</div>
<a class="btn btn-yellow" href="${pagePath(lang, h.privacy.linkPath)}"><span>${h.privacy.link}</span><span class="btn-arrow" aria-hidden="true">→</span></a>
<span class="privacy-art" aria-hidden="true">${MARK}</span>
</div>
</div>
</section>

<section class="section section-alt" id="${h.install.id}">
<div class="container">
<div class="section-head">
<h2>${h.install.h2}</h2>
</div>
<ol class="steps">
${steps}
</ol>
<p class="req">${h.install.req}</p>
</div>
</section>

<section class="section" id="${h.faq.id}">
<div class="container faq-layout">
<div class="faq-head">
<h2>${h.faq.h2}</h2>
</div>
<div class="faq">
${faq}
</div>
</div>
</section>

<section class="section final">
<div class="container">
<div class="final-card">
<canvas class="ambient-canvas" data-canvas="pulse" aria-hidden="true"></canvas>
<span class="final-art" aria-hidden="true">${MARK}</span>
<div class="final-inner">
<h2>${h.final.h2}</h2>
${dl("btn-large")}
${meta}
</div>
</div>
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
