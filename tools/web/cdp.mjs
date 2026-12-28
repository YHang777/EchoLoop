// Tiny headless Chrome / Edge driver over the DevTools protocol (Node 22+, no packages), for
// the web tests that need several browsers at once (each its own profile and debug port).
// Used by net_web_test.mjs and xplay_check.mjs; browser_check.mjs has its own copy.
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir, setPriority, constants } from 'node:os';
import { join } from 'node:path';

export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const EXES = ['C:/Program Files/Google/Chrome/Application/chrome.exe',
	'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', '/usr/bin/google-chrome', '/usr/bin/chromium'];

export async function launch(port, name) {
	// ECHO_ATTACH=1: a browser that is already running with its debug port open (a real Android
	// phone's Chrome: adb forward tcp:<port> localabstract:chrome_devtools_remote, and
	// adb reverse tcp:<server port> tcp:<server port> so the phone reaches the game at localhost)
	if (process.env.ECHO_ATTACH === '1') return attach(port, name);
	const exe = EXES.find((p) => existsSync(p));
	if (!exe) throw new Error('no Chrome / Edge found');
	// ECHO_PROFILE: a kept profile folder (a returning visitor: Chrome's caches, the save)
	const profile = process.env.ECHO_PROFILE || mkdtempSync(join(tmpdir(), `echo-${name}-`));
	const proc = spawn(exe, [...(process.env.ECHO_HEADED === '1' ? [] : ['--headless=new']), `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`,
		`--window-size=${process.env.ECHO_WINDOW || '1366,812'}`, '--ignore-gpu-blocklist',
		// ECHO_WINDOW_POS=x,y: a headed window placed out of the way (off the screen's edge); Windows'
		// occlusion tracking is off so a window nobody can see still runs at full frame rate
		...(process.env.ECHO_WINDOW_POS ? [`--window-position=${process.env.ECHO_WINDOW_POS}`, '--disable-features=CalculateNativeWinOcclusion', '--disable-backgrounding-occluded-windows', '--disable-renderer-backgrounding'] : []),
		// ECHO_GPU=1: the real graphics card (Direct3D through ANGLE) instead of the software
		// renderer, for frame rates that mean something (phone_check.mjs). ECHO_GPU=intel: the
		// laptop's built-in GPU on a two-GPU laptop (fps_check.mjs; the page's echoGpu() name
		// shows which adapter Chrome really picked)
		...(process.env.ECHO_GPU === '1' ? ['--use-angle=d3d11', '--enable-gpu']
			: process.env.ECHO_GPU === 'intel' ? ['--use-angle=d3d11', '--enable-gpu', '--force_low_power_gpu']
			: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader']),
		'--no-first-run', '--no-default-browser-check', '--autoplay-policy=no-user-gesture-required',
		'--mute-audio',     // test tabs never play the game's sound on the developer's speakers
		// WebRTC between browsers on one PC: real host candidates (no mDNS names), loopback allowed
		'--disable-features=WebRtcHideLocalIpsWithMdns', '--allow-loopback-in-peer-connection',
		'--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows',
		'about:blank'], { stdio: 'ignore' });
	// tests yield to whatever the developer is doing: the laptop stays responsive during long runs
	try { setPriority(proc.pid, constants.priority.PRIORITY_LOW); } catch (e) { /* not allowed: run at normal priority */ }
	const b = { name, proc, profile, logs: [], seq: 0, pending: new Map(), ws: null };
	for (let i = 0; i < 60 && !b.ws; i++) {
		try {
			const r = await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: 'PUT' });
			const t = await r.json();
			const ws = new WebSocket(t.webSocketDebuggerUrl);
			await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
			b.ws = ws;
		} catch { await sleep(500); }
	}
	if (!b.ws) throw new Error(`${name}: could not reach the browser`);
	b.ws.onmessage = (m) => {
		const d = JSON.parse(m.data);
		if (d.id && b.pending.has(d.id)) { b.pending.get(d.id)(d); b.pending.delete(d.id); return; }
		if (d.method === 'Runtime.consoleAPICalled') {
			b.logs.push(`[${d.params.type}] ` + d.params.args.map((a) => a.value ?? a.description ?? '').join(' '));
		} else if (d.method === 'Runtime.exceptionThrown') {
			b.logs.push('[exception] ' + (d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text));
		} else if (b.onEvent) {
			b.onEvent(d);     // (other events: Tracing.dataCollected for fps_check.mjs)
		}
	};
	await send(b, 'Runtime.enable');
	await send(b, 'Page.enable');
	return b;
}

