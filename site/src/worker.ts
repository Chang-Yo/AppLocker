/// <reference types="@cloudflare/workers-types" />
// AppLocker 官网 Worker。
//
// 静态页面由 assets 直接返回，只有下面两类路径会进入这里：
//   /download/*   从 R2 读取安装包和版本信息
//   /api/sync     把 GitHub Release 的最新版同步到 R2（CI 发布后调用，另有定时兜底）
//
// R2 里的布局：
//   download/applocker-v<版本>.apk   每个版本一个文件，内容不会再变
//   download/latest.json             { version, notes, ... }，应用内更新读这个文件

const DOWNLOAD_PREFIX = "download/";
const MANIFEST_KEY = `${DOWNLOAD_PREFIX}latest.json`;
const APK_NAME = /^applocker-v\d+(?:\.\d+)*(?:-[0-9a-z.]+)?\.apk$/;
const TAG_NAME = /^v\d+(?:\.\d+)*(?:-[0-9a-z.]+)?$/i;
const MAX_NOTES_LENGTH = 4000;

interface Env {
	BUCKET: R2Bucket;
	ASSETS: Fetcher;
	GITHUB_REPO: string;
	GITHUB_API?: string;
	SYNC_TOKEN?: string;
	GITHUB_TOKEN?: string;
}

interface Manifest {
	version: string;
	notes: string;
	file: string;
	size: number;
	sha256: string;
	publishedAt?: string;
	updatedAt: string;
}

interface SyncResult {
	tag: string;
	file: string;
	size: number;
	sha256: string;
	uploaded: boolean;
	latest: boolean;
}

interface GithubAsset {
	name: string;
	state?: string;
	size: number;
	url: string;
	digest?: string;
}

interface GithubRelease {
	tag_name?: string;
	draft?: boolean;
	body?: string | null;
	published_at?: string;
	assets?: GithubAsset[];
}

export default {
	async fetch(request: Request, env: Env): Promise<Response> {
		const url = new URL(request.url);
		try {
			if (url.pathname === "/api/sync") return await handleSync(request, env);
			if (url.pathname.startsWith("/download/")) return await handleDownload(request, env, url);
		} catch (error) {
			log("error", "request failed", { path: url.pathname, error: String((error as Error)?.message ?? error) });
			return json({ error: "server_error" }, 500);
		}
		return env.ASSETS.fetch(request);
	},

	async scheduled(_controller: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
		ctx.waitUntil(
			syncLatestRelease(env, {})
				.then((result) => log("info", "scheduled sync", { ...result }))
				.catch((error) => log("warn", "scheduled sync failed", { error: String((error as Error)?.message ?? error) })),
		);
	},
} satisfies ExportedHandler<Env>;

// ---------------------------------------------------------------------------
// 下载

async function handleDownload(request: Request, env: Env, url: URL): Promise<Response> {
	if (request.method !== "GET" && request.method !== "HEAD") {
		return new Response("Method Not Allowed", { status: 405, headers: { Allow: "GET, HEAD" } });
	}
	const name = decodeURIComponent(url.pathname.slice("/download/".length));

	if (name === "latest.json") {
		return serveObject(request, env, MANIFEST_KEY, {
			"Cache-Control": "public, max-age=60",
			"Access-Control-Allow-Origin": "*",
		});
	}

	// 固定地址：跳转到当前最新版的安装包。
	if (name === "applocker-latest.apk") {
		const manifest = await readManifest(env);
		if (!manifest) return new Response("Not Found", { status: 404 });
		return new Response(null, {
			status: 302,
			headers: { Location: `/download/${manifest.file}`, "Cache-Control": "public, max-age=60" },
		});
	}

	if (!APK_NAME.test(name)) return new Response("Not Found", { status: 404 });
	return serveObject(request, env, DOWNLOAD_PREFIX + name, {
		"Cache-Control": "public, max-age=31536000, immutable",
		"Content-Disposition": `attachment; filename="${name}"`,
	});
}

