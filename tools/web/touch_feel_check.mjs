// The touch look's feel on an emulated phone (docs/WEB_DEMO.md, "Touch look"): two fingers by
// CDP (Input.dispatchTouchEvent), the left thumb on the move stick and a right finger dragging to
// look, in the first training heist. Reads the view's yaw from the page (window.__echoLook, set by
// scripts/touch_controls.gd under ?stats) and prints the turn per CSS px of the look finger:
//   alone, stick idle, stick moving, stick lifted mid-drag, look finger first, a fast swipe
//   through dropped frames (catch-up), and the stick alone (must not turn the view at all).
// Every case must give the same turn per px (within 3 %), and the stick alone 0.
//   python tools/web/serve.py build/web_demo 8061      (in another shell)
//   node tools/web/touch_feel_check.mjs [url] [W] [H] [dpr] [out_dir]
// ECHO_PORT: the browser's debug port (default 9351).
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { js, sleep, close } from './cdp.mjs';
import { phone, bootToTitle, touch, tap, lastState, look, shot } from './phone_boot.mjs';

const base = process.argv[2] || 'http://127.0.0.1:8061/';
const W = Number(process.argv[3] || 844), H = Number(process.argv[4] || 390), DPR = Number(process.argv[5] || 2);
const out = process.argv[6] || 'build/touch_feel';
mkdirSync(out, { recursive: true });
const b = await phone('feel', W, H, DPR);
let ok = true;
const STICK = [12 + 28 + 56, H - 124 - 56];      // the stick's resting centre (TouchLayout.stick)
const L0 = [Math.round(W * 0.5), Math.round(H * 0.4)];    // the look finger's start: clear of every button
// the Training job card on the title (hud.gd _title_compact): a phone's grid sits beside the
// menu, a tablet's (4:3 to 16:10) lower right
const CARD = W / H > 1.8 ? [Math.round(W * 0.545), Math.round(H * 0.31)] : [Math.round(W * 0.704), Math.round(H * 0.656)];
const wrap = (a) => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };

async function waitState(st, ms) {
	const t0 = Date.now();
	while (Date.now() - t0 < ms) { if (lastState(b) === st || (await look(b)).state === st) return true; await sleep(1000); }
	return false;
}

// one case: the look finger moves `steps` x `dx` px; the stick finger does `stick` ('none' |
// 'idle' | 'move' | 'lift' | 'first'); `gap` ms between events. Returns yaw rad per CSS px.
async function run(name, stick, steps = 10, dx = 12, gap = 40) {
	const y0 = (await look(b)).yaw;
	const S = 0, LK = 1;
	let sp = [...STICK], lp = [...L0];
	const pts = (withStick, withLook) => [...(withStick ? [[S, sp[0], sp[1]]] : []), ...(withLook ? [[LK, lp[0], lp[1]]] : [])];
	let stickDown = stick !== 'none';
	if (stick === 'first') {      // the look finger first, then the stick
		await touch(b, 'touchStart', [[LK, lp[0], lp[1]]]); await sleep(gap);
		await touch(b, 'touchStart', pts(true, true)); await sleep(gap);
	} else if (stickDown) {
		await touch(b, 'touchStart', [[S, sp[0], sp[1]]]); await sleep(gap);
		await touch(b, 'touchStart', pts(true, true)); await sleep(gap);
	} else {
		await touch(b, 'touchStart', [[LK, lp[0], lp[1]]]); await sleep(gap);
	}
	for (let i = 0; i < steps; i++) {
		// (the stick lifts, the look finger stays: CDP's touchEnd ends every finger, so a touchMove
		// without the stick finger, which CDP turns into the stick's own touchend)
		if (stick === 'lift' && i === Math.floor(steps / 2)) { stickDown = false; await touch(b, 'touchMove', pts(false, true)); await sleep(gap); }
		lp = [lp[0] + dx, lp[1]];
		if (stick === 'move' || stick === 'first') sp = [sp[0], sp[1] - 6];
		await touch(b, 'touchMove', pts(stickDown, true));
		if (gap) await sleep(gap);
	}
	await sleep(300);
	await touch(b, 'touchEnd', []);
	await sleep(500);
	const y1 = (await look(b)).yaw;
	const rate = wrap(y1 - y0) / (steps * dx);
	console.log(`${name.padEnd(28)} yaw ${(wrap(y1 - y0) * 180 / Math.PI).toFixed(1)} deg over ${steps * dx} px: ${(rate * 1000).toFixed(3)} mrad/px`);
	return rate;
}

