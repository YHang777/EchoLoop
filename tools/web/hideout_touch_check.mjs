// The walkable hideout on an emulated phone (docs/WEB_DEMO.md, "Touch in the walkable hideout"):
// opened from the title's "Jobs & hideout" row with ?hideout=walk (the phone's default is set in
// scripts/settings.gd WEB_TOUCH), then by CDP touch: the move stick walks the egg, a right-side
// drag turns the view (LOOK_K a CSS px, as in a heist), the Menu button opens the hideout's tabs
// and the corner Back steps back to the room, then to the title. Logs the room's frame rate
// standing and walking ([stats] lines) beside the title's. Taps aim at what the game reports
// (window.__echoUi under ?stats, scripts/touch_controls.gd).
//   python tools/web/serve.py build/web_demo 8061      (in another shell)
//   node tools/web/hideout_touch_check.mjs [url] [W] [H] [dpr] [out_dir]
// ECHO_PORT: the browser's debug port (default 9351). ECHO_THROTTLE: CPU slowdown (default 1).
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { send, js, sleep, close } from './cdp.mjs';
import { GLPROG_SRC, drainCap } from './glprog.mjs';
import { phone, bootToTitle, touch, tap, shot, ui, where, tapUi, mid, ctr } from './phone_boot.mjs';

const base = process.argv[2] || 'http://127.0.0.1:8061/';
const W = Number(process.argv[3] || 844), H = Number(process.argv[4] || 390), DPR = Number(process.argv[5] || 2);
const out = process.argv[6] || 'build/hideout_touch';
mkdirSync(out, { recursive: true });
const b = await phone('hwtouch', W, H, DPR);
// ECHO_GLSRC=1: every program the run links, with its scene (out_dir/shader_src.json, for
// tools/web/shader_manifest.mjs: the room's programs go in the phone list's "hideout" group)
const CAP = process.env.ECHO_GLSRC === '1' ? [] : null;
let capTimer = null;
if (CAP) {
	await send(b, 'Page.addScriptToEvaluateOnNewDocument', { source: 'window.__glpCap = 1;' + GLPROG_SRC });
	capTimer = setInterval(() => { drainCap(js, b, CAP).catch(() => {}); }, 1000);
}
let ok = true;
const check = (name, pass, info = '') => { ok = ok && pass; console.log(`${pass ? 'PASS' : 'FAIL'}  ${name}${info ? '  ' + info : ''}`); };
const wrap = (a) => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };
const walk = async () => ((await ui(b)).u || {}).walk || null;
// average fps and 1 % low from the [stats] ft lines (every frame's time, ms) logged since l0
function fps(l0) {
	const ft = b.logs.slice(l0).filter((x) => x.includes('[stats] ft ')).flatMap((x) => x.split(' ').slice(3).map(Number)).filter((v) => v > 0);
	if (!ft.length) return 'no stats lines';
	const avg = 1000 * ft.length / ft.reduce((a, c) => a + c, 0);
	const s = [...ft].sort((a, c) => c - a);
	const low = s.slice(0, Math.max(1, Math.floor(s.length / 100)));
	return `${avg.toFixed(1)} fps avg, 1 % low ${(1000 * low.length / low.reduce((a, c) => a + c, 0)).toFixed(1)} (${ft.length} frames)`;
}