async function serveObject(
	request: Request,
	env: Env,
	key: string,
	extraHeaders: Record<string, string>,
): Promise<Response> {
	const isHead = request.method === "HEAD";
	const object = isHead
		? await env.BUCKET.head(key)
		: await env.BUCKET.get(key, { range: request.headers, onlyIf: request.headers });
	if (!object) return new Response("Not Found", { status: 404 });

	const headers = new Headers(extraHeaders);
	object.writeHttpMetadata(headers);
	headers.set("ETag", object.httpEtag);
	headers.set("Accept-Ranges", "bytes");
	headers.set("X-Content-Type-Options", "nosniff");

	if (isHead) {
		headers.set("Content-Length", String(object.size));
		return new Response(null, { headers });
	}
	// onlyIf 不满足时 R2 只返回元数据，没有 body。
	if (!("body" in object)) return new Response(null, { status: 304, headers });

	let status = 200;
	if (object.range && request.headers.has("Range")) {
		status = 206;
		const range = object.range as { offset?: number; length?: number };
		const offset = range.offset ?? 0;
		const length = range.length ?? object.size - offset;
		headers.set("Content-Range", `bytes ${offset}-${offset + length - 1}/${object.size}`);
		headers.set("Content-Length", String(length));
	} else {
		headers.set("Content-Length", String(object.size));
	}
	// 上面的 "body" in object 保证走到这里是带 body 的 R2ObjectBody。
	return new Response((object as R2ObjectBody).body, { status, headers });
}

async function readManifest(env: Env): Promise<Manifest | null> {
	const object = await env.BUCKET.get(MANIFEST_KEY);
	if (!object) return null;
	try {
		const manifest = (await object.json()) as Partial<Manifest> | null;
		return APK_NAME.test(manifest?.file ?? "") ? (manifest as Manifest) : null;
	} catch {
		return null;
	}
}

// ---------------------------------------------------------------------------
// 同步

