// Frame rate of the desktop web demo, screen by screen (docs/WEB_DEMO.md, "Built-in GPU check").
// Headless Chrome / Edge at 1920x1080 on the real GPU, sound muted; every browser frame's time is
// recorded by the page (a requestAnimationFrame wrapper), so each screen gets an average fps and a
// 1% low (the mean frame time of the slowest 1% of frames, as fps). Plays: the title (idle, then
// live with the mouse moving), the hideout, the first training heist (briefing, then walking) and
// a Casing job (walking). Prints the adapter Chrome really used (WEBGL_debug_renderer_info).
//   python tools/web/serve.py build/web_demo 8060      (in another shell)
//   ECHO_GPU=intel node tools/web/fps_check.mjs [out_dir] [url] [secs]
// ECHO_GPU=intel: the built-in GPU on a two-GPU laptop (--force_low_power_gpu); =1: the default
// (fast) GPU. The page's ?stats lines (draws, per-step CPU ms) are printed per screen too.
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';

process.env.ECHO_WINDOW ||= '1920,1080';
const { launch, send, js, waitFor, sleep, close } = await import('./cdp.mjs');
const { GLPROG_SRC, glprogSummary, drainCap } = await import('./glprog.mjs');
const out = process.argv[2] || 'build/fps_check';
const base = process.argv[3] || 'http://127.0.0.1:8060/';
const SECS = Number(process.argv[4] || 20);
mkdirSync(out, { recursive: true });
const W = 1920, H = 1080;

const b = await launch(Number(process.env.ECHO_PORT || 9467), 'fps');     // (ECHO_PORT: another agent's run may hold 9467)
const results = [];
// program links by the scene the game last reported (tools/web/glprog.mjs), drained every second
const GLP = {};
let scene = 'BOOT';
const glpTimer = setInterval(async () => {
	try { const l = await js(b, 'window.__glp ? window.__glp.links.splice(0) : []'); if (l && l.length) (GLP[scene + '/' + (lastState() || '-')] ||= []).push(...l);
		await drainCap(js, b, CAP); } catch (e) {}
}, 1000);
// ECHO_GLSRC=1: every program's sources too (out_dir/shader_src.json, for tools/web/shader_manifest.mjs)
const CAP = process.env.ECHO_GLSRC === '1' ? [] : null;
const shot = async (name) => {
	const r = await send(b, 'Page.captureScreenshot', { format: 'png' });
	if (r.result?.data) writeFileSync(join(out, name + '.png'), Buffer.from(r.result.data, 'base64'));
};
const KEYS = { Enter: 13, Escape: 27, KeyS: 83, KeyW: 87, KeyA: 65, KeyD: 68, KeyE: 69, KeyH: 72, Space: 32 };
const keyEv = (type, code) => {
	const k = code.startsWith('Key') ? code.slice(3).toLowerCase() : (code === 'Space' ? ' ' : code);
	return send(b, 'Input.dispatchKeyEvent', { type, code, key: k, windowsVirtualKeyCode: KEYS[code], nativeVirtualKeyCode: KEYS[code],
		text: type === 'keyDown' && k.length === 1 ? k : undefined });
};
async function key(code, hold = 120) { await keyEv('keyDown', code); await sleep(hold); await keyEv('keyUp', code); await sleep(400); }
const mouse = (type, x, y) => send(b, 'Input.dispatchMouseEvent', { type, x, y, button: type === 'mouseMoved' ? 'none' : 'left', clickCount: 1 });
const lastState = () => { const l = b.logs.filter((x) => x.includes('[stats]') && x.includes(' fps ')).pop() || ''; return (l.match(/\[stats\] (\w+) fps/) || [])[1] || ''; };
async function waitState(st, ms) {
	const t0 = Date.now();
	while (Date.now() - t0 < ms) { if (lastState() === st) return true; await sleep(1000); }
	console.log(`timeout waiting for ${st} (now ${lastState()})`);
	return false;
}