try {
	const thr = Number(process.env.ECHO_THROTTLE || 1);
	if (thr > 1) await send(b, 'Emulation.setCPUThrottlingRate', { rate: thr });
	await bootToTitle(b, base, null, '&hideout=walk');
	let l0 = b.logs.length;
	await sleep(6000);
	console.log(`title: ${fps(l0)}`);
	await tapUi(b, 'Jobs & hideout', (u, q) => u.state === 'TITLE' && mid(q, (u.title || {})['Jobs & hideout']));
	let w = null;
	for (let i = 0; i < 40 && !(w = await walk()); i++) await sleep(500);
	check('the walkable hideout opens from the title', !!w, JSON.stringify(w));
	if (!w) throw new Error('no walkable hideout');
	for (let i = 0; i < 20 && (await walk()).mode !== 'walk'; i++) await sleep(500);
	// the first visit's warm-up runs behind the curtain (scripts/hideout_world.gd): measure from
	// when it lifts, and skip one [stats] ft batch (flushed every 2 s: it still holds curtain frames)
	for (let i = 0; i < 120 && (await walk()).curtain !== false; i++) await sleep(500);
	await sleep(2500);
	await shot(b, join(out, `walk_${W}x${H}.png`));
	const u0 = (await ui(b)).u;
	check('the hideout touch buttons are up (Use, Run, Menu, Emote, View)', ['p1_use', 'p1_sprint', 'p1_tablet', 'p1_emote', 'p1_camera'].every((k) => (u0.touch || {})[k]), Object.keys(u0.touch || {}).join(' '));
	l0 = b.logs.length;
	await sleep(8000);
	console.log(`hideout standing: ${fps(l0)}`);
	// the look: a right-side drag of 120 CSS px
	const q = await ui(b);
	const L = [Math.round(W * 0.55), Math.round(H * 0.4)];
	let y0 = (await walk()).yaw;
	await touch(b, 'touchStart', [[1, L[0], L[1]]]); await sleep(40);
	for (let i = 1; i <= 10; i++) { await touch(b, 'touchMove', [[1, L[0] + 12 * i, L[1]]]); await sleep(40); }
	await sleep(300); await touch(b, 'touchEnd', []); await sleep(600);
	let y1 = (await walk()).yaw;
	const rate = -wrap(y1 - y0) / 120;
	check(`a look drag turns the view (${(rate * 1000).toFixed(2)} mrad / CSS px; a heist's default 4.29)`, Math.abs(rate - 0.0043) < 0.0006);
	// the stick: push up for 2.5 s (twice: the second walk is the warm one, its shaders compiled)
	const st = ctr(q, q.u.stick);
	for (const pass of ['first', 'second']) {
		const p0 = (await walk()).pos;
		l0 = b.logs.length;
		await touch(b, 'touchStart', [[0, st[0], st[1]]]); await sleep(60);
		for (let i = 1; i <= 6; i++) { await touch(b, 'touchMove', [[0, st[0], st[1] - 8 * i]]); await sleep(30); }
		for (let i = 0; i < 25; i++) { await touch(b, 'touchMove', [[0, st[0] + (i % 2), st[1] - 48]]); await sleep(100); }
		if (pass === 'first') await shot(b, join(out, `walking_${W}x${H}.png`));
		await touch(b, 'touchEnd', []); await sleep(800);
		const p1 = (await walk()).pos;
		const moved = Math.hypot(p1[0] - p0[0], p1[1] - p0[1]);
		if (pass === 'first') check(`the stick walks the egg (${moved.toFixed(2)} m)`, moved > 1.0, `${p0} -> ${p1}`);
		console.log(`hideout walking (${pass} walk, ${moved.toFixed(1)} m): ${fps(l0)}`);
		// turn for the second walk (a right-side look drag of 320 px: ~79 degrees; the left half is the stick's)
		await touch(b, 'touchStart', [[1, L[0], L[1]]]); await sleep(40);
		for (let i = 1; i <= 20; i++) { await touch(b, 'touchMove', [[1, L[0] + 16 * i, L[1]]]); await sleep(40); }
		await touch(b, 'touchEnd', []); await sleep(600);
	}
	l0 = b.logs.length;
	await sleep(8000);
	console.log(`hideout standing, warm: ${fps(l0)}`);
	// Menu: the hideout's tabs, then Back to the room, Back to the title
	await tapUi(b, 'Menu', (u, qq) => ctr(qq, (u.touch || {}).p1_tablet));
	let hm = null;
	for (let i = 0; i < 16 && !(hm = ((await ui(b)).u || {}).hideout); i++) await sleep(500);
	check('Menu opens the hideout tabs', !!hm);
	await shot(b, join(out, `menu_${W}x${H}.png`));
	await tapUi(b, 'Back', (u, qq) => mid(qq, u.back));
	await where(b, (u) => !u.hideout && u.walk && u.walk.mode === 'walk' && [0, 0], 10000);    // (the camera eases back out)
	const back1 = (await ui(b)).u;
	check('Back closes the tabs, back in the room', !back1.hideout && !!back1.walk && back1.walk.mode === 'walk', JSON.stringify(back1.walk));
	// the corner button sits top left while walking (the stick owns the bottom left)
	const cb = (await ui(b)).u.back || [];
	check('the corner Menu button is top left while walking', cb.length >= 4 && cb[1] < H * 0.3 && cb[0] < W * 0.3, JSON.stringify(cb));
	await tapUi(b, 'Menu', (u, qq) => mid(qq, u.back));
	const em = await where(b, (u) => u.esc && u.esc.leave && [0, 0], 8000);
	check('Menu opens the menu (Resume, Settings, Back to title)', !!em, JSON.stringify(((await ui(b)).u || {}).esc || {}));
	await shot(b, join(out, `esc_menu_${W}x${H}.png`));
	await tapUi(b, 'Back to title', (u, qq) => u.esc && mid(qq, u.esc.leave));
	await sleep(2500);
	const back2 = (await ui(b)).u;
	check('Back to title leaves for the title', !back2.walk && back2.state === 'TITLE');
} catch (e) {
	ok = false;
	console.log('ERROR', e.message);
	await shot(b, join(out, 'error.png'));
} finally {
	try { writeFileSync(join(out, 'log.txt'), b.logs.join('\n')); } catch (e) {}
	if (CAP) {
		clearInterval(capTimer);
		try { await drainCap(js, b, CAP); } catch (e) {}
		writeFileSync(join(out, 'shader_src.json'), JSON.stringify(CAP));
		console.log('shader sources:', CAP.length);
	}
	console.log(ok ? 'HIDEOUT TOUCH CHECK PASS' : 'HIDEOUT TOUCH CHECK FAIL');
	close(b);
	process.exit(ok ? 0 : 1);
}
