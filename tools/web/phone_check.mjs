// The web demo on an emulated phone (docs/WEB_DEMO.md): headless Chrome as an iPhone-sized
// landscape touch screen (844 x 390 CSS px at 2x, touch events, a phone user agent, optional
// CPU throttling). Taps start the game, holds a finger to skip the intro, answers the guide
// question, taps into the first training heist, then plays it by touch only (the move stick,
// drag to look, the Use button), logging the game's [stats] fps lines and the peak memory
// (WebAssembly heap + JS heap). Every tap aims at a named UI element whose place the game
// reports under ?stats (window.__echoUi, scripts/touch_controls.gd): the title's rows and job
// cards, the guide question's buttons, the briefing's Start, the touch buttons and the corner
// Back, never a fixed coordinate (a layout change moved those onto other rows before).
// The training run also asks for a pretend chase (?chase: scripts/sfx.gd TEST_CHASE, the score
// only, from 8 s to 30 s of play): a phone's split stems start (`stems N.NN` in ?stats) and the
// report counts the audio gaps in it.
//   python tools/web/serve.py build/web_phone 8061     (in another shell)
//   node tools/web/phone_check.mjs [out_dir] [cpu_throttle] [url] [guide|story|nochase]
// A real phone's CPU is several times slower than a laptop's: run with cpu_throttle 4-6 (CDP
// Emulation.setCPUThrottlingRate) for frame rates near a mid-range phone's. Without ECHO_GPU=1
// the page renders on SwiftShader (software WebGL on the CPU): the worst case for fill rate.
// The summary prints the median fps of each part (intro, title, briefing, heist).
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { launch, send, js, waitFor, sleep, close } from './cdp.mjs';
import { GLPROG_SRC, glprogSummary, drainCap } from './glprog.mjs';

const out = process.argv[2] || 'build/phone_web';
const throttle = Number(process.argv[3] || 1);
const base = process.argv[4] || 'http://127.0.0.1:8061/';
// "guide": answer the first-launch question with "Play the guide" and shoot its first steps
// (otherwise Skip, then the training heist by touch)
const guide = process.argv[5] === 'guide';
// "story": Settings by touch, then the story film from the title's Story row (its audio gaps)
const story = process.argv[5] === 'story';
const chase = !guide && !story && process.argv[5] !== 'nochase';
mkdirSync(out, { recursive: true });
let W = 844, H = 390;     // (a real phone, ECHO_ATTACH: its own size)
const UA = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

const b = await launch(Number(process.env.ECHO_PORT || 9341), 'phone');     // (ECHO_PORT: another agent's run may hold 9341)
// the page's view: the canvas's backing size and CSS size, and the browser's own zoom
// (visualViewport.scale: a pinch or double-tap zoom). All of them must hold steady the whole run.
const VIEW = "(()=>{const c=document.getElementById('canvas');const v=window.visualViewport;return c?[c.width,c.height,c.clientWidth,c.clientHeight," +
	"v?+v.scale.toFixed(3):1,v?Math.round(v.offsetLeft):0,v?Math.round(v.offsetTop):0,innerWidth,innerHeight].join(' '):''})()";
