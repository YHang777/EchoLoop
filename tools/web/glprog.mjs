// Shader program links in the page (docs/WEB_DEMO.md, "Shader first use"): every WebGL program
// the engine links, how long the page's thread waited for it (the compile / link status queries
// are where Chrome waits for ANGLE's Direct3D compiler), which frame it fell in, and a key for its
// shader body (the material's code, #defines stripped) and its #defines (the variant). Used by
// phone_check.mjs and fps_check.mjs; the tools drain window.__glp every second and file each link
// under the scene the game last reported.
export const GLPROG_SRC = `(() => {
	const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
	if (!P) return;
	const src = new WeakMap(), att = new WeakMap();
	const g = window.__glp = { links: [], frame: 0, wait: 0, ext: [], cap: [] };
	const R = window.requestAnimationFrame.bind(window);
	const tick = () => { g.frame++; R(tick); }; R(tick);
	const cs = P.createShader; P.createShader = function (ty) { const sh = cs.call(this, ty); if (sh) sh.__ty = ty; return sh; };
	const ss = P.shaderSource; P.shaderSource = function (sh, s) { src.set(sh, s); return ss.call(this, sh, s); };
	const as = P.attachShader; P.attachShader = function (p, sh) { (att.get(p) || att.set(p, []).get(p)).push(sh); return as.call(this, p, sh); };
	// (bound attribute locations and transform feedback varyings are part of a program's cache key)
	const ba = P.bindAttribLocation; P.bindAttribLocation = function (p, i, n) { (p.__ba || (p.__ba = [])).push([i, n]); return ba.call(this, p, i, n); };
	const tf = P.transformFeedbackVaryings; P.transformFeedbackVaryings = function (p, v, m) { p.__tf = [Array.from(v), m]; return tf.call(this, p, v, m); };
	const ge = P.getExtension; P.getExtension = function (n) { if (g.ext.indexOf(n) < 0) g.ext.push(n); return ge.call(this, n); };
	// time waited in the calls that block on a compile or a link (the first status query of each)
	const gs = P.getShaderParameter; P.getShaderParameter = function (sh, n) {
		const t = performance.now(); const r = gs.call(this, sh, n); const d = performance.now() - t; g.wait += d;
		if (n === 0x8B81) sh.__w = (sh.__w || 0) + d;
		return r; };
	const hash = (s) => { let h = 0; for (let i = 0; i < s.length; i += 3) h = (h * 31 + s.charCodeAt(i)) | 0; return (h >>> 0).toString(36); };
	const gp = P.getProgramParameter; P.getProgramParameter = function (p, n) {
		const t = performance.now(); const r = gp.call(this, p, n); const d = performance.now() - t; g.wait += d;
		if (n === 0x8B82 && !p.__seen) {
			p.__seen = 1;
			const sh = att.get(p) || [];
			const vsh = sh.find((x) => x.__ty === 0x8B31), fsh = sh.find((x) => x.__ty === 0x8B30);     // (the engine attaches the fragment shader first)
			const vs = src.get(vsh) || '', fs = src.get(fsh) || '';
			const defs = (fs.match(/^#define [A-Za-z_0-9]+/gm) || []).map((x) => x.slice(8));
			const body = hash(vs.replace(/^#define.*\\n/gm, '').replace(/\\n+/g, '\\n') + fs.replace(/^#define.*\\n/gm, '').replace(/\\n+/g, '\\n'));
			const kind = /light_process_omni|LIGHT_/.test(fs) ? 'scene' : /canvas|MODE_NINEPATCH|draw_data/.test(vs) ? 'canvas' : /sky|cubemap|radiance/.test(fs) ? 'sky' : 'other';
			const cw = sh.reduce((a, x) => a + (x.__w || 0), 0);
			if (window.__glpSrc && Object.keys(g.src || (g.src = {})).length < 600) g.src[hash(vs + fs)] = [vs, fs];
			// ECHO_GLSRC (window.__glpCap): every program in link order with the game's scene then
			// (window.__echoScene, set by the game: scripts/web_boot.gd), for tools/web/shader_manifest.mjs
			if (window.__glpCap) g.cap.push([window.__echoScene || 'boot', vs, fs, p.__ba || [], p.__tf || null]);
			g.links.push({ t: +t.toFixed(1), f: g.frame, ms: +(d + cw).toFixed(1), body, kind, defs: defs.join(' '), key: hash(vs + fs), sc: window.__echoScene || '', cu: (window.__echoCurtain || document.getElementById('status')) ? 1 : 0, pre: window.echoPrelink ? window.echoPrelink.has(vs, fs) : -1 });
		}
		return r; };
})();`;

// a summary of links per scene: count, ms in all, the longest, distinct shader bodies and variants
export function glprogSummary(byScene) {
	const rows = [];
	const seenKey = new Set();
	for (const [k, a] of Object.entries(byScene)) {
		if (!a.length) continue;
		const ms = a.reduce((x, y) => x + y.ms, 0);
		const bodies = new Set(a.map((x) => x.body)).size;
		const kinds = {};
		for (const x of a) kinds[x.kind] = (kinds[x.kind] || 0) + 1;
		const frames = {};
		for (const x of a) frames[x.f] = (frames[x.f] || 0) + x.ms;
		const heavy = Object.values(frames).filter((v) => v > 100).length;
		const worstFrame = Math.max(...Object.values(frames));
		const again = a.filter((x) => seenKey.has(x.key)).length;
		for (const x of a) seenKey.add(x.key);
		rows.push(`${k}: ${a.length} links, ${ms.toFixed(0)} ms (longest ${Math.max(...a.map((x) => x.ms)).toFixed(0)} ms), ${bodies} shader bodies, ` +
			`${Object.entries(kinds).map(([q, n]) => q + ' ' + n).join(' / ')}; frames with >100 ms of links ${heavy} (worst ${worstFrame.toFixed(0)} ms)` +
			(again ? `; ${again} relinked (same source as an earlier link)` : ''));
		// the ones a player could see: linked with no loading curtain or start screen over the game
		// (window.__echoCurtain, set by scripts/load_curtain.gd under ?stats; real links, not the page's stubs)
		const seen = a.filter((x) => x.cu === 0 && x.ms >= 3);
		if (seen.length && k !== 'LOADING' && k !== 'BOOT')
			rows.push(`  ${k} in view: ${seen.length} links, ${seen.reduce((x, y) => x + y.ms, 0).toFixed(0)} ms (` +
				seen.slice(0, 12).map((x) => `${x.ms.toFixed(0)} ${x.body}${/BASE_PASS/.test(x.defs) ? '' : ' pre'}`).join(', ') + (seen.length > 12 ? ', …' : '') + ')');
	}
	return 'program links by scene:\n  ' + rows.join('\n  ');
}

// ECHO_GLSRC: the captured programs, a few at a time (each is ~200 KB of source; one big
// Runtime.evaluate answer can drop the DevTools connection)
let draining = false;
export async function drainCap(js, b, cap) {
	if (!cap || draining) return;
	draining = true;
	try {
		for (let i = 0; i < 400; i++) {
			const c = await js(b, 'window.__glp ? window.__glp.cap.splice(0, 3) : []');
			if (!c || !c.length) break;
			cap.push(...c);
		}
	} finally { draining = false; }
}
