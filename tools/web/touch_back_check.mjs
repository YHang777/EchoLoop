// The corner "‹ Back" button on touch (scripts/touch_back.gd) and the browser's back, on
// emulated phones and a tablet (docs/WEB_DEMO.md). For each screen size: the bare title has no
// button and no extra history entry; Settings, Play online and the hideout (opened from the title)
// each show the button, and a tap on it is back on the title; Settings closes on the browser's
// back too (history.back(), as Android's back gesture does); the footer's own pills still work.
// With "heist" also: the training heist's Menu -> pause menu -> Settings -> Back -> Back.
// Screenshots of every screen go to out_dir.
//   python tools/web/serve.py build/web_demo 8061      (in another shell)
//   node tools/web/touch_back_check.mjs [url] [sizes] [out_dir] [heist]
//   sizes: "844x390,1200x540" (CSS px; dpr 2, the page caps it as on a real phone)
// ECHO_PORT: the browser's debug port (default 9351).
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { js, sleep, close } from './cdp.mjs';
import { phone, bootToTitle, tap, lastState, look, shot } from './phone_boot.mjs';

const base = process.argv[2] || 'http://127.0.0.1:8061/';
const sizes = (process.argv[3] || '844x390').split(',').map((s) => s.split('x').map(Number));
const out = process.argv[4] || 'build/touch_back';
const heist = process.argv[5] === 'heist';
mkdirSync(out, { recursive: true });
const fails = [];
const check = (what, ok) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`); if (!ok) fails.push(what); };

// the phone title's menu rows (hud.gd _title_compact): the web demo shows 6 rows
function titleRow(W, H, n) {
	const y0 = 76, rows = 6;
	const cols = rows * 44 <= H - 14 - y0 ? 1 : 2;
	const per = Math.ceil(rows / cols);
	const rh = Math.min(54, Math.max(44, (H - (cols === 1 ? 30 : 44) - y0) / per));
	const mw = Math.min(340, Math.max(260, W * 0.36));
	const cw = cols === 1 ? mw : (mw - 6) / 2;
	return [Math.round(24 - 10 + Math.floor(n / per) * (cw + 6) + 40), Math.round(y0 + (n % per) * rh + (rh - 4) / 2)];
}
const ROW = { solo: 0, hideout: 1, online: 2, settings: 3 };
const BACK = (H) => [12 + 44, H - 8 - 22];      // TouchBack.rect: bottom-left of the safe area

for (const [W, H] of sizes) {
	const tag = `${W}x${H}`;
	const b = await phone('back', W, H, 2);
	const st = async () => (await look(b));
	try {
		let asked = false;
		await bootToTitle(b, base, async () => {
			asked = true;
			await shot(b, join(out, `${tag}_00_guide_question.png`));
			check(`${tag}: no Back over the first-launch question (its own Skip)`, (await st()).chip === '');
		});
		check(`${tag}: the first-launch question came up and was skipped`, asked && !(await st()).ask);
		let s = await st();
		await shot(b, join(out, `${tag}_01_title.png`));
		check(`${tag}: no Back on the bare title (state ${s.state}, chip '${s.chip}')`, s.state === 'TITLE' && s.chip === '');
		check(`${tag}: no history entry on the bare title`, (await js(b, '!(window.__echoBack && window.__echoBack.pushed)')) === true);
		for (const [name, row] of [['settings', ROW.settings], ['online', ROW.online], ['hideout', ROW.hideout]]) {
			await tap(b, ...titleRow(W, H, row));
			await sleep(2500);
			s = await st();
			await shot(b, join(out, `${tag}_${name}.png`));
			check(`${tag}: ${name} from the title shows Back (chip '${s.chip}')`, s.chip === 'Back');
			check(`${tag}: ${name} holds a history entry`, (await js(b, '!!(window.__echoBack && window.__echoBack.pushed)')) === true);
			await tap(b, ...BACK(H));
			await sleep(1500);
			s = await st();
			check(`${tag}: Back on ${name} goes back to the title (state ${s.state}, chip '${s.chip}')`, s.state === 'TITLE' && s.chip === '');
			await sleep(500);
			check(`${tag}: the history entry left with ${name}`, (await js(b, '!(window.__echoBack && window.__echoBack.pushed)')) === true);
		}
		// the browser's back (Android's back gesture): Settings closes, the page stays
		await tap(b, ...titleRow(W, H, ROW.settings));
		await sleep(2000);
		await js(b, 'history.back()');
		await sleep(2000);
		s = await st();
		check(`${tag}: the browser's back closes Settings (state ${s.state}, chip '${s.chip}')`, s.state === 'TITLE' && s.chip === '' && (await js(b, "!!document.getElementById('canvas')")) === true);
		await shot(b, join(out, `${tag}_02_after_browser_back.png`));
		if (heist) {
			const t0 = Date.now();
			for (let i = 0; i < 6 && (await st()).state !== 'BRIEFING'; i++) {
				await tap(b, Math.round(W * 0.545), Math.round(H * 0.31));     // the Training card plays it (844 x 390 layout)
				for (let k = 0; k < 8 && (await st()).state !== 'BRIEFING'; k++) await sleep(1000);
			}
			while (Date.now() - t0 < 90000 && (await st()).state !== 'BRIEFING') await sleep(1000);
			await sleep(2500);
			s = await st();
			await shot(b, join(out, `${tag}_03_briefing.png`));
			check(`${tag}: a phone briefing has no corner button (its own Menu) (chip '${s.chip}')`, s.chip === '');
			for (let i = 0; i < 12 && (await st()).state !== 'PLAYING'; i++) { await tap(b, 210, H - 83); await sleep(4000); }
			check(`${tag}: playing`, (await st()).state === 'PLAYING');
			await sleep(2500);
			check(`${tag}: no corner button in play`, (await st()).chip === '');
			check(`${tag}: a heist holds a history entry (back opens the pause menu)`, (await js(b, '!!(window.__echoBack && window.__echoBack.pushed)')) === true);
			await tap(b, W - 36, 38);       // the heist's Menu (the rare corner's first button)
			await sleep(1500);
			s = await st();
			await shot(b, join(out, `${tag}_04_pause.png`));
			check(`${tag}: the pause menu shows Back (chip '${s.chip}')`, s.chip === 'Back');
			await tap(b, ...BACK(H));
			await sleep(1500);
			s = await st();
			check(`${tag}: Back closes the pause menu, play goes on (chip '${s.chip}', state ${s.state})`, s.chip === '' && s.state === 'PLAYING');
			await js(b, 'history.back()');
			await sleep(1500);
			s = await st();
			await shot(b, join(out, `${tag}_05_pause_from_browser_back.png`));
			check(`${tag}: the browser's back in play opens the pause menu (chip '${s.chip}')`, s.chip === 'Back' && s.state === 'PLAYING');
			await tap(b, ...BACK(H));
			await sleep(1500);
			check(`${tag}: and Back resumes`, (await st()).chip === '');
		}
	} catch (e) {
		fails.push(`${tag}: ${e.message}`);
		console.log('FAILED', e.message);
		console.log(b.logs.slice(-20).join('\n'));
	} finally {
		close(b);
		await sleep(2500);
	}
}
console.log(fails.length ? `TOUCH BACK FAILED (${fails.length}):\n  ` + fails.join('\n  ') : 'TOUCH BACK PASSED');
setTimeout(() => process.exit(fails.length ? 1 : 0), 500);
