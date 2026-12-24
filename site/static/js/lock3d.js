// 滚动叙事区里的 3D 挂锁（three.js）：
// 随着页面向下滚动，挂锁从画面下方升到正中，继续滚动锁梁加速扣合、锁孔闪一下。
// 几何全部程序化生成（圆角锁身 + U 形锁梁 + 黄色锁孔），延续品牌蓝黄配色。
// 构建时 scripts/build.ts 会把下面这行的 "three" 换成带哈希的本地 three.js 模块。
import * as THREE from "three";

const sceneEl = document.querySelector("[data-lock-scene]");
if (sceneEl) setup(sceneEl);

function setup(sceneEl) {
	const canvas = sceneEl.querySelector("[data-lock-scene-canvas]");
	const reduceQuery = matchMedia("(prefers-reduced-motion: reduce)");

	let renderer;
	try {
		renderer = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: true, powerPreference: "high-performance" });
	} catch {
		sceneEl.classList.add("is-static");
		return;
	}
	renderer.setClearColor(0x000000, 0);
	renderer.toneMapping = THREE.ACESFilmicToneMapping;
	renderer.toneMappingExposure = 1.15;

	const scene = new THREE.Scene();
	const camera = new THREE.PerspectiveCamera(30, 1, 0.1, 40);
	camera.position.set(0, 0.2, 6.8);

	const rig = new THREE.Group();
	scene.add(rig);
	const lock = new THREE.Group();
	lock.position.y = -0.35;
	rig.add(lock);

	// ---------------------------------------------------------------------
	// 建模：圆角锁身 + U 形锁梁（可抬起转开） + 黄色锁孔
	const roundedRect = (w, h, r) => {
		const s = new THREE.Shape();
		const x = -w / 2;
		const y = -h / 2;
		s.moveTo(x + r, y);
		s.lineTo(x + w - r, y);
		s.quadraticCurveTo(x + w, y, x + w, y + r);
		s.lineTo(x + w, y + h - r);
		s.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
		s.lineTo(x + r, y + h);
		s.quadraticCurveTo(x, y + h, x, y + h - r);
		s.lineTo(x, y + r);
		s.quadraticCurveTo(x, y, x + r, y);
		return s;
	};

	const bodyGeo = new THREE.ExtrudeGeometry(roundedRect(1.72, 1.42, 0.34), {
		depth: 0.56,
		bevelEnabled: true,
		bevelThickness: 0.1,
		bevelSize: 0.1,
		bevelSegments: 5,
		curveSegments: 16,
	});
	bodyGeo.translate(0, 0, -0.28);
	const bodyMat = new THREE.MeshPhysicalMaterial({
		color: 0x1a73e8,
		roughness: 0.34,
		metalness: 0.12,
		clearcoat: 0.7,
		clearcoatRoughness: 0.22,
	});
	lock.add(new THREE.Mesh(bodyGeo, bodyMat));

	// 锁梁：一条从右腿底部出发、绕过顶部到左腿底部的曲线
	class ShackleCurve extends THREE.Curve {
		getPoint(t, target = new THREE.Vector3()) {
			if (t < 0.25) return target.set(0.46, 0.72 + (t / 0.25) * 0.56, 0);
			if (t < 0.75) {
				const a = Math.PI * ((t - 0.25) / 0.5);
				return target.set(Math.cos(a) * 0.46, 1.28 + Math.sin(a) * 0.46, 0);
			}
			const k = (t - 0.75) / 0.25;
			return target.set(-0.46, 1.28 - k * 0.56, 0);
		}
	}
	const shackleGeo = new THREE.TubeGeometry(new ShackleCurve(), 64, 0.14, 20, false);
	shackleGeo.translate(-0.46, -0.72, 0); // 以右腿底部为旋转轴心
	const shackleMat = new THREE.MeshPhysicalMaterial({
		color: 0x1967d2,
		roughness: 0.3,
		metalness: 0.68,
		clearcoat: 0.6,
		clearcoatRoughness: 0.2,
	});
	const shacklePivot = new THREE.Group();
	shacklePivot.position.set(0.46, 0.72, 0);
	shacklePivot.add(new THREE.Mesh(shackleGeo, shackleMat));
	lock.add(shacklePivot);

	// 锁孔：圆 + 梯形，黄色发光
	const khMat = new THREE.MeshStandardMaterial({
		color: 0xfbbc04,
		emissive: 0xfbbc04,
		emissiveIntensity: 0.5,
		roughness: 0.45,
		metalness: 0.1,
	});
	const keyhole = new THREE.Group();
	const circleGeo = new THREE.ShapeGeometry(new THREE.Shape().absarc(0, 0, 0.16, 0, Math.PI * 2, false), 28);
	circleGeo.translate(0, 0.1, 0);
	const stem = new THREE.Shape();
	stem.moveTo(-0.065, 0.04);
	stem.lineTo(0.065, 0.04);
	stem.lineTo(0.115, -0.22);
	stem.lineTo(-0.115, -0.22);
	stem.closePath();
	keyhole.add(new THREE.Mesh(circleGeo, khMat), new THREE.Mesh(new THREE.ShapeGeometry(stem), khMat));
	keyhole.position.set(0, -0.16, 0.392);
	lock.add(keyhole);

	// 灯光：主光 + 蓝色轮廓光 + 一点黄色暖光打底
	scene.add(new THREE.HemisphereLight(0xffffff, 0x8899bb, 1.1));
	const keyLight = new THREE.DirectionalLight(0xffffff, 2.6);
	keyLight.position.set(3.2, 4.2, 5);
	scene.add(keyLight);
	const rimLight = new THREE.DirectionalLight(0x8ab4f8, 1.6);
	rimLight.position.set(-4, 1.5, -3);
	scene.add(rimLight);
	const warmLight = new THREE.PointLight(0xfbbc04, 14, 9);
	warmLight.position.set(-3.2, -2.2, 2.6);
	scene.add(warmLight);

	// ---------------------------------------------------------------------
	// 滚动驱动的姿态（与 canvas.js 的进度分段对齐）：
	//   0.56 → 0.86  从下方升到正中并转正
	//   0.86 → 0.92  锁梁加速扣合
	//   0.91 → 1.0   锁孔爆闪、锁身一弹，之后轻微悬浮
	// 升起前挂锁藏在画面下方多远：按相机距离算，保证任何宽高比下都完全在画外
	let riseFrom = -4.4;
	const pose = (p, t) => {
		const riseT = Math.min(1, Math.max(0, (p - 0.56) / 0.3));
		const rise = 1 - Math.pow(1 - riseT, 3);
		const idle = p > 0.92 && !reduceQuery.matches;
		rig.position.y = riseFrom * (1 - rise) + (idle ? Math.sin(t * 1.1) * 0.03 : 0);
		rig.rotation.y = 0.95 - 1.1 * rise + (idle ? Math.sin(t * 0.5) * 0.07 : 0);
		rig.rotation.x = 0.3 - 0.22 * rise;

		const closeT = Math.min(1, Math.max(0, (p - 0.86) / 0.06));
		const open = 1 - closeT * closeT; // 前慢后快，最后一刻"咔哒"扣上
		shacklePivot.position.y = 0.72 + open * 0.32;
		shacklePivot.rotation.y = open * 0.95;
		shacklePivot.rotation.z = -open * 0.06;

		const flash = p < 0.91 ? 0 : p < 0.94 ? (p - 0.91) / 0.03 : Math.max(0, 1 - (p - 0.94) / 0.06);
		const scale = 0.8 * (1 + flash * 0.035);
		rig.scale.set(scale, scale, scale);
		khMat.emissiveIntensity = 0.5 + flash * 1.9 + (p < 0.86 ? 0.15 : 0);
	};

	const progress = () => {
		const span = sceneEl.offsetHeight - innerHeight;
		if (span <= 0) return 0;
		const p = -sceneEl.getBoundingClientRect().top / span;
		return Math.min(1, Math.max(0, p));
	};

	const drawStatic = () => {
		pose(1, 0);
		renderer.render(scene, camera);
	};

	const resize = () => {
		const w = canvas.clientWidth;
		const h = canvas.clientHeight;
		if (!w || !h) return;
		renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
		renderer.setSize(w, h, false);
		const aspect = w / h;
		camera.aspect = aspect;
		// 竖屏时相机往后退一点，保证整把锁都在画面里
		camera.position.z = Math.max(6.8, 1.25 / (Math.tan((30 * Math.PI) / 360) * aspect));
		camera.updateProjectionMatrix();
		riseFrom = -(camera.position.z * Math.tan((30 * Math.PI) / 360) + 2.6);
		if (reduceQuery.matches) drawStatic();
	};

	let visible = true;
	new IntersectionObserver(
		(entries) => {
			for (const en of entries) visible = en.isIntersecting;
		},
		{ rootMargin: "120px" },
	).observe(sceneEl);

	let last = 0;
	let clock = 0;
	const loop = (now) => {
		requestAnimationFrame(loop);
		if (reduceQuery.matches || document.hidden || !visible) {
			last = 0;
			return;
		}
		const dt = last ? Math.min(0.05, (now - last) / 1000) : 0.016;
		last = now;
		clock += dt;
		pose(progress(), clock);
		renderer.render(scene, camera);
	};

	new ResizeObserver(resize).observe(canvas);
	resize();
	requestAnimationFrame(loop);
}
