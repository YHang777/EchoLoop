// Start-up of the web demo: every main-thread block ("long task") from the page load to a
// responsive title, with the game's [boot] steps on the same clock (docs/WEB_DEMO.md, "Start-up").
// A block of more than a few seconds is what makes Chrome offer "Page unresponsive".
//   python tools/web/serve.py build/web_demo 8060      (in another shell)
//   ECHO_GPU=intel|1 [ECHO_HEADED=1] node tools/web/boot_check.mjs [url] [secs_after_title]
// Prints: time from the click to the first frame, the longest tasks after the click (start
// relative to the click, duration, which boot step they fall in) and the [boot] lines.
process.env.ECHO_WINDOW ||= '1600,900';
const { launch, send, js, waitFor, sleep, close } = await import('./cdp.mjs');
const base = process.argv[2] || 'http://127.0.0.1:8060/';
const AFTER = Number(process.argv[3] || 20);
const b = await launch(Number(process.env.ECHO_PORT || 9469), 'boot');     // (ECHO_PORT: another agent's run may hold 9469)
const KEYS = { Escape: 27 };
async function key(code, hold = 120) {
	const p = { code, key: code, windowsVirtualKeyCode: KEYS[code], nativeVirtualKeyCode: KEYS[code] };
	await send(b, 'Input.dispatchKeyEvent', { type: 'keyDown', ...p }); await sleep(hold);
	await send(b, 'Input.dispatchKeyEvent', { type: 'keyUp', ...p }); await sleep(300);
}
const click = async (x, y) => { for (const type of ['mousePressed', 'mouseReleased']) await send(b, 'Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); };
let ok = true;
try {
	await send(b, 'Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
		window.__lt = []; window.__bl = []; window.__mark = {};
		try { new PerformanceObserver((l) => { for (const e of l.getEntries()) window.__lt.push([e.startTime, e.duration]); })
			.observe({ type: 'longtask', buffered: true }); } catch (e) {}
		// ECHO_GLPROF: time spent inside each WebGL call (shader compiles stall the page here)
		if (${process.env.ECHO_GLPROF === '1'}) {
			window.__gl = {}; const P = WebGL2RenderingContext.prototype;
			for (const k of Object.getOwnPropertyNames(P)) {
				let f; try { f = P[k]; } catch (e) { continue; }
				if (typeof f !== 'function' || k === 'constructor') continue;
				P[k] = function () { const s = performance.now(); const r = f.apply(this, arguments); const d = performance.now() - s;
					const e = window.__gl[k] || (window.__gl[k] = [0, 0, 0]); e[0] += d; e[1]++; if (d > e[2]) e[2] = d; return r; };
			}
		}
		// ECHO_GLPROF: every program link (its shaders' #defines and a key for the shader body)
		if (${process.env.ECHO_GLPROF === '1'}) {
			const P = WebGL2RenderingContext.prototype; const src = new WeakMap(), att = new WeakMap(); window.__links = [];
			const mfl = '${process.env.ECHO_PATCH_MFL || ''}';     // (experiment: a smaller light loop, timing only)
			const ss = P.shaderSource; P.shaderSource = function (sh, s) { const xd = '${process.env.ECHO_PATCH_DEF || ''}'; if (xd && s.indexOf('light_process_omni') !== -1) { const nl = s.indexOf('\\n'); s = s.slice(0, nl + 1) + xd.split(',').map((d) => '#define ' + d + '\\n').join('') + s.slice(nl + 1); } if (mfl) s = s.replace(/#define MAX_FORWARD_LIGHTS \\d+u/, '#define MAX_FORWARD_LIGHTS ' + mfl + 'u'); src.set(sh, s); return ss.call(this, sh, s); };
			const as = P.attachShader; P.attachShader = function (p, sh) { (att.get(p) || att.set(p, []).get(p)).push(sh); return as.call(this, p, sh); };
			const gp = P.getProgramParameter; P.getProgramParameter = function (p, n) {
				const t = performance.now(); const r = gp.call(this, p, n); const d = performance.now() - t;
				if (n === 0x8B82 && !p.__seen) { p.__seen = 1; const ss2 = (att.get(p) || []).map((x) => src.get(x) || '');
					const fs = ss2[1] || ss2[0] || ''; const defs = (fs.match(/^#define [A-Z_0-9]+/gm) || []).map((x) => x.slice(8)).join(' ');
					const body = fs.replace(/^#define.*$/gm, ''); let h = 0; for (let i = 0; i < body.length; i += 7) h = (h * 31 + body.charCodeAt(i)) | 0;
					const un = (fs.match(/uniform [^;]*?(\w+)\s*;/g) || []).slice(-3).join('|').replace(/uniform /g, '').slice(0, 80);
					const mfl = (fs.match(/#define MAX_FORWARD_LIGHTS[^\\n]*/) || [''])[0]; window.__links.push([t, d, h, defs, fs.length, un, mfl]); }
				return r; };
		}
		const L = console.log.bind(console);
		console.log = function () { const m = Array.prototype.join.call(arguments, ' ');
			if (m.indexOf('[boot]') >= 0) window.__bl.push([performance.now(), m]); return L.apply(console, arguments); };
	})();` });
	await send(b, 'Page.navigate', { url: base });
	if (!await waitFor(b, "getComputedStyle(document.getElementById('start')||document.body).display==='block'", 300000)) throw new Error('no start button');
	console.log('GPU:', await js(b, 'window.echoGpu().name'));
	const ready = await js(b, 'performance.now()');
	console.log(`start button after ${(ready / 1000).toFixed(1)} s (download + compile)`);
	const pre = await js(b, 'window.__lt.slice()');
	const r = await js(b, "(()=>{const e=document.getElementById('start').getBoundingClientRect();return [e.x+e.width/2,e.y+e.height/2]})()");
	const prof = process.env.ECHO_CPUPROF === '1';     // a CPU profile of the click's first seconds (self time by function)
	if (prof) { await send(b, 'Profiler.enable'); await send(b, 'Profiler.setSamplingInterval', { interval: 2000 }); await send(b, 'Profiler.start'); }
	const tc = await js(b, 'performance.now()');
	await click(r[0], r[1]);     // (returns once the page has handled it)
	if (prof) {
		await sleep(Number(process.env.ECHO_CPUPROF_S || 3) * 1000);
		const p = (await send(b, 'Profiler.stop')).result.profile;
		const self = new Map(); const byId = new Map(p.nodes.map((n) => [n.id, n]));
		const dt = p.timeDeltas; let tot = 0;
		for (let i = 0; i < p.samples.length; i++) { const n = byId.get(p.samples[i]); const k = n.callFrame.functionName || '(anon ' + n.callFrame.url.split('/').pop() + ')';
			self.set(k, (self.get(k) || 0) + (dt[i] || 0)); tot += dt[i] || 0; }
		console.log(`CPU profile, ${(tot / 1e6).toFixed(1)} s, self time:`);
		for (const [k, v] of [...self].sort((a, c) => c[1] - a[1]).slice(0, 25)) console.log(`  ${(v / 1000).toFixed(0)} ms  ${k}`);
	}
	if (!await waitFor(b, "window.__bl.some(x=>x[1].indexOf('first_frame')>=0)", 300000)) { ok = false; console.log('no first frame in 300 s'); }
	const ff = await js(b, "(window.__bl.find(x=>x[1].indexOf('first_frame')>=0)||[0])[0]");
	console.log(`click -> first frame ${((ff - tc) / 1000).toFixed(1)} s`);
	await sleep(6000);
	const marks = [];
	const mark = async (m) => marks.push([await js(b, 'performance.now()'), m]);
	await mark('click canvas'); await click(400, 40);
	if (process.env.ECHO_INTRO === '1') {     // a build that opens with the story film (before 2026-12-25)
		await mark('hold Esc');
		await key('Escape', 6000);      // skip the story intro
	}
	await sleep(3000);
	await mark('Esc (guide question)'); await key('Escape');            // the guide question: Skip
	await mark('title');
	await sleep(AFTER * 1000);
	const lt = await js(b, 'window.__lt.slice()');
	const bl = await js(b, 'window.__bl.slice()');
	const ev = [...bl.map(([t, m]) => [t, 'boot ' + (m.match(/\[boot\] (\w+)/) || [])[1]]), ...marks].sort((a, c) => a[0] - c[0]);
	const stepAt = (t) => { let s = 'before engine'; for (const [bt, m] of ev) if (bt <= t) s = 'after ' + m; return s; };
	const post = lt.filter(([s]) => s >= tc - 50);
	const tot = post.reduce((a, [, d]) => a + d, 0);
	console.log(`long tasks before the click: ${pre.length}, longest ${Math.max(0, ...pre.map((x) => x[1])).toFixed(0)} ms`);
	console.log(`long tasks after the click: ${post.length}, total ${(tot / 1000).toFixed(1)} s, longest ${Math.max(0, ...post.map((x) => x[1])).toFixed(0)} ms`);
	for (const [s, d] of [...post].sort((a, c) => c[1] - a[1]).slice(0, 12).sort((a, c) => a[0] - c[0])) {
		console.log(`  +${((s - tc) / 1000).toFixed(2)} s  ${d.toFixed(0)} ms  (${stepAt(s)})`);
	}
	for (const [t, m] of bl) console.log(`  [${((t - tc) / 1000).toFixed(2)} s] ${m}`);
	for (const [t, m] of marks) console.log(`  [${((t - tc) / 1000).toFixed(2)} s] (input) ${m}`);
	if (process.env.ECHO_GLPROF === '1') {
		const gl = await js(b, 'window.__gl');
		console.log('WebGL time by call (ms total, count, max):');
		for (const [k, v] of Object.entries(gl).sort((a, c) => c[1][0] - a[1][0]).slice(0, 12)) console.log(`  ${k} ${v[0].toFixed(0)} ${v[1]} ${v[2].toFixed(0)}`);
	}
	if (process.env.ECHO_GLPROF === '1') {
		const links = await js(b, 'window.__links');
		const { writeFileSync } = await import('node:fs');
		writeFileSync(process.env.ECHO_LINKS || 'links.json', JSON.stringify({ tc, marks, links }));
		console.log('program links:', links.length, 'total', (links.reduce((a, x) => a + x[1], 0) / 1000).toFixed(1), 's; unique shader bodies', new Set(links.map((x) => x[2])).size);
	}
	const late = post.filter(([s]) => s > ff + 2000);
	console.log(`after the first frame +2 s: ${late.length} long tasks, longest ${Math.max(0, ...late.map((x) => x[1])).toFixed(0)} ms`);
	console.log('LONGEST_MS', Math.max(0, ...post.map((x) => x[1])).toFixed(0), 'FIRST_FRAME_S', ((ff - tc) / 1000).toFixed(1));
} catch (e) {
	ok = false;
	console.log('error:', e.message);
} finally {
	if (process.env.ECHO_LOG) { const { writeFileSync } = await import('node:fs'); writeFileSync(process.env.ECHO_LOG, b.logs.join('\n')); }
	const ex = b.logs.filter((l) => l.includes('[exception]') || /ERROR/.test(l));
	if (ex.length) console.log('errors:\n' + ex.slice(0, 8).join('\n'));
	close(b);
	await sleep(2500);
	process.exit(ok ? 0 : 1);
}