async function handleSync(request: Request, env: Env): Promise<Response> {
	if (request.method !== "POST") {
		return new Response("Method Not Allowed", { status: 405, headers: { Allow: "POST" } });
	}
	const bearer = (request.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
	if (!env.SYNC_TOKEN || !(await safeEqual(bearer, env.SYNC_TOKEN))) {
		return json({ error: "unauthorized" }, 401);
	}

	let body: { tag?: unknown } = {};
	try {
		body = (await request.json()) as { tag?: unknown };
	} catch {
		// 没有 body 就同步最新版
	}
	const tag = typeof body.tag === "string" && body.tag ? body.tag : undefined;
	if (tag && !TAG_NAME.test(tag)) return json({ error: "invalid_tag" }, 400);

	// CI 可以把本次工作流自带的临时 token 传进来，仓库是私有的也能读；没有就用 Worker 自己的。
	const githubToken = request.headers.get("X-GitHub-Token") || env.GITHUB_TOKEN || "";
	try {
		const result = await syncLatestRelease(env, { tag, githubToken });
		log("info", "sync done", { ...result });
		return json(result);
	} catch (error) {
		const message = String((error as Error)?.message ?? error);
		log("error", "sync failed", { tag, error: message });
		return json({ error: "sync_failed", message }, error instanceof SyncError ? error.status : 502);
	}
}

class SyncError extends Error {
	status: number;
	constructor(message: string, status = 502) {
		super(message);
		this.status = status;
	}
}

async function syncLatestRelease(env: Env, { tag, githubToken }: { tag?: string; githubToken?: string }): Promise<SyncResult> {
	const token = githubToken ?? env.GITHUB_TOKEN ?? "";
	const repo = env.GITHUB_REPO;
	const releasePath = tag ? `releases/tags/${encodeURIComponent(tag)}` : "releases/latest";
	const api = env.GITHUB_API || "https://api.github.com";
	const release = await githubJson(`${api}/repos/${repo}/${releasePath}`, token);

	if (release.draft) throw new SyncError("release is a draft", 409);
	if (!TAG_NAME.test(release.tag_name ?? "")) throw new SyncError(`unsupported tag: ${release.tag_name}`, 422);
	const tagName = release.tag_name as string;

	const asset = (release.assets ?? []).find((a) => /^applocker-.*\.apk$/i.test(a.name) && a.state === "uploaded");
	if (!asset) throw new SyncError(`release ${tagName} has no apk asset`, 422);

	const file = `applocker-${tagName.toLowerCase()}.apk`;
	const key = DOWNLOAD_PREFIX + file;
	const version = tagName.replace(/^v/i, "");

	let size = asset.size;
	let sha256 = String(asset.digest ?? "").startsWith("sha256:") ? (asset.digest as string).slice(7) : "";
	let uploaded = false;

	const existing = await env.BUCKET.head(key);
	if (existing && existing.size === asset.size) {
		size = existing.size;
		// 重复同步时沿用 R2 对象里存过的校验值（put 时传入的 sha256 会存进 checksums），
		// 对象没有时再用 GitHub 提供的 digest。
		if (existing.checksums?.sha256) sha256 = toHex(existing.checksums.sha256);
	} else {
		sha256 = await copyAsset(env, asset, key, token, sha256);
		uploaded = true;
	}

	const manifest: Manifest = {
		version,
		notes: cleanNotes(release.body),
		file,
		size,
		sha256,
		publishedAt: release.published_at,
		updatedAt: new Date().toISOString(),
	};
	// 只往前推进：同步旧版本（手动指定 tag）不能把 latest.json 退回去。
	const current = await readManifest(env);
	// 同一个文件在已有清单里已经有校验值时，不要用空值把它覆盖掉。
	if (!manifest.sha256 && current && current.file === file && current.size === size) {
		manifest.sha256 = current.sha256;
	}
	const isNewest = !current || compareVersions(version, current.version) >= 0;
	if (isNewest) {
		await env.BUCKET.put(MANIFEST_KEY, JSON.stringify(manifest, null, 2), {
			httpMetadata: { contentType: "application/json; charset=utf-8" },
		});
	}
	return { tag: tagName, file, size, sha256: manifest.sha256, uploaded, latest: isNewest };
}

// 把 Release 附件流式写进 R2，不经过 Worker 内存。返回 sha256。
async function copyAsset(
	env: Env,
	asset: GithubAsset,
	key: string,
	token: string,
	knownSha256: string,
): Promise<string> {
	const response = await fetch(asset.url, {
		headers: githubHeaders(token, "application/octet-stream"),
		redirect: "follow",
	});
	if (!response.ok || !response.body) {
		throw new SyncError(`download asset failed: HTTP ${response.status}`);
	}

	const { readable, writable } = new FixedLengthStream(asset.size);
	let source = response.body;
	let digestPromise: Promise<ArrayBuffer> | null = null;
	if (!knownSha256) {
		const digest = new crypto.DigestStream("SHA-256");
		const [forBucket, forDigest] = source.tee();
		source = forBucket;
		digestPromise = forDigest.pipeTo(digest).then(() => digest.digest);
	}
	const piping = source.pipeTo(writable);

	let sha256 = knownSha256;
	const putting = env.BUCKET.put(key, readable, {
		httpMetadata: { contentType: "application/vnd.android.package-archive" },
		customMetadata: { source: asset.name },
		...(knownSha256 ? { sha256: knownSha256 } : {}),
	});
	await Promise.all([piping, putting]);
	if (digestPromise) sha256 = toHex(await digestPromise);
	return sha256;
}

function githubHeaders(token: string, accept = "application/vnd.github+json"): Record<string, string> {
	const headers: Record<string, string> = {
		Accept: accept,
		"User-Agent": "applocker-site",
		"X-GitHub-Api-Version": "2022-11-28",
	};
	if (token) headers.Authorization = `Bearer ${token}`;
	return headers;
}

async function githubJson(url: string, token: string): Promise<GithubRelease> {
	const response = await fetch(url, { headers: githubHeaders(token) });
	if (response.status === 404) {
		throw new SyncError(
			token ? "release not found" : "release not found (private repo needs a GitHub token)",
			404,
		);
	}
	if (!response.ok) throw new SyncError(`GitHub API: HTTP ${response.status}`);
	return (await response.json()) as GithubRelease;
}

// ---------------------------------------------------------------------------
// 工具

function cleanNotes(body: string | null | undefined): string {
	const text = String(body ?? "").replace(/\r\n/g, "\n").trim();
	return text.length > MAX_NOTES_LENGTH ? `${text.slice(0, MAX_NOTES_LENGTH)}…` : text;
}

function compareVersions(a: string, b: string): number {
	const x = String(a).split(/[.-]/).map((n) => parseInt(n, 10) || 0);
	const y = String(b).split(/[.-]/).map((n) => parseInt(n, 10) || 0);
	for (let i = 0; i < Math.max(x.length, y.length); i++) {
		const d = (x[i] ?? 0) - (y[i] ?? 0);
		if (d !== 0) return d;
	}
	return 0;
}

async function safeEqual(a: string, b: string): Promise<boolean> {
	const encoder = new TextEncoder();
	const [ha, hb] = await Promise.all([
		crypto.subtle.digest("SHA-256", encoder.encode(a)),
		crypto.subtle.digest("SHA-256", encoder.encode(b)),
	]);
	return crypto.subtle.timingSafeEqual(ha, hb);
}

function toHex(buffer: ArrayBuffer): string {
	return [...new Uint8Array(buffer)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function json(data: unknown, status = 200): Response {
	return new Response(JSON.stringify(data), {
		status,
		headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" },
	});
}

function log(level: "info" | "warn" | "error", message: string, fields: Record<string, unknown> = {}): void {
	const method = level === "error" ? "error" : level === "warn" ? "warn" : "log";
	console[method](JSON.stringify({ level, message, ...fields }));
}
