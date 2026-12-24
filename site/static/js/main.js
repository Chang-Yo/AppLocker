(() => {
	const lang = document.documentElement.lang.startsWith("zh") ? "zh" : "en";

	// 记住用户手动选择的语言，之后首页不再按浏览器语言跳转。
	for (const a of document.querySelectorAll("[data-lang]")) {
		a.addEventListener("click", () => {
			try {
				localStorage.setItem("applocker-lang", a.dataset.lang);
			} catch {}
		});
	}

	// 页脚的主题开关：手动切换浅色 / 深色，选择存在本地（首屏由 theme.js 提前套上）。
	const themeToggle = document.querySelector("[data-theme-toggle]");
	if (themeToggle) {
		const root = document.documentElement;
		const isDark = () =>
			root.dataset.theme === "dark" ||
			(!root.dataset.theme && matchMedia("(prefers-color-scheme: dark)").matches);
		const sync = () => themeToggle.setAttribute("aria-checked", String(isDark()));
		sync();
		themeToggle.addEventListener("click", () => {
			const next = isDark() ? "light" : "dark";
			root.dataset.theme = next;
			try {
				localStorage.setItem("applocker-theme", next);
			} catch {}
			sync();
		});
		matchMedia("(prefers-color-scheme: dark)").addEventListener?.("change", sync);
	}

	// 页面滚动后，顶栏加一层阴影（样式见 css/layout.css 的 .site-header.scrolled）。
	const header = document.querySelector(".site-header");
	if (header) {
		const onScroll = () => header.classList.toggle("scrolled", scrollY > 8);
		addEventListener("scroll", onScroll, { passive: true });
		onScroll();
	}

	// 内容滚进视口时淡入上移（样式见 css/motion.css 的 .reveal）。
	// 用户开启“减少动态效果”或浏览器太旧时不启用，内容直接显示。
	if (!matchMedia("(prefers-reduced-motion: reduce)").matches && "IntersectionObserver" in window) {
		document.documentElement.classList.add("js");
		const groups = [
			[".section-head, .faq-head, .section-link, .compare, .req, .privacy-banner, .ticker-wrap", 0],
			[".mode, .bento-cell, .tier, .step", 60],
			[".faq details", 40],
			[".final-inner > *", 60],
			[".doc section", 0],
		];
		const observer = new IntersectionObserver(
			(entries) => {
				for (const entry of entries) {
					if (!entry.isIntersecting) continue;
					entry.target.classList.add("in");
					observer.unobserve(entry.target);
				}
			},
			{ rootMargin: "0px 0px -8% 0px", threshold: 0.05 },
		);
		for (const [selector, step] of groups) {
			const seen = new Map();
			for (const el of document.querySelectorAll(selector)) {
				el.classList.add("reveal");
				if (step) {
					const i = seen.get(el.parentElement) ?? 0;
					seen.set(el.parentElement, i + 1);
					el.style.setProperty("--reveal-delay", `${Math.min(i, 5) * step}ms`);
				}
				observer.observe(el);
			}
		}
	}

	// 指针光斑：鼠标在重点卡片、隐私横幅上移动时，把指针位置写进 --mx / --my，
	// 由 css/components.css 的 .spot::after 画出一团跟着走的光。
	if (matchMedia("(hover: hover) and (pointer: fine)").matches) {
		for (const el of document.querySelectorAll(".spot")) {
			el.addEventListener("pointermove", (e) => {
				const r = el.getBoundingClientRect();
				el.style.setProperty("--mx", `${(((e.clientX - r.left) / r.width) * 100).toFixed(1)}%`);
				el.style.setProperty("--my", `${(((e.clientY - r.top) / r.height) * 100).toFixed(1)}%`);
			});
		}
	}

	// 首屏手机示意图里的倒计时。
	const countdown = document.querySelector("[data-countdown]");
	if (countdown && !matchMedia("(prefers-reduced-motion: reduce)").matches) {
		let left = Number(countdown.dataset.countdown);
		const pad = (n) => String(n).padStart(2, "0");
		setInterval(() => {
			left = left > 0 ? left - 1 : Number(countdown.dataset.countdown);
			countdown.textContent = `${pad(Math.floor(left / 3600))}:${pad(Math.floor(left / 60) % 60)}:${pad(left % 60)}`;
		}, 1000);
	}

	// 用最新版本信息更新下载按钮和说明。读不到时保留页面里的默认内容。
	const releases = document.querySelectorAll("[data-release]");
	if (releases.length) {
		fetch("/download/latest.json", { headers: { Accept: "application/json" } })
			.then((r) => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
			.then((m) => {
				if (!m.version || !m.file) return;
				for (const a of document.querySelectorAll("[data-download]")) a.href = `/download/${m.file}`;
				const size = m.size ? `${Math.max(1, Math.round(m.size / 1048576))} MB` : "";
				for (const el of releases) {
					el.textContent = el.dataset.template
						.replace(size ? "{size}" : "{size} · ", size)
						.replace("{version}", m.version);
				}
			})
			.catch(() => {});
	}

	// 代码块的复制按钮。
	const labels = { zh: ["复制", "已复制"], en: ["Copy", "Copied"] }[lang];
	for (const pre of document.querySelectorAll(".doc pre")) {
		const button = document.createElement("button");
		button.type = "button";
		button.className = "copy";
		button.textContent = labels[0];
		button.addEventListener("click", async () => {
			try {
				await navigator.clipboard.writeText(pre.querySelector("code").innerText.trim());
				button.textContent = labels[1];
				setTimeout(() => (button.textContent = labels[0]), 1600);
			} catch {}
		});
		pre.append(button);
	}
})();
