// 文档页（深度模式、隐私）和 404 页模板。
import en from "../../content/en/index.ts";
import zh from "../../content/zh/index.ts";
import { type Assets, type Doc, type Lang, fill, pagePath, pageUrl } from "./shared.ts";
import { layout } from "./layout.ts";

export function docPage(lang: Lang, key: "deep" | "privacy", assets: Assets): string {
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

export function notFoundPage(assets: Assets): string {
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
