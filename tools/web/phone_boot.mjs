// Shared by the phone checks (touch_feel_check.mjs, touch_back_check.mjs): an emulated touch
// phone (headless Chrome, CDP touch events), the page opened with ?stats, the intro skipped and
// the first-launch guide question answered Skip, so the title is up and takes taps.
import { launch, send, js, waitFor, sleep } from './cdp.mjs';

export const UA = 'Mozilla/5.0 (Linux; Android 15; Pixel 9 Pro) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

export async function phone(name, W, H, dpr = 2) {
	const b = await launch(Number(process.env.ECHO_PORT || 9351), name);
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
export async function bootToTitle(b, base, beforeSkip = null) {
	await send(b, 'Page.navigate', { url: base + '?stats' });
	if (!await waitFor(b, "getComputedStyle(document.getElementById('start')||document.body).display==='block'", 240000)) throw new Error('no start button');
	const r = await js(b, "(()=>{const e=document.getElementById('start').getBoundingClientRect();return [e.x+e.width/2,e.y+e.height/2]})()");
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
		if (beforeSkip) await beforeSkip();
		await tap(b, Math.round(b.W / 2 + 117), Math.round(b.H / 2 + 72));
		await sleep(1500);
	}
	await sleep(1500);
	return true;
}

export async function shot(b, path) {
	const r = await send(b, 'Page.captureScreenshot', { format: 'png' });
	if (r.result?.data) (await import('node:fs')).writeFileSync(path, Buffer.from(r.result.data, 'base64'));
}
