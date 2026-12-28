// Builds the shader prelink list (docs/WEB_DEMO.md, "Shader first use"; read by
// packaging/web/shell.html's window.echoPrelink) from the programs a real run linked.
//   ECHO_GLSRC=1 node tools/web/phone_check.mjs out1 1 <url>        (the phone pack)
//   ECHO_GLSRC=1 ECHO_CASING=1 node tools/web/fps_check.mjs out2 <url>   (the desktop pack)
//   node tools/web/shader_manifest.mjs packaging/web/shaders_phone.txt out1/shader_src.json [more.json ...]
// An input that is a list itself (*.txt, this script's output) adds its programs, so a new
// capture merges into the list instead of replacing it:
//   node tools/web/shader_manifest.mjs packaging/web/shaders_phone.txt packaging/web/shaders_phone.txt out1/shader_src.json
// Every program once (the first scene it was linked in: window.__echoScene, scripts/web_boot.gd),
// in the order of first use; its sources as copies of earlier text plus new lines (the programs
// share most of their text: ~20 MB of source is ~170 KB of distinct lines).
import { readFileSync, writeFileSync } from 'node:fs';

const [outPath, ...ins] = process.argv.slice(2);
if (!outPath || !ins.length) { console.log('usage: shader_manifest.mjs out.txt shader_src.json [...]'); process.exit(1); }
// (the same hash as the page's: FNV-1a over every 2nd character, and the length)
const hash = (s) => { let h = 2166136261; for (let i = 0; i < s.length; i += 2) h = Math.imul(h ^ s.charCodeAt(i), 16777619); return (h >>> 0).toString(36) + '.' + s.length; };
const ORDER = ['boot', 'title', 'hideout', 'heist', 'intro'];
const lines = [], lineId = new Map();
const progs = new Map();
const ids = (text) => text.split('\n').map((l) => {
	let id = lineId.get(l);
	if (id === undefined) { id = lines.length; lines.push(l); lineId.set(l, id); }
	return id;
});
// Each stage's source as copies from all the text before it (one sequence S of line ids: every
// program's vertex then fragment source, in list order): a flat list where a number >= 0 starts
// a copy (position in S, then length) and a number < 0 is one line (-1 - line id).
const S = [], where = new Map();     // line id -> its positions in S (the last 48)
function encode(L) {
	const out = [];
	let i = 0, next = -1;
	while (i < L.length) {
		let best = 0, bp = -1;
		const cands = (where.get(L[i]) || []);
		const tryAt = (p) => { let k = 0; while (i + k < L.length && p + k < S.length && S[p + k] === L[i + k]) k++; if (k > best) { best = k; bp = p; } };
		if (next >= 0) tryAt(next);
		for (let c = cands.length - 1; c >= 0 && best < 64; c--) tryAt(cands[c]);
		if (best >= 2) { out.push(bp, best); i += best; next = bp + best; }
		else { out.push(-1 - L[i]); i++; next = -1; }
	}
	for (const id of L) { const w = where.get(id); if (w) { w.push(S.length); if (w.length > 48) w.shift(); } else where.set(id, [S.length]); S.push(id); }
	return out;
}
// a list back into [scene, vs, fs, ba, tf] rows (the page's decoder: packaging/web/shell.html)
function decodeList(m) {
	const L = m.lines, D = new Int32Array(m.n);
	let sn = 0;
	const dec = (ops) => {
		const st = sn;
		for (let i = 0; i < ops.length;) {
			const x = ops[i++];
			if (x < 0) D[sn++] = -1 - x;
			else { const k = ops[i++]; for (let j = 0; j < k; j++) D[sn++] = D[x + j]; }
		}
		const out = new Array(sn - st);
		for (let j = st; j < sn; j++) out[j - st] = L[D[j]];
		return out.join('\n');
	};
	return m.p.map(([g, vo, fo, ba, tf]) => { const vs = dec(vo), fs = dec(fo); return [g, vs, fs, ba || [], tf || null]; });
}
let n = 0;
for (const f of ins) {
	const raw = JSON.parse(readFileSync(f, 'utf8'));
	const cap = Array.isArray(raw) ? raw : decodeList(raw);
	for (const [scene, vs, fs, ba, tf] of cap) {
		n++;
		if (!vs || !fs || vs.length < 300) continue;     // (the page's never-drawn stubs: nothing to prelink)
		const vh = hash(vs), fh = hash(fs);
		const k = vh + ' ' + fh + ' ' + JSON.stringify(ba) + JSON.stringify(tf);
		const g = ORDER.includes(scene) ? scene : 'heist';
		const old = progs.get(k);
		if (old) { if (ORDER.indexOf(g) < ORDER.indexOf(old[0])) old[0] = g; continue; }     // (the earliest scene that needs it)
		progs.set(k, [g, vs, fs, ba && ba.length ? ba : 0, tf || 0, vh, fh]);
	}
}
// boot first, then the title, the hideout, the heist (stable within a group: first use)
const p = [...progs.values()].sort((a, b) => ORDER.indexOf(a[0]) - ORDER.indexOf(b[0]));
for (const x of p) { x[1] = encode(ids(x[1])); x[2] = encode(ids(x[2])); }
const groups = ORDER.filter((g) => p.some((x) => x[0] === g));
const text = JSON.stringify({ v: 2, n: S.length, groups, lines, p });
writeFileSync(outPath, text);
const per = groups.map((g) => g + ' ' + p.filter((x) => x[0] === g).length).join(', ');
console.log(`${outPath}: ${p.length} programs (${per}) from ${n} links, ${lines.length} distinct lines, ${(text.length / 1024).toFixed(0)} KB`);
