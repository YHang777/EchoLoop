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
import { phone, bootToTitle, tap, lastState, look, shot, where, tapUi, mid, ctr, training, ui } from './phone_boot.mjs';

const base = process.argv[2] || 'http://127.0.0.1:8061/';
const sizes = (process.argv[3] || '844x390').split(',').map((s) => s.split('x').map(Number));
const out = process.argv[4] || 'build/touch_back';
const heist = process.argv[5] === 'heist';
mkdirSync(out, { recursive: true });
const fails = [];
const check = (what, ok) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`); if (!ok) fails.push(what); };

// every tap aims at an element the game reports (window.__echoUi under ?stats): the title's rows,
// the corner Back, the Training card, the briefing's Start, the heist's Menu button
const ROW = { hideout: 'Jobs & hideout', online: 'Play online', settings: 'Settings' };
const row = (name) => (u, q) => u.state === 'TITLE' && !(u.ask || {}).Skip && mid(q, (u.title || {})[name]);
const backAt = (u, q) => mid(q, u.back);
// the corner Back must sit on nothing a screen draws: the hideout reports every card / tile it
// drew (window.__echoUi.hideout.hits, clipped to the scrolled view) and the touch buttons theirs
const hitsRect = (a, r) => a && r && a.length === 4 && r.length === 4 && a[0] < r[0] + r[2] - 2 && r[0] < a[0] + a[2] - 2 && a[1] < r[1] + r[3] - 2 && r[1] < a[1] + a[3] - 2;
const hitsCircle = (a, c) => { if (!a || a.length !== 4 || !c) return false; const x = Math.max(a[0], Math.min(c[0], a[0] + a[2])), y = Math.max(a[1], Math.min(c[1], a[1] + a[3])); return Math.hypot(x - c[0], y - c[1]) < c[2] - 1; };
// the hideout: the walkable room (its touch buttons clear of Back), then the menu's every tab
async function hideoutScreens(b, tag, out, check, st) {
	let q = await ui(b);
	if (q.u && !q.u.hideout && (q.u.touch || {}).p1_tablet) {
		// the walkable hideout (a phone's default since 2026-12-26): the touch buttons and Back
		const t = q.u.touch;
		const bad = Object.entries(t).filter(([, c]) => hitsCircle(q.u.back, c)).map(([k]) => k);
		check(`${tag}: walkable hideout: Back is clear of the touch buttons ${bad.join(' ')}`, q.u.back.length === 4 && bad.length === 0);
		await shot(b, join(out, `${tag}_hideout_walk.png`));
		await tapUi(b, 'Menu (the hideout tabs)', (u, qq) => ctr(qq, (u.touch || {}).p1_tablet));
		await sleep(2000);
		q = await ui(b);
	}
	if (!q.u || !q.u.hideout) { check(`${tag}: the hideout menu is up`, false); return false; }
	// every tab on screen (568 px wide once pushed Fence and Jobs off the right edge, out of reach)
	const off = Object.entries(q.u.hideout.tabs).filter(([, r]) => r[0] < 0 || r[0] + r[2] > q.u.vw + 1).map(([k]) => k);
	check(`${tag}: every hideout tab is on screen${off.length ? ' (off: ' + off.join(', ') + ')' : ''}`, off.length === 0);
	for (const name of Object.keys(q.u.hideout.tabs)) {
		await tapUi(b, `the ${name} tab`, (u, qq) => u.hideout && mid(qq, u.hideout.tabs[name]));
		await sleep(1200);
		const u = (await ui(b)).u;
		const over = (u.hideout.hits || []).filter((r) => hitsRect(u.back, r));
		await shot(b, join(out, `${tag}_hideout_${name.replace(/\W+/g, '_').toLowerCase()}.png`));
		check(`${tag}: hideout ${name}: Back covers none of its ${(u.hideout.hits || []).length} cards / tiles${over.length ? ' (covers ' + JSON.stringify(over) + ')' : ''}`, u.back.length === 4 && over.length === 0);
	}
	return true;
}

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
		for (const [name, rowName] of [['settings', ROW.settings], ['online', ROW.online], ['hideout', ROW.hideout]]) {
			await tapUi(b, name, row(rowName));
			await sleep(2500);
			s = await st();
			await shot(b, join(out, `${tag}_${name}.png`));
			if (name === 'hideout') await hideoutScreens(b, tag, out, check, st);
			check(`${tag}: ${name} from the title shows Back (chip '${s.chip}')`, s.chip === 'Back');
			check(`${tag}: ${name} holds a history entry`, (await js(b, '!!(window.__echoBack && window.__echoBack.pushed)')) === true);
			// (the hideout menu opened from the walkable room: Back steps back to the room first)
			for (let k = 0; k < (name === 'hideout' ? 2 : 1); k++) {
				if (k > 0 && (await st()).chip === '') break;
				await tapUi(b, 'Back', backAt);
				await sleep(1500);
			}
			s = await st();
			check(`${tag}: Back on ${name} goes back to the title (state ${s.state}, chip '${s.chip}')`, s.state === 'TITLE' && s.chip === '');
			await sleep(500);
			check(`${tag}: the history entry left with ${name}`, (await js(b, '!(window.__echoBack && window.__echoBack.pushed)')) === true);
		}
		// the browser's back (Android's back gesture): Settings closes, the page stays
		await tapUi(b, 'Settings', row(ROW.settings));
		await sleep(2000);
		await js(b, 'history.back()');
		await sleep(2000);
		s = await st();
		check(`${tag}: the browser's back closes Settings (state ${s.state}, chip '${s.chip}')`, s.state === 'TITLE' && s.chip === '' && (await js(b, "!!document.getElementById('canvas')")) === true);
		await shot(b, join(out, `${tag}_02_after_browser_back.png`));
		if (heist) {
			const t0 = Date.now();
			for (let i = 0; i < 6 && (await st()).state !== 'BRIEFING'; i++) {
				await tapUi(b, 'the Training card', training);     // the Training card plays it
				for (let k = 0; k < 8 && (await st()).state !== 'BRIEFING'; k++) await sleep(1000);
			}
			while (Date.now() - t0 < 90000 && (await st()).state !== 'BRIEFING') await sleep(1000);
			await sleep(2500);
			s = await st();
			await shot(b, join(out, `${tag}_03_briefing.png`));
			check(`${tag}: a phone briefing has no corner button (its own Menu) (chip '${s.chip}')`, s.chip === '');
			for (let i = 0; i < 12 && (await st()).state !== 'PLAYING'; i++) {
				const p = await where(b, (u, q) => u.state === 'BRIEFING' && mid(q, (u.card || {}).ENTER), 3000);     // Start loop
				if (p) await tap(b, ...p);
				await sleep(4000);
			}
			check(`${tag}: playing`, (await st()).state === 'PLAYING');
			await sleep(2500);
			check(`${tag}: no corner button in play`, (await st()).chip === '');
			check(`${tag}: a heist holds a history entry (back opens the pause menu)`, (await js(b, '!!(window.__echoBack && window.__echoBack.pushed)')) === true);
			await tapUi(b, 'Menu', (u, q) => ctr(q, (u.touch || {}).esc));       // the heist's Menu
			await sleep(1500);
			s = await st();
			await shot(b, join(out, `${tag}_04_pause.png`));
			check(`${tag}: the pause menu shows Back (chip '${s.chip}')`, s.chip === 'Back');
			await tapUi(b, 'Back', backAt);
			await sleep(1500);
			s = await st();
			check(`${tag}: Back closes the pause menu, play goes on (chip '${s.chip}', state ${s.state})`, s.chip === '' && s.state === 'PLAYING');
			await js(b, 'history.back()');
			await sleep(1500);
			s = await st();
			await shot(b, join(out, `${tag}_05_pause_from_browser_back.png`));
			check(`${tag}: the browser's back in play opens the pause menu (chip '${s.chip}')`, s.chip === 'Back' && s.state === 'PLAYING');
			await tapUi(b, 'Back', backAt);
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