let view0 = '';
const viewBad = [];
const reached = [];
const dead = [];          // taps on a named button that did nothing (a game bug: the run retried)
let chaseGaps = null;
const checkView = async (when) => {
	const v = await js(b, VIEW);
	if (!view0) view0 = v;
	// a real phone (ECHO_ATTACH): Chrome's address bar hides once after the start tap and the page
	// grows; that first change is the browser's own, the view must stay steady after it
	if (v !== view0 && b.attached && !checkView.grew) { checkView.grew = when; view0 = v; }
	if (v !== view0) viewBad.push(`${when}: ${v}`);
	return v;
};
// The wasm heap in use (MB): its size only shows 20 % growth steps. Growth is blocked while malloc
// takes every free block, then all of it is given back.
const IN_USE = `window.__use = null; (async () => {
	const mem = window.__wasmMem, exp = window.__wasmExp;
	if (!mem || !exp) return -1;
	if (!window.__mallocs) {
		const src = await (await fetch('index.js')).text();
		const name = (f) => ((src.split('Module["' + f + '"]=wasmExports["')[1]) || '').split('"')[0];
		window.__mallocs = [name('_malloc'), name('_free')];
	}
	const [m, f] = window.__mallocs.map((n) => exp[n]);
	if (!m || !f) return -2;
	const got = []; let free = 0;
	mem.grow = () => { throw new RangeError('blocked'); };
	try {
		for (const size of [1 << 20, 1 << 16, 1 << 12]) for (let q; (q = m(size)); ) { got.push(q); free += size; }
	} finally { for (const q of got) f(q); delete mem.grow; }
	return +((mem.buffer.byteLength - free) / 1048576).toFixed(1);
})().then((v) => { window.__use = v; }, (e) => { window.__use = String(e); }); 0`;
const inUse = async () => {
	await js(b, IN_USE);
	for (let i = 0; i < 40; i++) {
		const v = await js(b, 'window.__use');
		if (v !== null && v !== undefined) return v;
		await new Promise((ok) => setTimeout(ok, 50));
	}
	return -3;
};
const shot = async (name) => {
	const r = await send(b, 'Page.captureScreenshot', { format: 'png' });
	if (r.result?.data) writeFileSync(join(out, name + '.png'), Buffer.from(r.result.data, 'base64'));
	const m = await mem();
	const use = process.env.ECHO_HEAP ? await inUse() : null;      // (it stalls the page a moment: only when asked)
	const u = await js(b, 'window.__au ? window.__au.runs.length : -1');
	console.log('shot', name, '| view', await checkView(name), m ? `| heap ${(m.w / 1048576).toFixed(0)} MB js ${(m.j / 1048576).toFixed(0)} MB${use === null ? '' : ` in use ${use} MB`}` : '', `| audio gaps ${u}`);
};
// the audio underruns so far (see the worklet tap below): every gap, the ones a player could hear
// (music playing into it, at the page's fade gain then), and the longest frames
const audioReport = async () => {
	const a = await js(b, 'JSON.stringify({au: window.__au || null, duck: window.__echoDuckLog || []})');
	if (!a) return;
	const { au, duck } = JSON.parse(a);
	if (!au) { console.log('audio: no tap'); return; }
	const gainAt = (t) => {
		let g = 1;
		for (const [t0, from, to, d] of duck) if (t0 <= t) g = from + (to - from) * Math.min(1, (t - t0) / d);
		return g;
	};
	const rate = au.rate || 48000;
	const ms = (n) => (n * 128 * 1000 / rate);
	const runs = au.runs.map(([t, n, pk]) => ({ t, ms: ms(n), lvl: pk * gainAt(t), pk }));
	const before = (t) => { let l = ''; for (const [t0, m] of au.log || []) { if (t0 > t) break; if (!/\[stats\].* fps /.test(m)) l = m; } return l; };
	const state = (t) => { let l = ''; for (const [t0, m] of au.log || []) { if (t0 > t) break; const k = m.match(/\[stats\] (\w+) fps/); if (k) l = k[1]; } return l; };
	const loud = runs.filter((r) => r.lvl > 0.002);
	const sum = (rs) => rs.reduce((s, r) => s + r.ms, 0).toFixed(0);
	console.log(`audio: worklet tap ${au.patch || '?'}, ring ${au.buf} samples (${(au.buf / 2 * 1000 / rate).toFixed(0)} ms stereo at ${rate} Hz), fades ${duck.length}`);
	console.log(`audio gaps: ${runs.length} (${sum(runs)} ms), audible ${loud.length} (${sum(loud)} ms, the longest ${loud.length ? Math.max(...loud.map((r) => r.ms)).toFixed(0) : 0} ms)`);
	// story: the film's own gaps and stalls, timed from its start ("[intro] film starts", scripts/cinematic.gd)
	const film = story ? (au.log || []).find(([, m]) => m.startsWith('[intro] film starts')) : null;
	if (film) {
		console.log(`film starts at ${film[0].toFixed(2)} s (audio clock); film time = clock - that`);
		for (const [t0, m] of au.log) if (t0 >= film[0] && m.startsWith('[intro] slow')) console.log(`  +${(t0 - film[0]).toFixed(2)} s ${m}`);
		const fr = runs.filter((r) => r.t >= film[0] && r.t < film[0] + 59.5);     // (before the first screenshot)
		console.log(`film audio gaps: ${fr.length} (${sum(fr)} ms), audible ${fr.filter((r) => r.lvl > 0.002).length} (${sum(fr.filter((r) => r.lvl > 0.002))} ms)`);
		for (const r of fr.slice(0, 120)) console.log(`  film +${(r.t - film[0]).toFixed(2)} s: gap ${r.ms.toFixed(0)} ms, gain ${gainAt(r.t).toFixed(2)}${r.lvl > 0.002 ? '  AUDIBLE' : ''}`);
		for (const [t0, from, to, d] of duck) if (t0 >= film[0] - 2 && t0 < film[0] + 70) console.log(`  film +${(t0 - film[0]).toFixed(2)} s: fade ${from}->${to} over ${d} s`);
		const ln = (au.links || []).filter(([t0]) => t0 >= film[0] && t0 < film[0] + 70);
		console.log(`film shader links over 5 ms: ${ln.length}, ${ln.reduce((a, x) => a + x[1], 0).toFixed(0)} ms`);
		for (const [t0, d] of ln.slice(0, 60)) console.log(`  film +${(t0 - film[0]).toFixed(2)} s: link ${d.toFixed(0)} ms`);
	}
	// per screen: every gap, the audible ones and their length
	const per = {};
	for (const r of runs) { const k = state(r.t) || '-'; per[k] = per[k] || [0, 0, 0]; per[k][0]++; if (r.lvl > 0.002) { per[k][1]++; per[k][2] += r.ms; } }
	console.log('gaps by state (all / audible / audible ms): ' + Object.entries(per).map(([k, v]) => `${k} ${v[0]}/${v[1]}/${v[2].toFixed(0)}`).join(', '));
	// an audible gap in play: the long frames around it (the audio clock), and what the game was doing
	for (const r of runs.filter((r) => r.lvl > 0.002 && state(r.t) === 'PLAYING')) console.log(`  PLAYING audible gap at ${r.t.toFixed(2)} s: ${r.ms.toFixed(0)} ms, level ${r.pk.toFixed(3)}, gain ${gainAt(r.t).toFixed(2)} | long frames before it: ${au.gaps.filter((g) => g[2] > r.t - 2 && g[2] < r.t + 1).map((g) => g[1] + ' ms @' + (g[2] - r.t).toFixed(2)).join(', ') || 'none'} | ${before(r.t)}`);
	// the pretend chase (?chase): its window on the audio clock
	const con = (au.log || []).find(([, m]) => m.includes('[audio] test chase: on'));
	if (con) {
		const coff = (au.log || []).find(([t0, m]) => t0 >= con[0] && m.includes('[audio] test chase: off'));
		const t1 = coff ? coff[0] : Infinity;
		const cr = runs.filter((r) => r.t >= con[0] && r.t < t1);
		chaseGaps = { all: cr.length, audible: cr.filter((r) => r.lvl > 0.002).length, ms: Number(sum(cr.filter((r) => r.lvl > 0.002))), len: (coff ? t1 - con[0] : -1) };
		console.log(`chase (${coff ? (t1 - con[0]).toFixed(1) + ' s' : 'no end seen'}): audio gaps ${cr.length} (${sum(cr)} ms), audible ${chaseGaps.audible} (${chaseGaps.ms} ms)`);
	}
	for (const r of runs.slice(0, story ? 160 : 40)) console.log(`  gap at ${r.t.toFixed(2)} s: ${r.ms.toFixed(0)} ms, level before ${r.pk.toFixed(3)}, gain ${gainAt(r.t).toFixed(2)}${r.lvl > 0.002 ? '  AUDIBLE' : ''} | ${state(r.t)} | ${before(r.t)}`);
	const g = au.gaps.slice().sort((x, y) => y[1] - x[1]);
	console.log(`frames over 100 ms: ${g.length}, the longest: ${g.slice(0, 8).map((x) => x[1] + ' ms').join(', ')}`);
};
const touch = async (type, pts) => send(b, 'Input.dispatchTouchEvent', { type, touchPoints: pts.map(([x, y], i) => ({ x, y, id: i })) });
const tap = async (x, y, hold = 90) => { await touch('touchStart', [[x, y]]); await sleep(hold); await touch('touchEnd', []); await sleep(400); };
// Where things are: window.__echoUi (?stats, scripts/touch_controls.gd) in the canvas's pixels;
// k = canvas px per CSS px. rect = [x, y, w, h]; a touch button or the stick = [cx, cy, r].
const UI = "(()=>{const c=document.getElementById('canvas');if(!c)return null;const r=c.getBoundingClientRect();" +
	"const u=window.__echoUi||null;return {u,k:(u&&u.vw?u.vw:c.width)/Math.max(1,r.width),x:r.left,y:r.top}})()";     // (k: viewport px per CSS px)
