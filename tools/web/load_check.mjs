// First-visit load timing of the web demo (docs/WEB_DEMO.md, "First load"): a fresh Chrome
// profile (nothing cached: no HTTP cache, no GPU program cache, no save), optional network and
// CPU throttling, a phone (844 x 390 at 2x, touch, Android Chrome's user agent) or a desktop
// window. Reports when the start button showed, when the title was on screen after the tap, the
// game's [boot] steps, every download (bytes on the wire, when it finished) and the title's frame
// rate over its first 10 s.
//   python tools/web/serve.py build/final_l 8826 --gzip        (another shell; --gzip: like GitHub Pages)
//   ECHO_GPU=1 ECHO_PORT=9483 node tools/web/load_check.mjs <out> [cpu] [url] [net] [phone|desktop] [tap_delay_ms]
// net: none | wifi (40 Mbps, 20 ms) | fast4g (9 Mbps, 170 ms) | slow4g (1.6 Mbps, 560 ms)
// tap_delay_ms: how long the "player" waits after the start button shows before tapping (0).
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { launch, send, js, sleep, close, waitFor } from './cdp.mjs';

const out = process.argv[2] || 'build/load_check';
const cpu = Number(process.argv[3] || 1);
const url = process.argv[4] || 'http://localhost:8826/';
const net = process.argv[5] || 'none';
const phone = (process.argv[6] || 'phone') === 'phone';
const tapDelay = Number(process.argv[7] || 0);
mkdirSync(out, { recursive: true });
const NETS = {
	wifi: { latency: 20, downloadThroughput: 40e6 / 8, uploadThroughput: 10e6 / 8 },
	fast4g: { latency: 170, downloadThroughput: 9e6 / 8, uploadThroughput: 1.5e6 / 8 },
	slow4g: { latency: 560, downloadThroughput: 1.6e6 / 8, uploadThroughput: 0.75e6 / 8 },
};
const UA = 'Mozilla/5.0 (Linux; Android 13; SHARK PRS-A0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