try {
	await bootToTitle(b, base);
	await shot(b, join(out, 'title.png'));
	for (let i = 0; i < 6 && !await waitState('BRIEFING', 1); i++) { if ((await look(b)).ask) { await tap(b, Math.round(W / 2 + 117), Math.round(H / 2 + 72)); await sleep(1500); } await tap(b, ...CARD); await waitState('BRIEFING', 8000); }   // the Training card: plays it
	if (!await waitState('BRIEFING', 60000)) { await shot(b, join(out, 'no_briefing.png')); throw new Error(`no briefing (${JSON.stringify(await look(b))})`); }
	for (let i = 0; i < 12 && !await waitState('PLAYING', 1); i++) { await tap(b, 210, H - 83); await sleep(4000); }
	if (!await waitState('PLAYING', 20000)) throw new Error('not playing');
	await sleep(3000);
	const view = await js(b, "(()=>{const c=document.getElementById('canvas');return [c.width,c.height,c.clientWidth,c.clientHeight,devicePixelRatio].join(' ')})()");
	console.log(`screen ${W} x ${H} CSS px at dpr ${DPR}: canvas ${view}`);
	await shot(b, join(out, `heist_${W}x${H}.png`));
	const r = {};
	r.alone = await run('look alone', 'none');
	r.idle = await run('stick held still', 'idle');
	r.move = await run('stick moving', 'move');
	r.lift = await run('stick lifted mid-drag', 'lift');
	r.first = await run('look finger first', 'first');
	r.fast = await run('fast swipe (no frame gaps)', 'none', 10, 40, 0);
	// dropped frames: the page's CPU slowed 8x while the finger moves fast (the browser sends fewer, longer steps)
	await (await import('./cdp.mjs')).send(b, 'Emulation.setCPUThrottlingRate', { rate: 8 });
	r.hitch = await run('long steps, 8x slow CPU', 'move', 4, 100, 4);
	await (await import('./cdp.mjs')).send(b, 'Emulation.setCPUThrottlingRate', { rate: 1 });
	await sleep(1500);
	// the stick alone: the view must not turn
	const y0 = (await look(b)).yaw;
	let sp = [...STICK];
	await touch(b, 'touchStart', [[0, sp[0], sp[1]]]);
	for (let i = 0; i < 10; i++) { sp = [sp[0] + 4, sp[1] - 5]; await touch(b, 'touchMove', [[0, sp[0], sp[1]]]); await sleep(40); }
	await touch(b, 'touchEnd', []);
	await sleep(500);
	const stickTurn = Math.abs(wrap((await look(b)).yaw - y0));
	console.log(`stick alone: the view turned ${(stickTurn * 180 / Math.PI).toFixed(2)} deg`);
	const ref = r.alone;
	for (const [k, v] of Object.entries(r)) if (!(Math.abs(v - ref) <= Math.abs(ref) * 0.03)) { ok = false; console.log(`MISMATCH ${k}: ${(v * 1000).toFixed(3)} vs ${(ref * 1000).toFixed(3)} mrad/px`); }
	if (stickTurn > 0.001) { ok = false; console.log('the stick turned the view'); }
	const half = (W / 2) * ref * 180 / Math.PI;
	console.log(`a swipe across the right half (${W / 2} CSS px) turns ${half.toFixed(0)} deg at Touch look speed 1.0`);
} catch (e) {
	ok = false;
	console.log('FAILED', e.message);
	console.log(b.logs.slice(-20).join('\n'));
} finally {
	console.log(ok ? 'TOUCH FEEL PASSED' : 'TOUCH FEEL FAILED');
	close(b);
	setTimeout(() => process.exit(ok ? 0 : 1), 2000);
}
