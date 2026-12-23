// Cross-play check (docs/WEB_ONLINE.md): does the browser (wasm) build simulate bit-for-bit
// like the desktop build? Runs ?selftest=hash in headless Chrome on the exported demo and
// compares every digest line with the desktop run (tests/xplay_hash.gd). Lockstep online
// play between a desktop and a browser is only possible if every line matches.
//   godot --headless --path . -s res://tests/xplay_hash.gd -- --no-save      (desktop lines)
//   python tools/web/serve.py                                                 (other shell)
//   node tools/web/xplay_check.mjs [desktop_lines=build/xplay_desktop.txt] [url]
import { readFileSync, writeFileSync } from 'node:fs';
import { launch, startGame, js, waitFor, close } from './cdp.mjs';

const deskFile = process.argv[2] || 'build/xplay_desktop.txt';
const base = process.argv[3] || 'http://127.0.0.1:8060/';
const desk = readFileSync(deskFile, 'utf8').split(/\r?\n/).filter((l) => l.startsWith('XP|'));
const b = await launch(9341, 'xplay');
let code = 1;
try {
	if (!await startGame(b, base + '?selftest=hash')) throw new Error('the game did not start');
	console.log('browser started; running the scenarios…');
	await waitFor(b, 'window.echoSelftest && window.echoSelftest.done', 900000);
	const all = (await js(b, 'window.echoSelftest ? window.echoSelftest.lines : []')) || [];
	writeFileSync('build/xplay_web.txt', all.join('\n') + '\n');
	const web = all.filter((l) => l.startsWith('XP|'));
	console.log(`desktop ${desk.length} lines, browser ${web.length} lines`);
	let first = -1;
	for (let i = 0; i < Math.max(desk.length, web.length); i++) if (desk[i] !== web[i]) { first = i; break; }
	if (first < 0 && desk.length > 0) {
		console.log('XPLAY MATCH: every checkpoint (world_hash and exact float state) is identical');
		code = 0;
	} else {
		console.log('XPLAY MISMATCH at line', first);
		console.log('  desktop:', desk[first]);
		console.log('  browser:', web[first]);
		// which scenarios diverge, and where world_hash (what peers compare) first differs
		const seen = new Set();
		for (let i = 0; i < Math.min(desk.length, web.length); i++) {
			const d = desk[i].split('|'), w = web[i].split('|');
			if (desk[i] !== web[i] && !seen.has(d[1])) {
				seen.add(d[1]);
				const wh = d[3] !== w[3] ? 'world_hash differs' : 'world_hash same, float state differs';
				console.log(`  ${d[1]}: first at ${d[2]} (${wh})`);
			}
		}
	}
	for (const l of b.logs.filter((x) => /error|exception/i.test(x)).slice(0, 20)) console.log('  ', l.slice(0, 300));
} catch (e) {
	console.error(e);
} finally {
	close(b);
}
process.exit(code);
