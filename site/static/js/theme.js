// 在首屏渲染前套上用户手动选过的主题（页脚开关），避免先闪一下错误的颜色。
// 没选过时不设置，交给 CSS 的 prefers-color-scheme 跟随系统。
(() => {
	try {
		const theme = localStorage.getItem("applocker-theme");
		if (theme === "dark" || theme === "light") document.documentElement.dataset.theme = theme;
	} catch {}
})();
