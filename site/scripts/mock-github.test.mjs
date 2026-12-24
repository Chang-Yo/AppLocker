import http from "node:http";
import { createHash, randomBytes } from "node:crypto";
const data = randomBytes(6 * 1024 * 1024);
const sha = createHash("sha256").update(data).digest("hex");
const base = "http://127.0.0.1:8799";
const rel = (tag, withDigest) => ({ tag_name: tag, draft: false, published_at: "2026-12-24T00:00:00Z", body: "修复了一些问题", assets: [{ name: `AppLocker-${tag}.apk`, state: "uploaded", size: data.length, url: `${base}/asset`, digest: withDigest ? `sha256:${sha}` : undefined }] });
let n = 0;
http.createServer((req, res) => {
  console.log(req.method, req.url, req.headers.authorization ?? "");
  if (req.url.startsWith("/repos/x/y/releases/latest")) { res.setHeader("content-type","application/json"); return res.end(JSON.stringify(rel("v1.2.0", n++ % 2 === 0))); }
  if (req.url.startsWith("/repos/x/y/releases/tags/v1.1.0")) { res.setHeader("content-type","application/json"); return res.end(JSON.stringify(rel("v1.1.0", false))); }
  if (req.url === "/asset") { res.setHeader("content-length", data.length); return res.end(data); }
  res.statusCode = 404; res.end("{}");
}).listen(8799, () => console.log("mock up", sha));