const b = await launch(Number(process.env.ECHO_PORT || 9483), 'load');
const reqs = new Map();
const files = [];
let t0 = 0;
const now = () => Date.now() - t0;
b.onEvent = (d) => {
	if (d.method === 'Network.requestWillBeSent') reqs.set(d.params.requestId, { url: d.params.request.url, t: now() });
	else if (d.method === 'Network.responseReceived') { const r = reqs.get(d.params.requestId); if (r) { r.enc = d.params.response.headers['Content-Encoding'] || d.params.response.headers['content-encoding'] || ''; r.status = d.params.response.status; } }
	else if (d.method === 'Network.loadingFinished') {
		const r = reqs.get(d.params.requestId);
		if (r) files.push({ file: r.url.replace(/^.*\//, '') || '/', status: r.status, enc: r.enc, MB: +(d.params.encodedDataLength / 1048576).toFixed(2), start_s: +(r.t / 1000).toFixed(2), done_s: +(now() / 1000).toFixed(2) });
	}
};
try {
	await send(b, 'Network.enable');
	if (NETS[net]) await send(b, 'Network.emulateNetworkConditions', { offline: false, ...NETS[net] });
	if (phone) {
		await send(b, 'Emulation.setDeviceMetricsOverride', { width: 844, height: 390, deviceScaleFactor: 2, mobile: true,
			screenOrientation: { type: 'landscapePrimary', angle: 90 } });
		await send(b, 'Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
		await send(b, 'Emulation.setUserAgentOverride', { userAgent: UA, platform: 'Linux armv8l' });
	}
	if (cpu > 1) await send(b, 'Emulation.setCPUThrottlingRate', { rate: cpu });
	await send(b, 'Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
		window.__ft = []; let last = 0;
		const R = window.requestAnimationFrame.bind(window);
		window.requestAnimationFrame = (cb) => R((ts) => { const t0 = performance.now(); cb(ts); if (performance.now() - t0 > 0.3) { if (last) window.__ft.push([+t0.toFixed(0), +(t0 - last).toFixed(1)]); last = t0; } });
		const keep = (r) => { try { const i = r.instance || r; for (const k in i.exports) if (i.exports[k] instanceof WebAssembly.Memory) window.__wasmMem = i.exports[k]; } catch (e) {} return r; };
		const a = WebAssembly.instantiate, s = WebAssembly.instantiateStreaming;
		WebAssembly.instantiate = function () { return a.apply(this, arguments).then(keep); };
		if (s) WebAssembly.instantiateStreaming = function () { return s.apply(this, arguments).then(keep); };
		// when the start button really showed (the page may be busy for seconds right after: this
		// run's own polling can't see it then), and when the start screen went away
		document.addEventListener('DOMContentLoaded', () => {
			const st = document.getElementById('start');
			if (!st) return;
			new MutationObserver(() => { if (window.__btnAt == null && st.style.display === 'block') window.__btnAt = performance.now(); }).observe(st, { attributes: true });
		});
	})();` });
	t0 = Date.now();
	await send(b, 'Page.navigate', { url: url + (url.includes('?') ? '&' : '?') + 'stats' });
	const ev = {};
	const labels = [];
	let lastLabel = '';
	const deadline = Date.now() + 600000;
	while (Date.now() < deadline) {
		const s = await js(b, "(()=>{const st=document.getElementById('start');const l=document.getElementById('label');return {start: st ? getComputedStyle(st).display : 'gone', status: !!document.getElementById('status'), label: l ? l.textContent : '', bar: (document.querySelector('#progress>div')||{style:{}}).style.width||'', perf: performance.now()}})()");
		if (!s) { await sleep(100); continue; }
		const lab = s.label + (s.bar ? ' [' + s.bar + ']' : '');
		if (lab !== lastLabel) {
			const line = `${(now() / 1000).toFixed(2)} s  ${lab}`;
			// (the download's MB line changes all the time: keep only its last one)
			if (/^Downloading|^Loading…/.test(s.label) && labels.length && /s {2}(Downloading|Loading…)/.test(labels[labels.length - 1])) labels[labels.length - 1] = line;
			else labels.push(line);
			lastLabel = lab;
		}
		if (s.start === 'block' && ev.start == null) {
			ev.start = now();
			ev.startPerf = s.perf;
			await sleep(tapDelay);
			const r = await js(b, "(()=>{const e=document.getElementById('start').getBoundingClientRect();return [e.x+e.width/2,e.y+e.height/2]})()");
			ev.tap = now();
			if (phone) {
				await send(b, 'Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: r[0], y: r[1], id: 0 }] });
				await sleep(60);
				await send(b, 'Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
			} else {
				for (const type of ['mousePressed', 'mouseReleased']) await send(b, 'Input.dispatchMouseEvent', { type, x: r[0], y: r[1], button: 'left', clickCount: 1 });
			}
		}
		if (ev.tap != null && !s.status) { ev.title = now(); ev.titlePerf = s.perf; break; }
		await sleep(100);
	}
	// the title's first 10 s
	await sleep(10500);
	const ft = (await js(b, 'JSON.stringify(window.__ft)')) || '[]';
	const fr = JSON.parse(ft).filter(([t]) => ev.titlePerf != null && t >= ev.titlePerf && t < ev.titlePerf + 10000).map(([, d]) => d);
	const sorted = fr.slice().sort((x, y) => y - x);
	const low = sorted.slice(0, Math.max(1, Math.ceil(fr.length / 100)));
	const sum = fr.reduce((a, x) => a + x, 0);
	// the heist music pack (a second download after the main one): wait for it to arrive
	await waitFor(b, "!window.echoPack || /ready|mounted|none|failed/.test(window.echoPack.music)", 240000);
	const btnAt = await js(b, 'window.__btnAt');
	const heap = await js(b, 'window.__wasmMem ? window.__wasmMem.buffer.byteLength : 0');
	const boot = b.logs.filter((l) => /\[boot\]|\[prelink\] (ready|finished)|\[lowend\]|\[pack\]|\[load\]/.test(l));
	ev.musicPack = files.find((f) => /music\.pck/.test(f.file));
	const r = {
		cpu, net, phone, tapDelay,
		start_button_s: btnAt != null ? +(btnAt / 1000).toFixed(2) : (ev.start != null ? +(ev.start / 1000).toFixed(2) : null),
		start_button_seen_s: ev.start != null ? +(ev.start / 1000).toFixed(2) : null,
		tap_s: ev.tap != null ? +(ev.tap / 1000).toFixed(2) : null,
		title_s: ev.titlePerf != null ? +(ev.titlePerf / 1000).toFixed(2) : null,
		tap_to_title_s: ev.title != null ? +((ev.title - ev.tap) / 1000).toFixed(2) : null,
		title10: fr.length ? { frames: fr.length, avg_fps: +(1000 * fr.length / sum).toFixed(1), low1_fps: +(1000 / (low.reduce((a, x) => a + x, 0) / low.length)).toFixed(1), worst_ms: sorted[0], over250: fr.filter((x) => x > 250).length } : null,
		heap_MB: Math.round((heap || 0) / 1048576),
		music_pack_done_s: ev.musicPack ? ev.musicPack.done_s : null,
		files: files.filter((f) => !/^(data:|blob:)/.test(f.file)).sort((x, y) => y.MB - x.MB).slice(0, 12),
	};
	console.log(JSON.stringify(r, null, 1));
	console.log('labels:\n  ' + labels.join('\n  '));
	console.log('boot:\n  ' + boot.join('\n  '));
	writeFileSync(join(out, 'load.json'), JSON.stringify({ ...r, labels, boot }, null, 1));
	writeFileSync(join(out, 'console.txt'), b.logs.join('\n'));
} finally {
	close(b);
}
process.exit(0);