// Measures `secs` seconds of frames while `act` (optional) runs; prints and keeps the numbers.
async function measure(name, secs = SECS, act = null) {
	scene = name;
	await sleep(1500);     // let a screen change settle (the first frames compile shaders)
	const l0 = b.logs.length;
	await js(b, 'window.__ft = []; window.__busy = [];');
	const trace = (process.env.ECHO_TRACE_SCENES || '').split(',').includes(name);     // a Chrome trace: time by thread and event
	let tev = [], tdone = null;
	if (trace) {
		b.onEvent = (d) => { if (d.method === 'Tracing.dataCollected') tev.push(...d.params.value); else if (d.method === 'Tracing.tracingComplete') tdone && tdone(); };
		await send(b, 'Tracing.start', { traceConfig: { includedCategories: ['toplevel', 'gpu', 'viz', 'cc', 'blink', 'v8', 'disabled-by-default-devtools.timeline', 'disabled-by-default-gpu.service', 'gpu.angle'] }, transferMode: 'ReportEvents' });
	}
	const prof = (process.env.ECHO_PROF_SCENES || '').split(',').includes(name);     // a CPU profile of this screen
	if (prof) { await send(b, 'Profiler.enable'); await send(b, 'Profiler.setSamplingInterval', { interval: 1000 }); await send(b, 'Profiler.start'); }
	const t0 = Date.now();
	let stop = false;
	const job = act ? (async () => { while (!stop) await act(); })() : null;
	while (Date.now() - t0 < secs * 1000) await sleep(250);
	stop = true;
	if (job) await job;
	if (trace) {
		await new Promise((r) => { tdone = r; send(b, 'Tracing.end'); });
		const tn = new Map();     // pid:tid -> thread name
		for (const e of tev) if (e.ph === 'M' && e.name === 'thread_name') tn.set(e.pid + ':' + e.tid, e.args.name);
		const agg = new Map();
		for (const e of tev) {
			if (e.ph !== 'X' || !e.dur) continue;
			const k = (tn.get(e.pid + ':' + e.tid) || e.tid) + ' | ' + e.name;
			const a = agg.get(k) || [0, 0, 0]; a[0] += e.dur; a[1]++; a[2] = Math.max(a[2], e.dur); agg.set(k, a);
		}
		console.log(`  trace ${name}: ${tev.length} events; time by thread | event (ms total, count, max ms):`);
		for (const [k, v] of [...agg].sort((a, c) => c[1][0] - a[1][0]).slice(0, 40)) console.log(`    ${(v[0] / 1000).toFixed(0)}  ${v[1]}  ${(v[2] / 1000).toFixed(1)}  ${k}`);
		b.onEvent = null;
	}
	if (prof) {
		const p = (await send(b, 'Profiler.stop')).result.profile;
		const self = new Map(); const byId = new Map(p.nodes.map((n) => [n.id, n])); let tot = 0;
		for (let i = 0; i < p.samples.length; i++) { const n = byId.get(p.samples[i]); const k = n.callFrame.functionName || '(anon)';
			self.set(k, (self.get(k) || 0) + (p.timeDeltas[i] || 0)); tot += p.timeDeltas[i] || 0; }
		console.log(`  CPU profile ${name}: ${(tot / 1e6).toFixed(1)} s`);
		for (const [k, v] of [...self].sort((a, c) => c[1] - a[1]).slice(0, 30)) console.log(`    ${(100 * v / tot).toFixed(1)}%  ${k}`);
	}
	if (process.env.ECHO_GLCOUNT === '1') {
		const gc = await js(b, 'window.__gc'); await js(b, 'window.__gc = {}');
		const nf = Math.max(1, (await js(b, 'window.__ft.length')) || 1);
		const ent = Object.entries(gc || {});
		const tot = ent.filter(([k]) => k[0] !== '@').reduce((a, x) => a + x[1], 0);
		console.log(`  WebGL calls a drawn frame: ${(tot / nf).toFixed(0)} (by program bound: ${ent.filter(([k]) => k[0] === '@').map(([k, v]) => `${k.slice(1)} ${(v / nf).toFixed(0)}`).join(', ')}); ` +
			ent.filter(([k]) => k[0] !== '@').sort((a, c) => c[1] - a[1]).slice(0, 16).map(([k, v]) => `${k} ${(v / nf).toFixed(1)}`).join(', '));
	}
	if (process.env.ECHO_GLPARAM === '1') {
		const gp = await js(b, 'window.__gp'); await js(b, 'window.__gp = {}');
		for (const [k, v] of Object.entries(gp || {}).sort((a, c) => c[1][1] - a[1][1]).slice(0, 6)) console.log(`  getParameter 0x${(+k).toString(16)}: ${v[0]} calls, ${v[1].toFixed(0)} ms  ${v[2]}`);
	}
	const ft = (await js(b, 'window.__ft.slice(1)')) || [];
	const busy = (await js(b, 'window.__busy.slice(1)')) || [];
	const n = ft.length;
	const tot = ft.reduce((a, x) => a + x, 0);
	const sorted = [...ft].sort((a, c) => c - a);
	const k = Math.max(1, Math.floor(n / 100));
	const low1 = 1000 / (sorted.slice(0, k).reduce((a, x) => a + x, 0) / k);
	const avg = n ? 1000 * n / tot : 0;
	const busyAvg = busy.length ? busy.reduce((a, x) => a + x, 0) / busy.length : 0;
	const statLines = b.logs.slice(l0).filter((x) => x.includes('[stats]') && x.includes(' fps '));
	const draws = statLines.map((x) => +(x.match(/draws (\d+)/) || [])[1]).filter((x) => x > 0);
	const r = { name, frames: n, avg: +avg.toFixed(1), low1: +low1.toFixed(1), worst_ms: +(sorted[0] || 0).toFixed(1), over100: ft.filter((x) => x > 100).length,
		game_ms: +busyAvg.toFixed(2), draws: draws.length ? Math.max(...draws) : 0, state: lastState() };
	results.push(r);
	console.log('MEASURE', JSON.stringify(r));
	for (const x of statLines.slice(-2)) console.log('   ', x);
	const profl = b.logs.slice(l0).filter((x) => x.includes('[stats] cpu ms') || x.includes('[stats] render cpu')).slice(-2);
	for (const x of profl) console.log('   ', x.slice(0, 300));
	await shot(name);
	return r;
}
// walking in a heist: W held, the view turning slowly with the mouse, a sidestep now and then
let walkT = 0;
async function walk() {
	await keyEv('keyDown', 'KeyW');
	for (let i = 0; i < 8; i++) { await mouse('mouseMoved', W / 2 + ((walkT++ % 40) < 20 ? 30 : -30), H / 2); await sleep(120); }
	await keyEv('keyUp', 'KeyW');
	const side = walkT % 80 < 40 ? 'KeyA' : 'KeyD';
	await keyEv('keyDown', side); await sleep(500); await keyEv('keyUp', side);
}
// the walkable hideout: W held while the view turns, then a step back (it stays in the room)
async function hideoutWalk() {
	await keyEv('keyDown', 'KeyW');
	for (let i = 0; i < 6; i++) { await mouse('mouseMoved', W / 2 + ((walkT++ % 2) ? 40 : -40), H / 2); await sleep(120); }
	await keyEv('keyUp', 'KeyW');
	await keyEv('keyDown', 'KeyS'); await sleep(700); await keyEv('keyUp', 'KeyS');
}
// a load curtain (window.__echoCurtain, ?stats: scripts/load_curtain.gd) that comes up, then lifts
async function waitCurtain(ms) {
	const t0 = Date.now();
	while (Date.now() - t0 < 8000 && !await js(b, '!!window.__echoCurtain')) await sleep(250);
	while (Date.now() - t0 < ms && await js(b, '!!window.__echoCurtain')) await sleep(500);
	console.log(`curtain lifted after ${((Date.now() - t0) / 1000).toFixed(1)} s`);
}
let wig = 0;
async function wiggle() { wig++; await mouse('mouseMoved', 40 + (wig % 30) * 3, H - 60); await sleep(100); }

