// Shared by the phone checks (touch_feel_check.mjs, touch_back_check.mjs): an emulated touch
// phone (headless Chrome, CDP touch events), the page opened with ?stats, the intro skipped and
// the first-launch guide question answered Skip, so the title is up and takes taps.
import { launch, send, js, waitFor, sleep } from './cdp.mjs';

export const UA = 'Mozilla/5.0 (Linux; Android 15; Pixel 9 Pro) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

export async function phone(name, W, H, dpr = 2) {
	const b = await launch(Number(process.env.ECHO_PORT || 9351), name);
	if (b.attached) {     // a real phone (ECHO_ATTACH): its own screen, touch and user agent
		const v = await js(b, '[innerWidth, innerHeight]');
		b.W = v ? v[0] : W; b.H = v ? v[1] : H;
		return b;
	}
	await send(b, 'Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: dpr, mobile: true,
		screenOrientation: W > H ? { type: 'landscapePrimary', angle: 90 } : { type: 'portraitPrimary', angle: 0 } });
	await send(b, 'Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
	await send(b, 'Emulation.setUserAgentOverride', { userAgent: UA, platform: 'Linux armv8l' });
	b.W = W; b.H = H;
	return b;
}

// one touch event with every finger now down: [[id, x, y], ...]
export const touch = (b, type, pts) => send(b, 'Input.dispatchTouchEvent', { type, touchPoints: pts.map(([id, x, y]) => ({ x, y, id })) });

export async function tap(b, x, y, hold = 90) {
	await touch(b, 'touchStart', [[0, x, y]]);
	await sleep(hold);
	await touch(b, 'touchEnd', []);
	await sleep(500);
}

// the game's last [stats] state line ("[stats] TITLE fps 60 ...")
export const lastState = (b) => { const l = b.logs.filter((x) => x.includes('[stats]') && x.includes(' fps ')).pop() || ''; return (l.match(/\[stats\] (\w+) fps/) || [])[1] || ''; };

// window.__echoLook (touch_controls.gd under ?stats): {yaw, pitch, state, chip, ask}
export async function look(b) {
	const s = await js(b, 'window.__echoLook || null');
	return s || { yaw: NaN, pitch: NaN, state: '', chip: '', ask: false };
}

// Opens base?stats, presses the splash's start, skips the intro (a held finger), answers the
// guide question Skip. Returns when the title takes taps.
export async function bootToTitle(b, base, beforeSkip = null, query = '') {
	await send(b, 'Page.navigate', { url: base + '?stats' + query });
	if (!await waitFor(b, "getComputedStyle(document.getElementById('start')||document.body).display==='block'", 240000)) throw new Error('no start button');
	const r = await js(b, "(()=>{const e=document.getElementById('start').getBoundingClientRect();return [e.x+e.width/2,e.y+e.height/2]})()");
	// ECHO_SPLASH_MS: time on the splash before the tap (a real download over the internet; the
	// page links shaders meanwhile, packaging/web/shell.html)
	if (Number(process.env.ECHO_SPLASH_MS || 0) > 0) await sleep(Number(process.env.ECHO_SPLASH_MS));
	await tap(b, r[0], r[1]);
	if (!await waitFor(b, "!document.getElementById('status')", 240000)) throw new Error('the game never showed');
	for (let i = 0; i < 240 && !b.logs.some((l) => l.includes('[boot] first_frame')); i++) await sleep(500);
	await sleep(3000);
	for (let i = 0; i < 4; i++) {
		await touch(b, 'touchStart', [[0, b.W / 2, 20]]);
		await sleep(4000);
		await touch(b, 'touchEnd', []);
		await sleep(2500);
		if (lastState(b) !== 'INTRO' && (await look(b)).state !== 'INTRO') break;
	}
	// the first-launch question ("Play the guide?", tutorial.gd) comes up over the title: Skip
	for (let i = 0; i < 30 && !(await look(b)).ask; i++) await sleep(500);
	if ((await look(b)).ask) {
		// (beforeSkip returns true when it answered the question itself)
		if (!(beforeSkip && await beforeSkip())) {
			const p = await where(b, (u, q) => mid(q, (u.ask || {}).Skip), 5000);
			await tap(b, ...(p || [Math.round(b.W / 2 + 117), Math.round(b.H / 2 + 72)]));
		}
		await sleep(1500);
	}
	await sleep(1500);
	return true;
}

// window.__echoUi (?stats, scripts/touch_controls.gd): where the title's rows and job cards, the
// guide question's buttons, the briefing's Start (card.ENTER), the touch buttons and the corner
// Back are, in viewport px; ui() adds the viewport px per CSS px (k) and the canvas offset.
const UI = "(()=>{const c=document.getElementById('canvas');if(!c)return null;const r=c.getBoundingClientRect();" +
	"const u=window.__echoUi||null;return {u,k:(u&&u.vw?u.vw:c.width)/Math.max(1,r.width),x:r.left,y:r.top}})()";     // (k: viewport px per CSS px)
export const ui = async (b) => (await js(b, UI)) || { u: null, k: 1, x: 0, y: 0 };
// a rect's centre / a circle's centre in CSS px
export const mid = (q, a) => a && a.length >= 4 ? [Math.round(q.x + (a[0] + a[2] / 2) / q.k), Math.round(q.y + (a[1] + a[3] / 2) / q.k)] : null;
export const ctr = (q, a) => a && a.length >= 2 ? [Math.round(q.x + a[0] / q.k), Math.round(q.y + a[1] / q.k)] : null;
// polls until pick(u, q) gives a CSS point (null when ms runs out)
export async function where(b, pick, ms = 10000) {
	const t0 = Date.now();
	do {
		const q = await ui(b);
		const p = q.u ? pick(q.u, q) : null;
		if (p) return p;
		await sleep(250);
	} while (Date.now() - t0 < ms);
	return null;
}
export async function tapUi(b, name, pick, ms = 10000) {
	const p = await where(b, pick, ms);
	if (!p) throw new Error(`no ${name} on screen`);
	await tap(b, p[0], p[1]);
	return p;
}
// the title's training card: the first hand-made heist (level 0), not locked
export const training = (u, q) => { const j = (u.jobs || []).find((x) => x[4] === 0 && !x[5]); return u.state === 'TITLE' && j ? mid(q, j) : null; };

export async function shot(b, path) {
	const r = await send(b, 'Page.captureScreenshot', { format: 'png' });
	if (r.result?.data) (await import('node:fs')).writeFileSync(path, Buffer.from(r.result.data, 'base64'));
}
