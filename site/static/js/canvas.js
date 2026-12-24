// 背景 Canvas 动画：
//   data-canvas="dial"  —— hero 里围着手机模型的倒计时表盘（蓝色倒计时弧 + 黄色扫针 + 公转小点）
//   data-canvas="pulse" —— 结尾黄色面板上从按钮向外扩散的蓝白波纹
// 只用 Canvas 2D，无外部依赖。减少动态效果时只画一帧静态画面；
// 画布离开视口或页面不可见时跳过绘制；深浅主题切换时用新的 CSS 变量颜色重画。
(() => {
	const els = [...document.querySelectorAll("canvas[data-canvas]")];
	if (!els.length) return;

	const motionQuery = matchMedia("(prefers-reduced-motion: reduce)");

	const readPalette = () => {
		const css = getComputedStyle(document.documentElement);
		const v = (name, fallback) => css.getPropertyValue(name).trim() || fallback;
		return {
			accent: v("--accent", "#1a73e8"),
			accent2: v("--accent-2", "#fbbc04"),
			line: v("--line", "#dadce0"),
			glow: v("--glow", "#e8f0fe"),
		};
	};
	let palette = readPalette();

	const rgba = (hex, a) => {
		let h = hex.replace("#", "");
		if (h.length === 3) h = h.split("").map((c) => c + c).join("");
		const n = parseInt(h, 16);
		return `rgba(${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}, ${a})`;
	};

	// -----------------------------------------------------------------------
	// 两个场景

	function drawDial(rec, dt) {
		const { ctx, w, h, R } = rec;
		ctx.clearRect(0, 0, w, h);
		if (!R) return;
		const p = palette;

		// 鼠标视差：表盘轻轻反向偏移
		const k = Math.min(1, dt / 180);
		rec.off.x += (rec.pointer.x - rec.off.x) * k;
		rec.off.y += (rec.pointer.y - rec.off.y) * k;
		const cx = rec.center.x + rec.off.x;
		const cy = rec.center.y + rec.off.y;
		const t = rec.t;

		// 中心柔光
		const glow = ctx.createRadialGradient(cx, cy, R * 0.1, cx, cy, R * 1.2);
		glow.addColorStop(0, rgba(p.glow, 0.6));
		glow.addColorStop(1, rgba(p.glow, 0));
		ctx.fillStyle = glow;
		ctx.beginPath();
		ctx.arc(cx, cy, R * 1.2, 0, Math.PI * 2);
		ctx.fill();

		// 发丝圆环
		ctx.lineWidth = 1;
		ctx.strokeStyle = rgba(p.line, 0.95);
		ctx.beginPath();
		ctx.arc(cx, cy, R, 0, Math.PI * 2);
		ctx.stroke();
		ctx.strokeStyle = rgba(p.line, 0.6);
		ctx.beginPath();
		ctx.arc(cx, cy, R * 0.72, 0, Math.PI * 2);
		ctx.stroke();

		// 刻度：72 根，逢 6 加长加亮
		ctx.strokeStyle = p.accent;
		for (let i = 0; i < 72; i++) {
			const a = (i / 72) * Math.PI * 2 - Math.PI / 2;
			const major = i % 6 === 0;
			const r1 = R * (major ? 0.86 : 0.9);
			const r2 = R * 0.94;
			ctx.globalAlpha = major ? 0.55 : 0.24;
			ctx.beginPath();
			ctx.moveTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1);
			ctx.lineTo(cx + Math.cos(a) * r2, cy + Math.sin(a) * r2);
			ctx.stroke();
		}
		ctx.globalAlpha = 1;

		// 主倒计时弧：60 秒走一圈，剩多少画多少，终点落一颗黄点
		const remain = 1 - (t % 60000) / 60000;
		const start = -Math.PI / 2;
		const end = start + remain * Math.PI * 2;
		ctx.save();
		ctx.lineWidth = 4;
		ctx.lineCap = "round";
		ctx.strokeStyle = p.accent;
		ctx.shadowColor = rgba(p.accent, 0.8);
		ctx.shadowBlur = 14;
		ctx.beginPath();
		ctx.arc(cx, cy, R, start, end);
		ctx.stroke();
		ctx.fillStyle = p.accent2;
		ctx.shadowColor = rgba(p.accent2, 0.9);
		ctx.beginPath();
		ctx.arc(cx + Math.cos(end) * R, cy + Math.sin(end) * R, 4.5, 0, Math.PI * 2);
		ctx.fill();
		ctx.restore();

		// 黄色扫针：12 秒转一圈的短弧
		const sweep = ((t % 12000) / 12000) * Math.PI * 2 - Math.PI / 2;
		ctx.save();
		ctx.lineWidth = 3;
		ctx.lineCap = "round";
		ctx.strokeStyle = p.accent2;
		ctx.shadowColor = rgba(p.accent2, 0.8);
		ctx.shadowBlur = 10;
		ctx.beginPath();
		ctx.arc(cx, cy, R * 0.72, sweep - 0.55, sweep);
		ctx.stroke();
		ctx.restore();

		// 沿圆环缓慢公转的小点
		const dots = [
			{ r: 0.86, speed: 9000, phase: 0, color: p.accent, size: 3.2 },
			{ r: 0.86, speed: 15000, phase: 2.1, color: p.accent2, size: 2.8 },
			{ r: 0.79, speed: 21000, phase: 4.2, color: p.accent, size: 2.4 },
			{ r: 0.79, speed: 27000, phase: 1.1, color: p.accent2, size: 2.4 },
		];
		for (const d of dots) {
			const a = ((t / d.speed) * Math.PI * 2 + d.phase) % (Math.PI * 2);
			ctx.fillStyle = d.color;
			ctx.shadowColor = rgba(d.color, 0.8);
			ctx.shadowBlur = 8;
			ctx.beginPath();
			ctx.arc(cx + Math.cos(a) * R * d.r, cy + Math.sin(a) * R * d.r, d.size, 0, Math.PI * 2);
			ctx.fill();
		}
		ctx.shadowBlur = 0;
	}

	function drawPulse(rec) {
		const { ctx, w, h, R } = rec;
		ctx.clearRect(0, 0, w, h);
		if (!R) return;
		const cx = rec.center.x;
		const cy = rec.center.y;
		// 结尾是固定的黄色面板，波纹用品牌蓝 + 白色，在深浅主题下都清楚
		const rings = ["#1967d2", "rgba(255, 255, 255, 0.92)"];

		// 三圈错峰向外扩散的蓝白波纹
		const cycle = 5600;
		for (let i = 0; i < 3; i++) {
			const ph = (((rec.t + (i * cycle) / 3) % cycle) + cycle) % cycle / cycle;
			const r = R * (0.22 + 0.78 * ph);
			ctx.globalAlpha = (1 - ph) * 0.42;
			ctx.lineWidth = 1.5;
			ctx.strokeStyle = rings[i % 2];
			ctx.beginPath();
			ctx.arc(cx, cy, r, 0, Math.PI * 2);
			ctx.stroke();
		}
		ctx.globalAlpha = 1;

		// 呼吸的中心柔光
		const breathe = 0.6 + 0.15 * Math.sin(rec.t / 1500);
		const glow = ctx.createRadialGradient(cx, cy, 0, cx, cy, R * 0.7);
		glow.addColorStop(0, `rgba(255, 255, 255, ${(0.45 * breathe).toFixed(3)})`);
		glow.addColorStop(1, "rgba(255, 255, 255, 0)");
		ctx.fillStyle = glow;
		ctx.beginPath();
		ctx.arc(cx, cy, R * 0.7, 0, Math.PI * 2);
		ctx.fill();
	}

	const drawFrame = (rec, dt) => (rec.scene === "dial" ? drawDial(rec, dt) : drawPulse(rec));

	// -----------------------------------------------------------------------
	// 尺寸、锚点和视差

	function layout(rec) {
		const { el } = rec;
		const w = el.clientWidth;
		const h = el.clientHeight;
		if (!w || !h) return;
		const dpr = Math.min(window.devicePixelRatio || 1, 2);
		el.width = Math.round(w * dpr);
		el.height = Math.round(h * dpr);
		rec.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
		rec.w = w;
		rec.h = h;

		// 锚点：表盘围着手机示意图，波纹围着结尾的下载按钮
		const anchor = document.querySelector(rec.scene === "dial" ? ".phone" : ".final .btn-large");
		let center = { x: w / 2, y: h / 2 };
		let anchorW = 0;
		if (anchor) {
			const cr = el.getBoundingClientRect();
			const ar = anchor.getBoundingClientRect();
			if (ar.width && ar.height) {
				center = { x: ar.left - cr.left + ar.width / 2, y: ar.top - cr.top + ar.height / 2 };
				anchorW = ar.width;
			}
		}
		rec.center = center;
		const edge = Math.min(center.x - 18, w - center.x - 18, center.y - 18, h - center.y - 18);
		const base =
			rec.scene === "dial" ? (anchorW ? anchorW * 1.45 : w * 0.34) : Math.min(w * 0.34, 420);
		rec.R = Math.max(70, Math.min(base, edge));

		drawFrame(rec, 0);
	}

	function attachPointer(rec) {
		if (rec.scene !== "dial") return;
		const host = rec.el.parentElement;
		if (!host) return;
		host.addEventListener("pointermove", (e) => {
			const r = host.getBoundingClientRect();
			rec.pointer.x = ((e.clientX - r.left) / r.width - 0.5) * -18;
			rec.pointer.y = ((e.clientY - r.top) / r.height - 0.5) * -14;
		});
		host.addEventListener("pointerleave", () => {
			rec.pointer.x = 0;
			rec.pointer.y = 0;
		});
	}

	// -----------------------------------------------------------------------
	// 启动与循环

	const records = els.map((el, i) => {
		const rec = {
			el,
			ctx: el.getContext("2d"),
			scene: el.dataset.canvas,
			w: 0,
			h: 0,
			R: 0,
			center: { x: 0, y: 0 },
			t: i * 1700, // 两个画布错开相位
			visible: true,
			pointer: { x: 0, y: 0 },
			off: { x: 0, y: 0 },
		};
		new ResizeObserver(() => layout(rec)).observe(el);
		new IntersectionObserver(
			(entries) => {
				for (const en of entries) rec.visible = en.isIntersecting;
			},
			{ rootMargin: "120px" },
		).observe(el);
		attachPointer(rec);
		return rec;
	});

	let last = 0;
	const loop = (now) => {
		requestAnimationFrame(loop);
		if (motionQuery.matches || document.hidden) return;
		const dt = last ? Math.min(64, now - last) : 16;
		last = now;
		for (const rec of records) {
			if (!rec.w || !rec.visible) continue;
			rec.t += dt;
			drawFrame(rec, dt);
		}
	};
	requestAnimationFrame(loop);

	// 主题切换或系统深浅色变化时，换一套颜色重画
	const refreshPalette = () => {
		palette = readPalette();
		for (const rec of records) drawFrame(rec, 16);
	};
	new MutationObserver(refreshPalette).observe(document.documentElement, {
		attributes: true,
		attributeFilter: ["data-theme"],
	});
	matchMedia("(prefers-color-scheme: dark)").addEventListener("change", refreshPalette);

	// -----------------------------------------------------------------------
	// 滚动叙事区：应用图标飞入、文案交叉淡换、扣锁冲击波（3D 挂锁见 lock3d.js）

	const sceneEl = document.querySelector("[data-lock-scene]");
	if (sceneEl) {
		const sticky = sceneEl.querySelector(".scene-sticky");
		const tiles = [...sceneEl.querySelectorAll(".app-tile")];
		const lineA = sceneEl.querySelector(".scene-line-a");
		const lineB = sceneEl.querySelector(".scene-line-b");
		const ring = sceneEl.querySelector(".scene-ring");
		const clamp01 = (x) => Math.min(1, Math.max(0, x));
		const smooth = (x) => {
			const c = clamp01(x);
			return c * c * (3 - 2 * c);
		};
		// 固定的伪随机：每个图标的位置、延迟每次加载都一致
		const rnd = (i) => {
			const x = Math.sin(i * 12.9898 + 4.1414) * 43758.5453;
			return x - Math.floor(x);
		};
		let items = [];

		const progress = () => {
			const span = sceneEl.offsetHeight - innerHeight;
			if (span <= 0) return 0;
			return clamp01(-sceneEl.getBoundingClientRect().top / span);
		};

		const apply = () => {
			if (!items.length) return;
			const p = motionQuery.matches ? 1 : progress();
			const dim = smooth((p - 0.62) / 0.22); // 锁升起时应用退后变暗
			for (const it of items) {
				if (!it) continue;
				const a = clamp01((p - it.delay) / 0.28);
				const e = 1 - Math.pow(1 - a, 3);
				const inv = 1 - e;
				const scale = (0.5 + 0.5 * e) * (1 - 0.16 * dim);
				const opacity = clamp01(a * 3) * (1 - 0.84 * dim);
				it.el.style.transform = `translate(${(it.x + it.ux * it.out * inv).toFixed(1)}px, ${(it.y + it.uy * it.out * inv).toFixed(1)}px) rotate(${(it.rot + it.side * 46 * inv).toFixed(1)}deg) scale(${scale.toFixed(3)})`;
				it.el.style.opacity = opacity.toFixed(3);
			}
			lineA.style.opacity = (1 - smooth((p - 0.44) / 0.1)).toFixed(3);
			const inB = smooth((p - 0.66) / 0.1);
			lineB.style.opacity = inB.toFixed(3);
			lineB.style.transform = `translate(-50%, ${((1 - inB) * 14).toFixed(1)}px)`;
			// 扣锁瞬间的冲击波（和 lock3d.js 里锁梁闭合的时刻对齐）
			const wave = clamp01((p - 0.92) / 0.08);
			ring.style.opacity = (wave > 0 && wave < 1 ? (1 - wave) * 0.85 : 0).toFixed(3);
			ring.style.transform = `translate(-50%, -50%) scale(${(0.45 + wave * 1.35).toFixed(3)})`;
		};

		const measure = () => {
			const w = sticky.clientWidth;
			const h = sticky.clientHeight;
			if (!w || !h) return;
			const small = w < 640;
			const cols = small ? 4 : Math.max(5, Math.min(8, Math.round(w / 180)));
			const rows = small ? 5 : Math.ceil(tiles.length / cols);
			const maxTiles = Math.min(tiles.length, cols * rows);
			const usedRows = Math.ceil(maxTiles / cols);
			const gap = small ? 18 : 28;
			const size = Math.min(
				small ? 60 : 128,
				(w * 0.94 - (cols - 1) * gap) / cols,
				(h * 0.72 - (usedRows - 1) * gap) / usedRows,
			);
			const totalW = cols * size + (cols - 1) * gap;
			const totalH = usedRows * size + (usedRows - 1) * gap;
			const startX = (w - totalW) / 2;
			const startY = (h - totalH) / 2 + (small ? -8 : 14);
			items = [];
			for (let i = 0; i < tiles.length; i++) {
				const el = tiles[i];
				if (i >= maxTiles) {
					el.style.display = "none";
					items.push(null);
					continue;
				}
				el.style.display = "";
				el.style.width = `${Math.round(size)}px`;
				el.style.height = `${Math.round(size)}px`;
				const col = i % cols;
				const row = Math.floor(i / cols);
				const x = startX + col * (size + gap) + (rnd(i * 3 + 1) - 0.5) * gap * 0.8;
				const y = startY + row * (size + gap) + (rnd(i * 3 + 2) - 0.5) * gap * 0.8;
				const dx = x + size / 2 - w / 2;
				const dy = y + size / 2 - h / 2;
				const dist = Math.hypot(dx, dy) || 1;
				items.push({
					el,
					x,
					y,
					ux: dx / dist,
					uy: dy / dist,
					out: Math.max(w, h) * 0.85,
					rot: (rnd(i * 3 + 3) - 0.5) * 16,
					delay: rnd(i * 7 + 5) * 0.34,
					side: dx >= 0 ? 1 : -1,
				});
			}
			apply();
		};

		let queued = 0;
		addEventListener(
			"scroll",
			() => {
				if (queued || motionQuery.matches) return;
				queued = requestAnimationFrame(() => {
					queued = 0;
					apply();
				});
			},
			{ passive: true },
		);
		new ResizeObserver(measure).observe(sticky);
		measure();
	}
})();