const ui = async () => (await js(b, UI)) || { u: null, k: 1, x: 0, y: 0 };
const mid = (q, a) => a && a.length >= 4 ? [q.x + (a[0] + a[2] / 2) / q.k, q.y + (a[1] + a[3] / 2) / q.k] : null;
const ctr = (q, a) => a && a.length >= 2 ? [q.x + a[0] / q.k, q.y + a[1] / q.k] : null;
// polls until pick(u, q) gives a CSS point (or ms runs out: null)
async function where(pick, ms = 15000) {
	const t0 = Date.now();
	do {
		const q = await ui();
		const p = q.u ? pick(q.u, q) : null;
		if (p) return p.map((v) => Math.round(v));
		await sleep(250);
	} while (Date.now() - t0 < ms);
	return null;
}
async function tapUi(name, pick, ms = 15000, hold = 90) {
	const p = await where(pick, ms);
	if (!p) throw new Error(`no ${name} on screen (state ${await uiState()})`);
	await tap(p[0], p[1], hold);
	return p;
}
const uiState = async () => ((await ui()).u || {}).state || lastState();
const btn = (id) => (u, q) => ctr(q, (u.touch || {})[id]);
const back = (u, q) => mid(q, u.back);
// the training card: the first hand-made heist (level 0) on the title's job grid
const trainingCard = (u) => (u.jobs || []).findIndex((j) => j[4] === 0 && !j[5]);

// the game's [stats] lines name its state ("[stats] TITLE fps 5 ..."): wait for one
const lastState = () => { const l = b.logs.filter((x) => x.includes('[stats]') && x.includes(' fps ')).pop() || ''; return (l.match(/\[stats\] (\w+) fps/) || [])[1] || ''; };
async function waitState(st, ms) {
	const t0 = Date.now();
	while (Date.now() - t0 < ms) { if (lastState() === st) return true; await sleep(1000); }
	console.log(`timeout waiting for ${st} (now ${lastState()})`);
	return false;
}
// the briefing's go: its "Start loop" button (the card's ENTER); tapped until the state comes
// (between loops the game may get there on its own: the rewind-or-start choice auto-starts)
async function tapState(st, ms) {
	const t0 = Date.now();
	while (Date.now() - t0 < ms && (await uiState()) !== st) {
		const p = await where((u, q) => u.state === 'BRIEFING' && mid(q, (u.card || {}).ENTER), 1500);
		if (p) await tap(p[0], p[1]);
		await sleep(p ? 4000 : 1000);
	}
	console.log('state:', await uiState());
	return (await uiState()) === st;
}
let peak = { wasm: 0, js: 0 };
const mem = async () => {
	const m = await js(b, '({w: window.__wasmMem ? window.__wasmMem.buffer.byteLength : 0, j: performance.memory ? performance.memory.usedJSHeapSize : 0})');
	if (m) { peak.wasm = Math.max(peak.wasm, m.w); peak.js = Math.max(peak.js, m.j); }
	return m;
};

