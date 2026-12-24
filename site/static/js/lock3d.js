// 首屏的 3D 挂锁（three.js）：程序化建模，可拖动旋转、点击开合。
// 构建时 scripts/build.ts 会把下面这行的 "three" 换成带哈希的本地 three.js 模块。
import * as THREE from "three";

const stage = document.querySelector("[data-lock-stage]");
if (stage) setup(stage);

function setup(stage) {
	const canvas = stage.querySelector(".lock-canvas");
	const reduceQuery = matchMedia("(prefers-reduced-motion: reduce)");

	let renderer;
	try {
		renderer = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: true, powerPreference: "high-performance" });
	} catch {
		stage.classList.add("is-static");
		return;
	}
	renderer.setClearColor(0x000000, 0);
	renderer.toneMapping = THREE.ACESFilmicToneMapping;
	renderer.toneMappingExposure = 1.15;

	const scene = new THREE.Scene();
	const camera = new THREE.PerspectiveCamera(30, 1, 0.1, 40);
	camera.position.set(0, 0.2, 6.8);

	// ---------------------------------------------------------------------
	// 建模：圆角锁身 + U 形锁梁（可抬起转开） + 黄色锁孔
	const rig = new THREE.Group();
	scene.add(rig);
	const lock = new THREE.Group();
	lock.position.y = -0.12;
	rig.add(lock);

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
	// 交互状态
	const S = {
		yaw: -0.35,
		yawVel: 0,
		tilt: 0.12,
		tiltTarget: 0.12,
		open: 0,
		openVel: 0,
		locked: true,
		flash: 0,
		t: 0,
		drag: { down: false, id: -1, x: 0, y: 0, moved: 0, suppressClick: false },
	};

	stage.setAttribute("aria-pressed", "true");
	const setLocked = (locked) => {
		S.locked = locked;
		stage.setAttribute("aria-pressed", String(locked));
		S.flash = 1;
	};

	stage.addEventListener("pointerdown", (e) => {
		if (e.button !== undefined && e.button !== 0) return;
		S.drag.down = true;
		S.drag.id = e.pointerId;
		S.drag.x = e.clientX;
		S.drag.y = e.clientY;
		S.drag.moved = 0;
		S.drag.suppressClick = false;
		S.yawVel = 0;
		try {
			stage.setPointerCapture(e.pointerId);
		} catch {}
	});
	stage.addEventListener("pointermove", (e) => {
		if (!S.drag.down || e.pointerId !== S.drag.id) return;
		const dx = e.clientX - S.drag.x;
		const dy = e.clientY - S.drag.y;
		S.drag.x = e.clientX;
		S.drag.y = e.clientY;
		S.drag.moved += Math.abs(dx) + Math.abs(dy);
		if (S.drag.moved > 8) S.drag.suppressClick = true;
		S.yaw += dx * 0.008;
		S.yawVel = dx * 0.008 * 60; // 释放后的惯性
		S.tiltTarget = Math.max(-0.55, Math.min(0.8, S.tiltTarget + dy * 0.004));
	});
	const endDrag = (e) => {
		if (!S.drag.down || (e.pointerId !== undefined && e.pointerId !== S.drag.id)) return;
		S.drag.down = false;
		try {
			stage.releasePointerCapture(S.drag.id);
		} catch {}
	};
	stage.addEventListener("pointerup", endDrag);
	stage.addEventListener("pointercancel", endDrag);
	// 点按（没怎么拖动）切换开合；键盘回车/空格也会触发 click
	stage.addEventListener("click", () => {
		if (S.drag.suppressClick) {
			S.drag.suppressClick = false;
			return;
		}
		setLocked(!S.locked);
	});

	// ---------------------------------------------------------------------
	// 尺寸与循环
	const resize = () => {
		const w = stage.clientWidth;
		const h = stage.clientHeight;
		if (!w || !h) return;
		renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
		renderer.setSize(w, h, false);
		camera.aspect = w / h;
		camera.updateProjectionMatrix();
	};
	new ResizeObserver(resize).observe(stage);
	resize();

	let visible = true;
	new IntersectionObserver(
		(entries) => {
			for (const en of entries) visible = en.isIntersecting;
		},
		{ rootMargin: "80px" },
	).observe(stage);

	let last = 0;
	const update = (dt) => {
		const reduce = reduceQuery.matches;
		S.t += dt;

		if (!reduce) {
			if (!S.drag.down) {
				S.yaw += S.yawVel * dt; // 惯性
				S.yawVel *= Math.exp(-dt * 2.6);
				S.yaw += 0.22 * dt; // 缓慢自转
			}
		}
		S.tilt += (S.tiltTarget - S.tilt) * Math.min(1, dt * 7);
		rig.rotation.y = S.yaw;
		rig.rotation.x = S.tilt;
		if (!reduce) {
			rig.position.y = Math.sin(S.t * 1.1) * 0.045;
			rig.rotation.z = Math.sin(S.t * 0.7) * 0.015;
		}

		// 锁梁开合：带一点回弹的弹簧；减少动态效果时直接切换
		const target = S.locked ? 0 : 1;
		if (reduce) {
			S.open = target;
			S.openVel = 0;
		} else {
			const acc = (target - S.open) * 90 - S.openVel * 13;
			S.openVel += acc * dt;
			S.open += S.openVel * dt;
			S.open = Math.max(-0.08, Math.min(1.12, S.open));
		}
		shacklePivot.position.y = 0.72 + S.open * 0.32;
		shacklePivot.rotation.y = S.open * 0.95;
		shacklePivot.rotation.z = -S.open * 0.06;

		// 切换瞬间：锁孔亮一下，锁身轻轻一弹
		S.flash *= Math.exp(-dt * 4.2);
		khMat.emissiveIntensity = 0.5 + S.flash * 1.9 + (S.locked ? 0 : 0.25);
		const pulse = 1 + S.flash * 0.025;
		rig.scale.set(pulse, pulse, pulse);
	};

	const loop = (now) => {
		requestAnimationFrame(loop);
		if (document.hidden || !visible) {
			last = 0;
			return;
		}
		const dt = last ? Math.min(0.05, (now - last) / 1000) : 0.016;
		last = now;
		update(dt);
		renderer.render(scene, camera);
	};
	requestAnimationFrame(loop);
}