export function send(b, method, params = {}) {
	const id = ++b.seq;
	b.ws.send(JSON.stringify({ id, method, params }));
	return new Promise((res) => b.pending.set(id, res));
}

export async function js(b, expr) {
	const r = await send(b, 'Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true });
	return r.result?.result?.value;
}

export async function waitFor(b, expr, ms) {
	const t0 = Date.now();
	while (Date.now() - t0 < ms) {
		if (await js(b, expr)) return true;
		await sleep(500);
	}
	return false;
}

export async function shot(b, path) {
	const r = await send(b, 'Page.captureScreenshot', { format: 'png' });
	if (r.result?.data) writeFileSync(path, Buffer.from(r.result.data, 'base64'));
}

export async function click(b, x, y) {
	for (const type of ['mousePressed', 'mouseReleased']) {
		await send(b, 'Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
	}
}

// Opens the page and presses "Click to start" (the shell's user-gesture splash).
export async function startGame(b, url) {
	await send(b, 'Page.navigate', { url });
	if (!await waitFor(b, "getComputedStyle(document.getElementById('start')||document.body).display==='block'", 240000)) return false;
	const r = await js(b, "(()=>{const e=document.getElementById('start').getBoundingClientRect();return [e.x+e.width/2,e.y+e.height/2]})()");
	await click(b, r[0], r[1]);
	return waitFor(b, "!document.getElementById('status')", 180000);
}

async function attach(port, name) {
	const b = { name, proc: null, profile: null, attached: true, logs: [], seq: 0, pending: new Map(), ws: null };
	// (Android Chrome can't always open a tab over the protocol: the visible tab is used then)
	let t = null;
	try { t = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: 'PUT' })).json(); } catch {}
	if (!t) t = (await (await fetch(`http://127.0.0.1:${port}/json/list`)).json()).find((x) => x.type === 'page');
	if (!t) throw new Error(`${name}: no tab to attach to`);
	b.target = t.id;
	b.port = port;
	const ws = new WebSocket(t.webSocketDebuggerUrl);
	await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
	b.ws = ws;
	b.ws.onmessage = (m) => {
		const d = JSON.parse(m.data);
		if (d.id && b.pending.has(d.id)) { b.pending.get(d.id)(d); b.pending.delete(d.id); return; }
		if (d.method === 'Runtime.consoleAPICalled') b.logs.push(`[${d.params.type}] ` + d.params.args.map((a) => a.value ?? a.description ?? '').join(' '));
		else if (d.method === 'Runtime.exceptionThrown') b.logs.push('[exception] ' + (d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text));
		else if (b.onEvent) b.onEvent(d);
	};
	await send(b, 'Runtime.enable');
	await send(b, 'Page.enable');
	return b;
}

export function close(b) {
	if (b.attached) {     // (a real phone: close only the tab this run opened, never the browser)
		try { b.ws?.close(); } catch {}
		js(b, "location.href = 'about:blank'").catch(() => {});     // (the game stops: no sound left playing)
		return;
	}
	try { b.ws?.close(); } catch {}
	try { b.proc.kill(); } catch {}
	if (!process.env.ECHO_PROFILE) setTimeout(() => { try { rmSync(b.profile, { recursive: true, force: true }); } catch {} }, 1500);
}