// a sampling CPU profile of the page's main thread for `ms`: the top functions by self time
async function profile(name, ms) {
	await send(b, 'Profiler.enable');
	await send(b, 'Profiler.setSamplingInterval', { interval: 200 });
	await send(b, 'Profiler.start');
	await sleep(ms);
	const r = await send(b, 'Profiler.stop');
	const p = r.result?.profile;
	if (!p) return;
	writeFileSync(join(out, `profile_${name}.cpuprofile`), JSON.stringify(p));
	const self = new Map();
	const byId = new Map(p.nodes.map((n) => [n.id, n]));
	const dt = new Map();
	p.samples.forEach((id, i) => dt.set(id, (dt.get(id) || 0) + (p.timeDeltas[i] || 0)));
	let total = 0;
	for (const [id, t] of dt) { const n = byId.get(id); const k = n.callFrame.functionName || n.callFrame.url.split('/').pop() || '(anon)'; self.set(k, (self.get(k) || 0) + t); total += t; }
	const top = [...self.entries()].sort((x, y) => y[1] - x[1]).slice(0, 40);
	console.log(`profile ${name} (${(total / 1000).toFixed(0)} ms sampled):\n` + top.map(([k, t]) => `  ${(100 * t / total).toFixed(1)}%  ${k}`).join('\n'));
	// by kind: the engine's wasm, the GL calls' JS glue, other JS, GC, idle
	const cat = {};
	for (const [k, t] of self) {
		const c = /^wasm-function|^\$/.test(k) ? 'wasm' : /^_?(gl|emscripten_gl|_webgl)/i.test(k) || /^(drawElements|drawArrays|bufferSubData|uniform|vertexAttrib|bindBuffer|bindVertexArray|useProgram|texImage|texSubImage|getParameter)/.test(k) ? 'gl js / webgl'
			: k === '(idle)' ? 'idle' : k === '(garbage collector)' ? 'gc' : k === '(program)' ? 'program (browser)' : 'other js';
		cat[c] = (cat[c] || 0) + t;
	}
	console.log(`profile ${name} by kind: ` + Object.entries(cat).sort((x, y) => y[1] - x[1]).map(([k, t]) => `${k} ${(100 * t / total).toFixed(1)}%`).join(', '));
}

// the median frame rate of each state the game reported ([stats] INTRO / TITLE / BRIEFING /
// PLAYING fps N, every 2 s; the first report of each run of a state is skipped: a load or a switch)
// frame times per part: drained from the page every second, filed under the state the game last
// reported (the intro marks for builds that report the intro as TITLE)
const FT = {};
let ftPhase = () => { const st = lastState(); const marks = b.logs.filter((l) => l.startsWith('[mark]')); return marks.length && marks[marks.length - 1] === '[mark] intro' && (st === 'TITLE' || st === 'INTRO' || st === '') ? 'INTRO' : st; };
const ftTimer = setInterval(async () => {
	try { const a = await js(b, 'window.__ft ? window.__ft.splice(0) : []'); const ph = ftPhase(); if (ph && a && a.length) (FT[ph] = FT[ph] || []).push(...a);
		const l = await js(b, 'window.__glp ? window.__glp.links.splice(0) : []'); if (l && l.length) (GLP[ph || 'BOOT'] = GLP[ph || 'BOOT'] || []).push(...l);
		await drainCap(js, b, CAP); } catch (e) {}
}, 1000);
const GLP = {};     // program links by scene (tools/web/glprog.mjs)
// ECHO_GLSRC=1: every program's sources too (out_dir/shader_src.json, for tools/web/shader_manifest.mjs)
const CAP = process.env.ECHO_GLSRC === '1' ? [] : null;
function ftSummary() {
	const rows = [];
	for (const [k, a] of Object.entries(FT)) {
		const v = a.slice(3);     // (a switch's first frames)
		if (v.length < 20) continue;
		const sum = v.reduce((x, y) => x + y, 0);
		const s = [...v].sort((x, y) => y - x);
		const worst = s.slice(0, Math.max(1, Math.floor(v.length / 100)));
		const p99 = worst[worst.length - 1];
		rows.push(`${k}: avg ${(1000 * v.length / sum).toFixed(1)} fps, 1% low ${(1000 / (worst.reduce((x, y) => x + y, 0) / worst.length)).toFixed(1)} fps (p99 ${p99} ms, worst ${s[0]} ms, ${v.filter((x) => x > 100).length} over 100 ms, ${v.length} frames)`);
	}
	console.log('frame times (CPU throttle ' + throttle + 'x):\n  ' + rows.join('\n  '));
}
function fpsSummary() {
	ftSummary();
	console.log(glprogSummary(GLP));
	const runs = {};
	let prev = '';
	let inIntro = false;     // (older builds report the intro as TITLE: the marks below tell them apart)
	for (const l of b.logs) {
		if (l === '[mark] intro') inIntro = true;
		if (l === '[mark] intro over') inIntro = false;
		const m = l.match(/\[stats\] (\w+) fps (\d+)/);
		if (!m) continue;
		const st = inIntro && m[1] === 'TITLE' ? 'INTRO' : m[1];
		if (st === prev) (runs[st] = runs[st] || []).push(Number(m[2]));
		prev = st;
	}
	const med = (a) => { const s = [...a].sort((x, y) => x - y); return s[s.length >> 1]; };
	console.log('fps (median / min, CPU throttle ' + throttle + 'x): ' + Object.entries(runs).map(([k, a]) => `${k} ${med(a)} / ${Math.min(...a)} (${a.length})`).join(', '));
}

