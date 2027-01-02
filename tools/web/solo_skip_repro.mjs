// "Solo right after Skip" (docs/WEB_DEMO.md, "Solo right after Skip"): on an emulated phone, a
// real CDP finger taps Skip on the first-launch question, then Solo D ms after it lifts (human
// timing), for each D given. Each D gets a fresh browser (a fresh profile: the question shows).
// The Skip button sits over the locked Pro job card: a leak of the Skip finger once selected it,
// so Solo started nothing. Prints "ok" (the heist loads) or "SOLO DID NOTHING" per delay.
//   python tools/web/serve.py build/web_demo 8061      (in another shell)
//   node tools/web/solo_skip_repro.mjs [url] [delays ms, e.g. 150,250,500,800,1500] [out_dir]
// ECHO_PORT: the browser's debug port (default 9351).
import { mkdirSync } from 'node:fs';
import { sleep, close } from './cdp.mjs';
import { phone, bootToTitle, touch, look, shot, where, mid } from './phone_boot.mjs';

const base = process.argv[2] || 'http://127.0.0.1:8061/';
const delays = (process.argv[3] || '150,250,500,800,1500').split(',').map(Number);
const out = process.argv[4] || 'build/solo_skip';
mkdirSync(out, { recursive: true });
const W = 844, H = 390;
let bad = 0;
for (const d of delays) {
	const b = await phone('repro', W, H, 2);
	try {
		await bootToTitle(b, base, async () => {
			await shot(b, `${out}/repro_${d}_ask.png`);
			const skip = await where(b, (u, q) => mid(q, (u.ask || {}).Skip), 5000);
			const solo = await where(b, (u, q) => mid(q, (u.title || {})['Loop heists']), 5000);
			// Skip, then Solo D ms after the finger lifts (taps where the game says they are)
			await touch(b, 'touchStart', [[0, ...skip]]);
			await sleep(80);
			await touch(b, 'touchEnd', []);
			await sleep(Math.max(0, d - 10));
			await touch(b, 'touchStart', [[0, ...solo]]);
			await sleep(80);
			await touch(b, 'touchEnd', []);
			return true;
		});
		await sleep(300);
		await shot(b, `${out}/repro_${d}_after.png`);
		let st = '';
		for (let i = 0; i < 30; i++) { st = (await look(b)).state; if (st !== 'TITLE') break; await sleep(500); }
		if (st === 'TITLE') bad++;
		console.log(`delay ${d} ms: state ${st} ${st === 'TITLE' ? 'SOLO DID NOTHING' : 'ok'}`);
	} catch (e) { bad++; console.log('FAILED', d, e.message); }
	finally { close(b); await sleep(2500); }
}
console.log(bad ? `SOLO AFTER SKIP: ${bad} of ${delays.length} did nothing` : 'SOLO AFTER SKIP: every delay started the heist');
setTimeout(() => process.exit(bad ? 1 : 0), 500);
