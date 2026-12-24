(() => {
	try {
		if (localStorage.getItem("applocker-lang")) return;
		const l = (navigator.languages && navigator.languages[0]) || navigator.language || "";
		if (l && !/^zh/i.test(l)) location.replace("/en/" + location.hash);
	} catch {}
})();
