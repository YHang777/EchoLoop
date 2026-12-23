// Drives the web demo in headless Chrome / Edge over the DevTools protocol (Node 22+, no
// packages): loads the page, clicks "Click to start", plays a few key steps, saves
// screenshots and prints every console message / exception. docs/WEB_DEMO.md
//   python tools/web/serve.py            (in another shell)
//   node tools/web/browser_check.mjs [out_dir] [scenario: main | end | reload] [url]
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync, existsSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const out = process.argv[2] || 'build/web_shots';
const scenario = process.argv[3] || 'main';
const base = process.argv[4] || 'http://127.0.0.1:8060/';
const PORT = 9333;
mkdirSync(out, { recursive: true });
const browsers = [
	'C:/Program Files/Google/Chrome/Application/chrome.exe',
	'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
	'/usr/bin/google-chrome', '/usr/bin/chromium',
];
const exe = browsers.find((p) => existsSync(p));
if (!exe) { console.error('no Chrome / Edge found'); process.exit(2); }
const profile = process.env.WEB_CHECK_PROFILE || mkdtempSync(join(tmpdir(), 'echo-web-'));
const chrome = spawn(exe, ['--headless=new', `--remote-debugging-port=${PORT}`, `--user-data-dir=${profile}`,
	'--window-size=1366,812', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist',
	'--no-first-run', '--no-default-browser-check', '--autoplay-policy=no-user-gesture-required', 'about:blank'],
	{ stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ws; let seq = 0; const pending = new Map(); const logs = [];

async function connect() {
	for (let i = 0; i < 60; i++) {
		try {
			const r = await fetch(`http://127.0.0.1:${PORT}/json/new?about:blank`, { method: 'PUT' });
			const t = await r.json();
			ws = new WebSocket(t.webSocketDebuggerUrl);
			await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
			ws.onmessage = (m) => {
				const d = JSON.parse(m.data);
				if (d.id && pending.has(d.id)) { pending.get(d.id)(d); pending.delete(d.id); return; }
				if (d.method === 'Runtime.consoleAPICalled') {
					logs.push(`[console.${d.params.type}] ` + d.params.args.map((a) => a.value ?? a.description ?? '').join(' '));
				} else if (d.method === 'Runtime.exceptionThrown') {
					logs.push('[exception] ' + (d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text));
				} else if (d.method === 'Log.entryAdded') {
					logs.push(`[log.${d.params.entry.level}] ${d.params.entry.text} ${d.params.entry.url || ''}`);
				}
			};
			return;
		} catch (e) { await sleep(500); }
	}
	throw new Error('could not reach the browser');
}
function send(method, params = {}) {
	const id = ++seq;
	ws.send(JSON.stringify({ id, method, params }));
	return new Promise((res) => pending.set(id, res));
}
async function js(expr) {
	const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true });
	return r.result?.result?.value;
}
async function waitFor(expr, ms, what) {
	const t0 = Date.now();
	while (Date.now() - t0 < ms) {
		if (await js(expr)) return true;
		await sleep(500);
	}
	console.log(`timeout waiting for ${what}`);
	return false;
}
async function shot(name) {
	const r = await send('Page.captureScreenshot', { format: 'png' });
	const p = join(out, name + '.png');
	writeFileSync(p, Buffer.from(r.result.data, 'base64'));
	console.log('screenshot', p);
}
const KEYS = { Enter: 13, Escape: 27, KeyS: 83, KeyW: 87, KeyA: 65, KeyD: 68, KeyE: 69, Space: 32, KeyH: 72, ArrowDown: 40 };
async function key(code, hold = 120) {
	const k = code.startsWith('Key') ? code.slice(3).toLowerCase() : (code === 'Space' ? ' ' : code);
	const base = { code, key: k, windowsVirtualKeyCode: KEYS[code], nativeVirtualKeyCode: KEYS[code] };
	await send('Input.dispatchKeyEvent', { type: 'keyDown', ...base, text: k.length === 1 ? k : undefined });
	await sleep(hold);
	await send('Input.dispatchKeyEvent', { type: 'keyUp', ...base });
	await sleep(250);
}
async function click(x, y) {
	for (const type of ['mousePressed', 'mouseReleased']) {
		await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
	}
}
async function startGame(url) {
	await send('Page.navigate', { url });
	const ok = await waitFor("getComputedStyle(document.getElementById('start')||document.body).display==='block' || getComputedStyle(document.getElementById('notice')||document.body).display==='block'", 180000, 'the start button');
	await shot(`${scenario}_00_splash`);
	if (!ok) return false;
	const r = await js("(()=>{const b=document.getElementById('start').getBoundingClientRect();return [b.x+b.width/2,b.y+b.height/2]})()");
	await click(r[0], r[1]);
	const started = await waitFor("!document.getElementById('status')", 120000, 'the game to start');
	console.log('focused element:', await js("document.activeElement && document.activeElement.id"));
	return started;
}

try {
	await connect();
	await send('Runtime.enable'); await send('Log.enable'); await send('Page.enable');
	const info = await js("(()=>{const g=document.createElement('canvas').getContext('webgl2');const d=g&&g.getExtension('WEBGL_debug_renderer_info');return g?('WebGL2: '+(d?g.getParameter(d.UNMASKED_RENDERER_WEBGL):'yes')):'no WebGL2'})()");
	console.log(info);
	const t0 = Date.now();
	if (scenario === 'end') {
		if (await startGame(base + '?demo_end')) {
			await sleep(25000);
			await shot('end_00_boot');       // with a reused profile (WEB_CHECK_PROFILE): no intro = the save persisted
			await click(683, 330);
			await key('Escape', 9000);      // hold Esc: skip the first-launch intro
			await sleep(8000);
			await shot('end_01_demo_end');
		}
	} else {
		if (await startGame(base)) {
			console.log(`started in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
			await sleep(20000);
			await shot('main_01_intro');
			await click(683, 330);           // focus the canvas (the intro ignores clicks)
			await key('Escape', 9000);      // hold Esc: skip the intro
			await sleep(8000);
			await shot('main_02_title');
			await key('KeyS'); await key('KeyS');
			await sleep(1500);
			await shot('main_03_title_nav');
			await key('KeyW'); await key('KeyW');
			await key('Enter');               // SOLO: the first training heist
			await sleep(30000);
			await shot('main_04_heist');
			await key('Enter');
			await sleep(4000);
			await key('Space');
			await sleep(15000);
			await shot('main_05_heist_play');
			const saved = await js("new Promise(r=>{const q=indexedDB.databases?indexedDB.databases():Promise.resolve([]);q.then(d=>r(JSON.stringify(d.map(x=>x.name))))})");
			console.log('IndexedDB databases:', saved);
		}
	}
	console.log('---- console (' + logs.length + ')');
	for (const l of logs) console.log(l.slice(0, 400));
} catch (e) {
	console.error(e);
} finally {
	try { ws?.close(); } catch (e) {}
	chrome.kill();
}