try {
	await send(b, 'Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 1, mobile: false });
	await send(b, 'Page.addScriptToEvaluateOnNewDocument', { source: (CAP ? 'window.__glpCap = 1;' : '') + GLPROG_SRC });
	// the time between frames the game really drew (its callback made a WebGL draw or clear:
	// under its 60 cap the engine skips some browser frames), and how long each of those ran
	await send(b, 'Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
		window.__ft = []; window.__busy = []; let last = 0, drew = false;
		const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
		if (P) for (const f of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements', 'clear', 'blitFramebuffer']) {
			const o = P[f]; P[f] = function () { drew = true; return o.apply(this, arguments); };
		}
		if (${process.env.ECHO_GLCOUNT === '1'}) {     // WebGL calls by name (each one is work in Chrome's GPU process)
			window.__gc = {}; const P = WebGL2RenderingContext.prototype;
			for (const k of Object.getOwnPropertyNames(P)) { let f; try { f = P[k]; } catch (e) { continue; }
				if (typeof f !== 'function' || k === 'constructor') continue;
				P[k] = function () { window.__gc[k] = (window.__gc[k] || 0) + 1;
					if (k === 'useProgram') window.__gk = (arguments[0] && arguments[0].__kind) || 'other';
					const q = '@' + (window.__gk || '-'); window.__gc[q] = (window.__gc[q] || 0) + 1;     // (by the kind of program bound: scene / canvas / sky / other)
					return f.apply(this, arguments); }; }
		}
		if (${process.env.ECHO_GLPARAM === '1'}) {     // which getParameter calls a frame makes (each can be a GPU-process round trip)
			window.__gp = {}; const gp = WebGL2RenderingContext.prototype.getParameter;
			WebGL2RenderingContext.prototype.getParameter = function (p) { const t = performance.now(); const r = gp.call(this, p);
				const e = window.__gp[p] || (window.__gp[p] = [0, 0, String(new Error().stack).split('\\n').slice(2, 5).join(' < ').replace(/\\s+/g, ' ').slice(0, 200)]); e[0]++; e[1] += performance.now() - t; return r; };
		}
		const R = window.requestAnimationFrame.bind(window);
		window.requestAnimationFrame = (cb) => R((t) => {
			drew = false;
			const s = performance.now(); cb(t); const e = performance.now();
			if (drew) { if (last) { window.__ft.push(s - last); window.__busy.push(e - s); } last = s; }
		});
	})();` });
	// ECHO_CPU_SLOW=2: Chrome's CPU throttling (the page's main thread runs N times slower), for a slower PC
	if (process.env.ECHO_CPU_SLOW) await send(b, 'Emulation.setCPUThrottlingRate', { rate: Number(process.env.ECHO_CPU_SLOW) });
	await send(b, 'Page.navigate', { url: base + '?stats' + (process.env.ECHO_QUERY || '') });     // ECHO_QUERY: e.g. &hide=pools
	if (!await waitFor(b, "getComputedStyle(document.getElementById('start')||document.body).display==='block'", 240000)) throw new Error('no start button');
	const gpu = await js(b, 'JSON.stringify(window.echoGpu())');
	console.log('GPU (page echoGpu):', gpu);
	const r = await js(b, "(()=>{const e=document.getElementById('start').getBoundingClientRect();return [e.x+e.width/2,e.y+e.height/2]})()");
	await mouse('mousePressed', r[0], r[1]); await mouse('mouseReleased', r[0], r[1]);
	if (!await waitFor(b, "!document.getElementById('status')", 240000)) throw new Error('the game never showed');
	console.log('canvas', await js(b, "(()=>{const c=document.getElementById('canvas');return c.width+'x'+c.height})()"));
	await sleep(15000);
	await mouse('mousePressed', W / 2, 40); await mouse('mouseReleased', W / 2, 40);
	// ECHO_INTRO=1: a build that opens with the story film (before 2026-12-25): hold Esc to skip it
	if (process.env.ECHO_INTRO === '1') { await key('Escape', 6000); await sleep(4000); }
	else await sleep(3000);
	await key('Escape');             // the first-launch "Play the guide?" question: Skip
	await sleep(3000);
	await shot('00_title');
	console.log(b.logs.filter((x) => x.includes('[stats] settings')).slice(-1)[0] || '');
	await measure('title_idle', 30);              // the still title shot, a peek or two over it
	await measure('title_live', SECS, wiggle);    // the live title (mouse moving)
	await measure('title_keys', 12, async () => { await key(walkT++ % 2 ? 'KeyA' : 'KeyD'); await sleep(500); });   // job cards changing
	if (process.env.ECHO_ONLY === 'title') throw new Error('ECHO_ONLY=title: stopped after the title');
	await key('KeyS'); await key('KeyS'); await key('Enter');        // (past The Rush) Jobs & hideout: the walkable hideout (its first visit's tour runs behind the curtain)
	await waitCurtain(60000);
	await sleep(2000);
	await measure('hideout', SECS, hideoutWalk);  // walking the room, looking round
	// back to the title: Esc opens the hideout's Esc menu (Resume, Settings, Back to title)
	await key('Escape'); await sleep(800);
	await key('KeyS'); await key('KeyS'); await key('Enter');
	if (!await waitState('TITLE', 30000) || !await waitFor(b, '!window.__echoCurtain', 30000)) console.log('the hideout did not go back to the title');
	await sleep(8000);
	await shot('03_title_back');
	await key('KeyW');                            // Loop heists (one up from Jobs & hideout)
	await key('Enter');                            // Solo: training heist 1
	await waitState('BRIEFING', 90000);
	await measure('training_briefing', 10);
	for (let i = 0; i < 6 && lastState() !== 'PLAYING'; i++) { await key('Enter'); await sleep(3000); }
	if (lastState() !== 'PLAYING') throw new Error('NOT IN THE HEIST (' + lastState() + '): did the title menu change?');
	await measure('training_walk', SECS, walk);
	if (process.env.ECHO_CASING !== '1') throw new Error('done after the training heist (ECHO_CASING=1 goes on to a Casing job)');
	// back to the title: Esc, the pause menu's last row (Leave to title)
	await key('Escape'); await sleep(800);
	for (let i = 0; i < 3; i++) await key('KeyS');     // Resume, Settings, Restart loop, Leave to title
	await key('Enter');
	await waitState('TITLE', 30000);
	await sleep(2000);
	await key('KeyD');                             // the Casing card
	await shot('04_title_casing');
	await key('Enter');
	await waitState('BRIEFING', 120000);
	await measure('casing_briefing', 10);
	for (let i = 0; i < 6 && lastState() !== 'PLAYING'; i++) { await key('Enter'); await sleep(3000); }
	await measure('casing_walk', SECS, walk);
} catch (e) {
	console.log('error:', e.message);
} finally {
	console.log('\n| Screen | avg fps | 1% low | worst frame ms | frames > 100 ms | game callback ms | draws |');
	for (const r of results) console.log(`| ${r.name} | ${r.avg} | ${r.low1} | ${r.worst_ms} | ${r.over100} | ${r.game_ms} | ${r.draws} |`);
	clearInterval(glpTimer);
	try { const l = await js(b, 'window.__glp ? window.__glp.links.splice(0) : []'); if (l && l.length) (GLP[scene + '/' + (lastState() || '-')] ||= []).push(...l); } catch (e) {}
	console.log(glprogSummary(GLP));
	writeFileSync(join(out, 'links.json'), JSON.stringify(GLP));
	if (CAP) { try { await drainCap(js, b, CAP); } catch (e) {} writeFileSync(join(out, 'shader_src.json'), JSON.stringify(CAP)); console.log('shader sources:', CAP.length); }
	try { console.log(await js(b, "window.echoPrelink ? window.echoPrelink.stats() : 'no prelink'")); } catch (e) {}
	const ex = b.logs.filter((l) => l.includes('[exception]') || /SCRIPT ERROR|ERROR:/.test(l));
	if (ex.length) console.log('errors:\n' + ex.slice(0, 10).join('\n'));
	writeFileSync(join(out, 'log.txt'), b.logs.join('\n'));
	close(b);
	await sleep(2500);
	process.exit(0);
}