try {
	if (b.attached) {      // a real phone (ECHO_ATTACH, tools/web/cdp.mjs): its own screen, touch and browser
		const v = await js(b, '[innerWidth, innerHeight]');
		if (v) { W = v[0]; H = v[1]; }
	} else {
	await send(b, 'Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 2, mobile: true,
		screenOrientation: { type: 'landscapePrimary', angle: 90 } });
	await send(b, 'Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
	await send(b, 'Emulation.setUserAgentOverride', { userAgent: UA, platform: 'iPhone' });
	}
	if (throttle > 1) await send(b, 'Emulation.setCPUThrottlingRate', { rate: throttle });
	await send(b, 'Page.addScriptToEvaluateOnNewDocument', { source: (CAP ? 'window.__glpCap = 1;' : '') + GLPROG_SRC });
	// the WebAssembly memory, for the heap size (the engine keeps it to itself)
	await send(b, 'Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
		const keep = (r) => { try { const i = r.instance || r; for (const k in i.exports) if (i.exports[k] instanceof WebAssembly.Memory) { window.__wasmMem = i.exports[k]; window.__wasmExp = i.exports; } } catch (e) {} return r; };
		const a = WebAssembly.instantiate, s = WebAssembly.instantiateStreaming;
		WebAssembly.instantiate = function () { return a.apply(this, arguments).then(keep); };
		if (s) WebAssembly.instantiateStreaming = function () { return s.apply(this, arguments).then(keep); };
		// frame times as the page sees them: the gap between the starts of two animation-frame
		// callbacks that did work (the engine's frame; a callback the engine skips takes ~0 ms)
		window.__ft = []; let last = 0;
		const R = window.requestAnimationFrame.bind(window);
		window.requestAnimationFrame = (cb) => R((ts) => { const t0 = performance.now(); cb(ts); if (performance.now() - t0 > 0.3) { if (last) window.__ft.push(+(t0 - last).toFixed(1)); last = t0; } });
	})();` });
	// audio underruns: the engine's mixer (streamed music / ambience) feeds an AudioWorklet from
	// the game's thread; a long frame empties its ring buffer and the worklet plays nothing (a
	// gap). The worklet's source gets a counter in its empty-buffer branch, plus the loudest
	// sample of the last chunk it played (silence before the gap: nobody hears it). The page's
	// fades (window.echoDuck, packaging/web/shell.html) are logged to weigh each gap by the gain
	// it played at. Also the longest frames (requestAnimationFrame gaps).
	await send(b, 'Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
		const au = window.__au = { gaps: [], buf: 0, rate: 0, runs: [] };
		window.__echoDuckLog = [];
		if (!window.AudioWorklet || !window.AudioWorkletNode) return;
		const am = AudioWorklet.prototype.addModule;
		AudioWorklet.prototype.addModule = function (url, opts) {
			if (!/\\.audio\\.worklet\\.js/.test(String(url))) return am.call(this, url, opts);      // (the export names it index.audio.worklet.js)
			const self = this;
			return fetch(url).then((r) => r.text()).then((src) => {
				const a = "this.output = new RingBuffer(p_data[0], p_data[0].length, false);";
				const r1 = "this.output.read(this.output_buffer);";
				const u = "// this.port.postMessage('Output buffer has not enough frames! Skipping output frame.');";
				if (!src.includes(a) || !src.includes(r1) || !src.includes(u)) { au.patch = 'no'; return am.call(self, url, opts); }
				src = src.replace(a, a + " this.port.postMessage({ cmd: '__au_buf', n: p_data[0].length, rate: sampleRate });")
					.replace(r1, r1 + " { let pk = 0; const ob = this.output_buffer; for (let i = 0; i < ob.length; i++) { const v = ob[i] < 0 ? -ob[i] : ob[i]; if (v > pk) pk = v; }" +
						" if (this.__un) { this.port.postMessage({ cmd: '__au_run', t: this.__ut, n: this.__un, peak: this.__upk }); this.__un = 0; } this.__pk = pk; }")
					.replace(u, "if (!this.__un) { this.__ut = currentTime; this.__upk = this.__pk || 0; } this.__un = (this.__un || 0) + 1;");
				au.patch = 'ok';
				return am.call(self, URL.createObjectURL(new Blob([src], { type: 'text/javascript' })), opts);
			});
		};
		const AWN = window.AudioWorkletNode;
		window.AudioWorkletNode = class extends AWN {
			constructor(ctx, name, o) {
				super(ctx, name, o);
				if (name !== 'godot-processor') return;
				au.ctx = ctx;
				this.port.addEventListener('message', (e) => {
					const d = e.data || {};
					if (d.cmd === '__au_buf') { au.buf = d.n; au.rate = d.rate; e.stopImmediatePropagation(); }
					else if (d.cmd === '__au_run') { au.runs.push([d.t, d.n, d.peak]); e.stopImmediatePropagation(); }
				});
			}
		};
		// the game's console lines on the audio clock: what was going on when a gap started
		au.log = [];
		const cl = console.log;
		console.log = function () {
			try { if (au.ctx && au.log.length < 4000) au.log.push([au.ctx.currentTime, String(arguments[0]).slice(0, 90)]); } catch (e) {}
			return cl.apply(this, arguments);
		};
		// story: every WebGL program link that blocks (a shader compiling mid-film), on the audio clock
		au.links = [];
		if (${story}) {
			const gp = WebGL2RenderingContext.prototype.getProgramParameter;
			WebGL2RenderingContext.prototype.getProgramParameter = function (p, n) {
				const s0 = performance.now(); const r = gp.call(this, p, n); const d = performance.now() - s0;
				if (n === 0x8B82 && d > 5 && au.ctx && au.links.length < 4000) au.links.push([au.ctx.currentTime, d]);
				return r;
			};
		}
		let last = 0;
		const frame = (t) => { if (last && t - last > 100) au.gaps.push([Math.round(t), Math.round(t - last), au.ctx ? +au.ctx.currentTime.toFixed(3) : -1]); last = t; requestAnimationFrame(frame); };
		requestAnimationFrame(frame);
	})();` });
	// every animation-frame callback timed (the engine's whole iteration runs in one): busy ms a
	// frame against the frame interval; the rest of the page's thread (audio, events, GC) is outside
	await send(b, 'Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
		const raf = window.requestAnimationFrame.bind(window);
		window.__raf = { busy: 0, n: 0, max: 0 };
		window.requestAnimationFrame = (cb) => raf((t) => { const t0 = performance.now(); try { cb(t); } finally { const d = performance.now() - t0; const r = window.__raf; if (d > 0.3) { r.busy += d; r.n++; if (d > r.max) r.max = d; } } });
	})();` });
	await send(b, 'Page.navigate', { url: base + '?stats' + (chase ? '&chase' : '') + (process.env.ECHO_QUERY || '') });     // (ECHO_QUERY="&hide=audio": probes, scripts/game.gd)
	if (!await waitFor(b, "getComputedStyle(document.getElementById('start')||document.body).display==='block'", 240000)) throw new Error('no start button');
	console.log('page: touch class', await js(b, "document.body.classList.contains('touch')"), '| start label:', await js(b, "document.getElementById('start').textContent"),
		'| iOS hint shown:', await js(b, "getComputedStyle(document.getElementById('ios')).display"));
	await shot('00_splash');
	const r = await js(b, "(()=>{const e=document.getElementById('start').getBoundingClientRect();return [e.x+e.width/2,e.y+e.height/2]})()");
	await tap(r[0], r[1]);
	const t0 = Date.now();
	if (!await waitFor(b, "!document.getElementById('status')", 240000)) throw new Error('the game never showed');
	// (under CPU throttling the page can drop its screen before the game's first frame: wait for it)
	for (let i = 0; i < 240 && !b.logs.some((l) => l.includes('[boot] first_frame')); i++) await sleep(500);
	console.log(`game up in ${((Date.now() - t0) / 1000).toFixed(1)} s`, await mem());
	b.logs.push('[mark] intro');
	await js(b, 'window.__ft && window.__ft.splice(0)');     // (the boot's long frames are not the intro's)
	await sleep(4000);
	await shot('01_intro');
	await sleep(8000);
	await shot('01b_intro');
	// hold a finger to skip the intro, where the title has nothing to tap (the browser's mouse
	// events for the finger land on the title once it is up: over a card they would pick it)
	// (a build that reports INTRO: hold again until the film has gone)
	for (let i = 0; i < 4; i++) {
		await touch('touchStart', [[380, 20]]);
		await sleep(4000);
		await touch('touchEnd', []);
		await sleep(2500);
		if (lastState() !== 'INTRO') break;
	}
	b.logs.push('[mark] intro over');
	await sleep(6000);
	await shot('02_title');
	await mem();
	// the title (its rows reported by the game), then the first-launch question ("Play the
	// guide?", scripts/tutorial.gd) over it
	if (!await where((u) => u.state === 'TITLE' && u.title && u.title['Loop heists'] && [0, 0], 60000)) throw new Error(`no title (state ${await uiState()})`);
	const askAt = await where((u, q) => mid(q, (u.ask || {}).Skip), 20000);
	await shot('02b_question');
	if (guide) {
		await tapUi('Play the guide', (u, q) => mid(q, (u.ask || {})['Play the guide']));
		await sleep(1500); await shot('02c_guide_play');
		const ok = await waitState('BRIEFING', 60000) || lastState() === 'PLAYING';
		await sleep(2500);
		await shot('03_guide_briefing');
		if (ok && await tapState('PLAYING', 60000)) {
			reached.push('PLAYING (the guide)');
			await sleep(3000);
			await shot('04_guide_step1');
			const [sx, sy] = await where((u, q) => ctr(q, u.stick));      // step 1 is moving: push the stick forward for 3 s
			await touch('touchStart', [[sx, sy]]);
			for (let i = 0; i < 12; i++) { await touch('touchMove', [[sx + 4, sy - 45]]); await sleep(250); }
			await touch('touchEnd', []);
			await sleep(2000);
			await shot('05_guide_moved');
			await sleep(6000);
			await shot('06_guide_later');
		}
		throw new Error('done');      // (the summary below runs in finally)
	}
	// Skip, then (a human's pause later) the training heist: Solo when the training card is the
	// selected one, else its card. A tap that does nothing is a game bug (the guide question's
	// finger once leaked onto the locked card under Skip, and Solo then played nothing)
	if (askAt) {
		// (the title's shader warm-up runs 1-2 s frames: the answer shows once the game's next frame runs)
		await tap(askAt[0], askAt[1]);
		const gone = await where((u) => !(u.ask || {}).Skip && [0, 0], 15000);
		if (!gone) { dead.push('Skip on the guide question did nothing'); throw new Error('the guide question stayed up'); }
		await sleep(500);
		await shot('02c_guide_skipped');
	}
	else console.log('no guide question (a returning visitor?)');
	if (story) {
		// "story": Settings (its first pages shot, then closed by the corner Back), then the Story row:
		// the film plays ~60 s (the intro's audio gaps are the report's INTRO lines), then it is skipped
		await tapUi('Settings', (u, q) => mid(q, (u.title || {}).Settings)); await sleep(2500); await shot('S1_settings');
		for (let i = 0; i < 3; i++) {     // scroll the one-column page by a finger drag
			await touch('touchStart', [[W * 0.5, H * 0.8]]);
			for (let k = 1; k <= 8; k++) { await touch('touchMove', [[W * 0.5, H * 0.8 - k * 25]]); await sleep(30); }
			await touch('touchEnd', []); await sleep(1500);
			await shot(`S${i + 2}_settings_scrolled`);
		}
		await tapUi('Back', back); await sleep(2000); await shot('S5_settings_closed');
		b.logs.push('[mark] intro');
		await tapUi('Story', (u, q) => u.state === 'TITLE' && mid(q, (u.title || {}).Story)); await sleep(1000);
		const ti = Date.now();
		while (Date.now() - ti < 120000 && lastState() !== 'INTRO') await sleep(500);
		console.log(`story: INTRO after ${((Date.now() - ti) / 1000).toFixed(1)} s`);
		const tw = Date.now();     // the film rolls once its shaders are warm (scripts/cinematic.gd web_warm)
		while (Date.now() - tw < 180000 && !b.logs.some((l) => l.includes('[intro] film starts'))) await sleep(250);
		console.log(`story: film starts after ${((Date.now() - tw) / 1000).toFixed(1)} s of warm-up`);
		// (a screenshot stalls the page for ~1 s: none inside the first 60 s of film, whose frames
		// and audio gaps are the point)
		await sleep(60000); await shot('S6_intro_60s');
		await sleep(4000); await shot('S7_intro_64s');
		await touch('touchStart', [[380, 20]]); await sleep(4000); await touch('touchEnd', []);
		b.logs.push('[mark] intro over');
		await sleep(4000); await shot('S8_after_story');
		throw new Error('done');
	}
	for (let attempt = 0; attempt < 3 && (await uiState()) === 'TITLE'; attempt++) {
		const q = await ui();
		const tc = trainingCard(q.u || {});
		if (tc < 0) throw new Error('no training card on the title');
		const solo = attempt === 0 && q.u.sel === tc;
		console.log(solo ? 'tap Solo (the training card is selected)' : `tap the training card (selected ${q.u.sel}, training ${tc})`);
		if (solo) await tapUi('Solo', (u, qq) => mid(qq, (u.title || {})['Loop heists']));
		else await tapUi('the training card', (u, qq) => mid(qq, (u.jobs || [])[tc]));
		const t0 = Date.now();
		while (Date.now() - t0 < 20000 && (await uiState()) === 'TITLE') await sleep(500);
		if ((await uiState()) === 'TITLE') {
			await shot(`02e_tap_did_nothing_${attempt}`);
			dead.push(`${solo ? 'Solo' : 'the training card'} (tap ${attempt + 1}) did nothing: ${b.logs.filter((l) => !l.includes('[stats]')).slice(-2).join(' | ')}`);
		}
	}
	if (await waitState('BRIEFING', 90000)) reached.push('BRIEFING (after Skip)');
	await shot('03_briefing');
	await mem();
	await shot('04_briefing_settled');
	if (await tapState('PLAYING', 60000)) reached.push('PLAYING (loop 1)');
	await sleep(3000);
	await shot('05_heist');
	// touch play: stick forward 4 s while dragging to look, then press Use
	const [sx, sy] = await where((u, q) => u.state === 'PLAYING' && ctr(q, u.stick));
	await touch('touchStart', [[sx, sy]]);
	for (let i = 0; i < 8; i++) { await touch('touchMove', [[sx + 4, sy - 40]]); await sleep(250); }
	await touch('touchStart', [[sx + 4, sy - 40], [W * 0.7, H * 0.4]]);
	for (let i = 0; i < 8; i++) { await touch('touchMove', [[sx + 4, sy - 40], [W * 0.7 + i * 6, H * 0.4]]); await sleep(250); }
	await shot('06_stick_and_look');
	await touch('touchEnd', []);
	await tapUi('Use', btn('p1_use'));
	await sleep(1500);
	await shot('07_after_use');
	// hold Ping and slide left: the wheel
	const [px, py] = await where(btn('p1_ping'));
	await touch('touchStart', [[px, py]]);
	await sleep(700);
	await touch('touchMove', [[px - 40, py]]);
	await sleep(500);
	await shot('08_ping_wheel');
	await touch('touchEnd', []);
	await sleep(1000);
	const [ex, ey] = await where(btn('p1_emote'));
	await touch('touchStart', [[ex, ey]]);
	await sleep(300);
	await touch('touchMove', [[ex, ey + 40]]);
	await sleep(500);
	await shot('09_emote_wheel');
	await touch('touchEnd', []);
	await sleep(2500);
	await shot('10_emote_played');
	// steady play for the frame rate (ECHO_CPUPROFILE=1: a CPU profile of it, self time per function)
	if (process.env.ECHO_CPUPROFILE === '1') await profile('heist', 8000);
	await js(b, 'window.__raf && Object.assign(window.__raf, { busy: 0, n: 0, max: 0, t0: performance.now() })');
	await sleep(20000);
	console.log('heist animation frames:', await js(b, "(()=>{const r=window.__raf;if(!r||!r.n)return 'none';const el=performance.now()-r.t0;return `${r.n} frames, busy ${(r.busy/r.n).toFixed(1)} ms a frame (max ${r.max.toFixed(0)}), interval ${(el/r.n).toFixed(1)} ms`})()"));
	await mem();
	await tapUi('Menu', btn('esc'));      // the pause menu
	await sleep(1500);
	await shot('11_pause');
	await mem();
	await tapUi('Back', back);        // the corner Back: closes the pause menu
	await sleep(1500);
	await shot('12_resumed');
	// hold Use for 1.5 s (a hold action: the ring fills when there is something to hold)
	const [ux, uy] = await where(btn('p1_use'));
	await touch('touchStart', [[ux, uy]]);
	await sleep(1500);
	await shot('13_use_held');
	await touch('touchEnd', []);
	// Done: this loop ends (solo: the rewind), the next loop starts with the echo
	await tapUi('Done', btn('p1_done'));
	await sleep(6000);
	await shot('14_after_done');
	console.log('state after Done:', await uiState());
	if (await tapState('PLAYING', 60000)) reached.push('PLAYING (loop 2)');
	await sleep(3000);
	await shot('15_loop2');
	// ECHO_RESULTS=1: Done loop after loop until the heist ends (the results / end screen)
	if (process.env.ECHO_RESULTS === '1') {
		for (let i = 0; i < 10 && !['WON', 'FAILED', 'OUT_OF_TURNS'].includes(lastState()); i++) {
			await tap(...rare(0, 1));
			await sleep(7000);
			if (lastState() === 'REWIND' || lastState() === 'BRIEFING') await tapState('PLAYING', 30000);
			await sleep(2000);
		}
		console.log('end state:', lastState());
		if (['WON', 'FAILED', 'OUT_OF_TURNS'].includes(lastState())) reached.push('RESULTS');
		await sleep(8000);
		await shot('16_results');
	}
	console.log(b.logs.filter((l) => l.includes('[stats] memory')).slice(-3).join('\n'));
	console.log(b.logs.filter((l) => l.includes('[boot]')).join('\n'));
	const stats = b.logs.filter((l) => l.includes('[stats]') && l.includes(' fps '));
	console.log(stats.slice(-14).join('\n'));
	fpsSummary();
	const errs = b.logs.filter((l) => /error|exception/i.test(l) && !/eosg|gdextension/i.test(l));
	console.log('errors:', errs.length ? errs.slice(0, 10).join('\n') : 'none');
	console.log(`peak memory: wasm heap ${(peak.wasm / 1048576).toFixed(0)} MB, JS heap ${(peak.js / 1048576).toFixed(0)} MB, CPU throttle ${throttle}x`);
	console.log('renderer:', await js(b, "(()=>{const g=document.createElement('canvas').getContext('webgl2');const d=g&&g.getExtension('WEBGL_debug_renderer_info');return d?g.getParameter(d.UNMASKED_RENDERER_WEBGL):''})()"));
} catch (e) {
	if (e.message === 'done') fpsSummary();
	if (e.message !== 'done') {
		console.log('FAILED', e.message);
		console.log(b.logs.slice(-30).join('\n'));
	}
} finally {
	// the checks: the page's view never changed, and the run got through the guide question to play
	try { await audioReport(); } catch (e) { console.log('audio report failed', e.message); }
	if (story && b.logs.some((l) => /\[stats\] INTRO fps/.test(l))) reached.push('INTRO (Story)');
	console.log('reached:', reached.join(', ') || 'nothing');
	const want = guide ? ['PLAYING (the guide)'] : story ? ['INTRO (Story)'] : ['BRIEFING (after Skip)', 'PLAYING (loop 1)', 'PLAYING (loop 2)'];
	// the idle title's still shot (web lite, scripts/game.gd) must cover the UI canvas exactly
	const stills = b.logs.filter((l) => l.includes('[stats] still shot'));
	const badStill = stills.filter((l) => { const m = l.match(/(\d+)x(\d+) on canvas (\d+)x(\d+)/); return !m || m[1] !== m[3] || m[2] !== m[4]; });
	if (badStill.length) viewBad.push('title still shot: ' + badStill[0]);
	console.log(`title still shots: ${stills.length}${stills.length ? ' (' + stills[0].replace(/.*still shot /, '') + ')' : ''}`);
	const miss = want.filter((w) => !reached.includes(w));
	// the split stems in play (?stats `stems N.NN`: the average number of extra stem players a
	// frame, per [stats] report): with the pretend chase they must have started
	const stemsAt = [];
	let st0 = '';
	for (const l of b.logs) {
		const m = l.match(/\[stats\] (\w+) fps/);
		if (m) st0 = m[1];
		const k = l.match(/\bstems (\d+\.\d+)/);
		if (k && st0 === 'PLAYING') stemsAt.push(Number(k[1]));
	}
	const chaseOn = b.logs.some((l) => l.includes('[audio] test chase: on'));
	console.log(`split stems in play: ${stemsAt.length} reports, max ${stemsAt.length ? Math.max(...stemsAt).toFixed(2) : '-'}, mean ${stemsAt.length ? (stemsAt.reduce((x, y) => x + y, 0) / stemsAt.length).toFixed(2) : '-'}` +
		` (${stemsAt.map((x) => x.toFixed(2)).join(' ')})${chase ? ` | pretend chase ${chaseOn ? 'ran' : 'NEVER STARTED'}` : ''}`);
	if (chase && reached.includes('PLAYING (loop 1)') && !(chaseOn && stemsAt.some((x) => x > 0))) miss.push('split stems in the chase (stems > 0)');
	if (dead.length) { console.log('TAPS THAT DID NOTHING:\n  ' + dead.join('\n  ')); miss.push(`${dead.length} tap(s) that did nothing`); }
	console.log(viewBad.length ? `VIEW CHANGED (was ${view0}):\n` + viewBad.join('\n') : `view steady: ${view0} (canvas px, CSS px, zoom, offset, window)`);
	console.log(miss.length || viewBad.length ? `PHONE CHECK FAILED${miss.length ? ': missed ' + miss.join(', ') : ''}` : 'PHONE CHECK PASSED');
	clearInterval(ftTimer);
	writeFileSync(join(out, 'log.txt'), b.logs.join('\n'));
	writeFileSync(join(out, 'frametimes.json'), JSON.stringify(FT));     // the whole console (the [stats] cpu ms/frame lines)
	writeFileSync(join(out, 'links.json'), JSON.stringify(GLP));
	if (CAP) { try { await drainCap(js, b, CAP); } catch (e) {} writeFileSync(join(out, 'shader_src.json'), JSON.stringify(CAP)); console.log('shader sources:', CAP.length); }
	try { console.log(await js(b, "window.echoPrelink ? window.echoPrelink.stats() : 'no prelink'")); } catch (e) {}
	close(b);
	setTimeout(() => process.exit(0), 2000);
}
