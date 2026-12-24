// 生成 public/：把 content/ 里的中英文内容套进模板，输出静态页面、站点地图和响应头。
// wrangler.jsonc 的 build.command 会在 dev / deploy 前自动运行它。
import { createHash } from "node:crypto";
import { cp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { transform } from "esbuild";

import en from "../content/en/index.ts";
import zh from "../content/zh/index.ts";
import { APP_ICONS } from "./app-icons.ts";
import { docPage, notFoundPage } from "./templates/docs.ts";
import { homePage } from "./templates/home.ts";
import { ORIGIN, pageUrl, type Assets, type Doc, type Lang } from "./templates/shared.ts";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const out = join(root, "public");
const LANGS: Lang[] = [zh, en];

// 样式拆成多个源文件只为好维护，构建时按这个顺序拼成一个 style.css。
const CSS_FILES = ["base.css", "layout.css", "components.css", "motion.css", "responsive.css"];
const IMG_FILES = ["favicon.svg", "icon-192.png", "apple-touch-icon.png", "og.png"];

// ---------------------------------------------------------------------------
// 构建

const hash = (data: string | Uint8Array): string => createHash("sha256").update(data).digest("hex").slice(0, 10);

async function write(file: string, content: string | Uint8Array): Promise<void> {
	const target = join(out, file);
	await mkdir(dirname(target), { recursive: true });
	await writeFile(target, content);
}

// 把 three.js 的 core + module 两个文件压缩、重写内部引用并各加哈希；返回 module 的路径。
async function vendorThree(): Promise<string> {
	const dir = join(root, "node_modules", "three", "build");
	const coreSrc = await readFile(join(dir, "three.core.js"), "utf8");
	const coreOut = (await transform(coreSrc, { minify: true, format: "esm", target: "es2020" })).code;
	const corePath = `/assets/three-core.${hash(coreOut)}.js`;
	await write(corePath.slice(1), coreOut);

	const modSrc = await readFile(join(dir, "three.module.js"), "utf8");
	const modMin = (await transform(modSrc, { minify: true, format: "esm", target: "es2020" })).code;
	const modOut = modMin.replaceAll("./three.core.js", corePath);
	const modPath = `/assets/three.${hash(modOut)}.js`;
	await write(modPath.slice(1), modOut);
	return modPath;
}

async function main(): Promise<void> {
	await rm(out, { recursive: true, force: true });
	await mkdir(out, { recursive: true });

	const css = (
		await Promise.all(CSS_FILES.map((f) => readFile(join(root, "static", "css", f), "utf8")))
	).join("\n");
	const js = await readFile(join(root, "static", "js", "main.js"));
	const langJs = await readFile(join(root, "static", "js", "lang.js"));
	const themeJs = await readFile(join(root, "static", "js", "theme.js"));
	const canvasJs = await readFile(join(root, "static", "js", "canvas.js"));

	// three.js 只给首页的 3D 挂锁用：构建时把 lock3d.js 里的 "three" 引用改成带哈希的本地模块
	const threeModule = await vendorThree();
	const lock3dJs = (await readFile(join(root, "static", "js", "lock3d.js"), "utf8")).replaceAll(
		'from "three"',
		`from "${threeModule}"`,
	);

	const assets: Assets = {
		css: `/assets/style.${hash(css)}.css`,
		js: `/assets/main.${hash(js)}.js`,
		langJs: `/assets/lang.${hash(langJs)}.js`,
		themeJs: `/assets/theme.${hash(themeJs)}.js`,
		canvasJs: `/assets/canvas.${hash(canvasJs)}.js`,
		lock3dJs: `/assets/lock3d.${hash(lock3dJs)}.js`,
	};
	await write(assets.css.slice(1), css);
	await write(assets.js.slice(1), js);
	await write(assets.langJs.slice(1), langJs);
	await write(assets.themeJs.slice(1), themeJs);
	await write(assets.canvasJs.slice(1), canvasJs);
	await write(assets.lock3dJs.slice(1), lock3dJs);

	for (const f of IMG_FILES) {
		await cp(join(root, "static", "img", f), join(out, f));
	}

	for (const lang of LANGS) {
		await write(join(lang.prefix.slice(1), "index.html"), homePage(lang, assets, APP_ICONS));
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
