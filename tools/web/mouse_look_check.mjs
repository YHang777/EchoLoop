// Mouse look on a desktop browser (docs/WEB_DEMO.md): the walkable hideout and a heist must turn
// the view with the mouse. A click on the game takes the pointer (the page asks for the lock inside
// the click: window.echoLook in packaging/web/shell.html, told by scripts/game.gd _web_look); Esc
// (the lock given back) never leaves the view stuck: walking the hideout it opens the Esc menu
// (scripts/esc_menu.gd; Resume closes it), mid-heist the pause menu; and a browser that refuses the lock still
// turns the view by dragging with a mouse button held, with a "Click to look around" / "Drag"
// hint. Reads window.__echoMouse (?stats, scripts/game.gd): {want, locked, hint, failed, yaw, esc, ...}.
//   python tools/web/serve.py build/web_demo 8061      (in another shell)
//   node tools/web/mouse_look_check.mjs [url] [out_dir]
// ECHO_PORT: the browser's debug port (default 9351). Pointer lock needs the tab in front (done here);
// headless works, or ECHO_HEADED=1 ECHO_WINDOW_POS=3000,0 (off the screen; muted, as every test browser).
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { launch, send, js, waitFor, sleep, shot, close } from './cdp.mjs';

const base = process.argv[2] || 'http://localhost:8061/';
const out = process.argv[3] || 'build/mouse_look';
mkdirSync(out, { recursive: true });
const b = await launch(Number(process.env.ECHO_PORT || 9351), 'mouselook');
let ok = true;
const check = (name, pass, info = '') => { ok = ok && pass; console.log(`${pass ? 'PASS' : 'FAIL'}  ${name}${info ? '  ' + info : ''}`); };
const m = async () => (await js(b, 'window.__echoMouse || null')) || {};
const until = async (fn, ms = 10000) => { const t0 = Date.now(); let v; while (Date.now() - t0 < ms) { v = await m(); if (fn(v)) return v; await sleep(200); } return null; };
const key = async (code, k, vk) => {
	await send(b, 'Input.dispatchKeyEvent', { type: 'rawKeyDown', code, key: k, windowsVirtualKeyCode: vk });
	await sleep(60);
	await send(b, 'Input.dispatchKeyEvent', { type: 'keyUp', code, key: k, windowsVirtualKeyCode: vk });
	await sleep(400);
};
const ENTER = ['Enter', 'Enter', 13], ESC = ['Escape', 'Escape', 27], DOWN = ['ArrowDown', 'ArrowDown', 40];
let C = [683, 380];     // the canvas centre, CSS px
let mx = C[0], my = C[1];
const mouse = (type, x, y, extra = {}) => send(b, 'Input.dispatchMouseEvent', { type, x, y, ...extra });
const click = async () => {
	await mouse('mousePressed', C[0], C[1], { button: 'left', buttons: 1, clickCount: 1 });
	await sleep(60);
	await mouse('mouseReleased', C[0], C[1], { button: 'left', buttons: 0, clickCount: 1 });
	mx = C[0]; my = C[1];
};
// a sweep of the mouse to the right: plain (no button), or dragging with the left button held.
// The yaw is read before the pointer goes back (locked, going back turns the view back too).
const sweep = async (drag = false) => {
	if (drag) await mouse('mousePressed', mx, my, { button: 'left', buttons: 1, clickCount: 1 });
	for (let i = 0; i < 12; i++) {
		mx += 10;
		await mouse('mouseMoved', mx, my, drag ? { button: 'left', buttons: 1 } : {});
		await sleep(40);
	}
	if (drag) await mouse('mouseReleased', mx, my, { button: 'left', buttons: 0, clickCount: 1 });
	await sleep(400);
	const yaw = (await m()).yaw;
	if (!(await m()).locked) {
		mx = C[0]; my = C[1];
		await mouse('mouseMoved', mx, my);     // (back, no button: a visible pointer doesn't turn the view)
		await sleep(200);
	}
	return yaw;
};
const turned = async (drag) => { const y0 = (await m()).yaw; const y1 = await sweep(drag); return [Math.abs(y1 - y0) > 0.02, `yaw ${y0} -> ${y1}`]; };

try {
	await send(b, 'Page.bringToFront');     // (the browser grants pointer lock only to the focused tab)
	await send(b, 'Page.navigate', { url: base + '?stats&hideout=walk' });
	if (!await waitFor(b, "getComputedStyle(document.getElementById('start')||document.body).display==='block'", 240000)) throw new Error('no start button');
	const r = await js(b, "(()=>{const e=document.getElementById('start').getBoundingClientRect();return [e.x+e.width/2,e.y+e.height/2]})()");
	await mouse('mousePressed', r[0], r[1], { button: 'left', buttons: 1, clickCount: 1 });
	await mouse('mouseReleased', r[0], r[1], { button: 'left', buttons: 0, clickCount: 1 });
	if (!await waitFor(b, "!document.getElementById('status')", 240000)) throw new Error('the game never showed');
	C = await js(b, "(()=>{const e=document.getElementById('canvas').getBoundingClientRect();return [Math.round(e.x+e.width/2),Math.round(e.y+e.height*0.4)]})()");
	for (let i = 0; i < 240 && !b.logs.some((l) => l.includes('[boot] first_frame')); i++) await sleep(500);
	await sleep(3000);
	// the intro: keys skip it; the first-launch "Play the guide?" question: Esc says no
	for (let i = 0; i < 12 && (await m()).state !== 'TITLE'; i++) await key(...ENTER);
	await until((v) => v.ask, 8000);
	if ((await m()).ask) { await sleep(500); await key(...ESC); }
	check('the title is up', !!(await until((v) => v.state === 'TITLE' && !v.ask, 15000)), JSON.stringify(await m()));
	check('the title never asks for the pointer', (await m()).want === false);

	// ---- the walkable hideout (the title's second row)
	await key(...DOWN);
	await key(...ENTER);
	let v = await until((x) => x.hideout && x.want, 30000);
	check('walking the hideout wants mouse look', !!v, JSON.stringify(await m()));
	v = (await until((x) => x.hint, 60000)) || await m();     // (once the loading curtain is off: slow on the software renderer)
	await sleep(1000);
	check('before a click: not locked, the "Click to look around" hint is up', !v.locked && v.hint, JSON.stringify(v));
	await shot(b, join(out, 'hideout_hint.png'));
	let [t, info] = await turned(false);
	check('a plain mouse move (no lock) leaves the view alone', !t, info);
	await click();
	v = await until((x) => x.locked, 4000);
	check('a click on the game takes the pointer (hideout)', !!v, JSON.stringify(await m()));
	[t, info] = await turned(false);
	check('locked: the mouse turns the view (hideout)', t, info);
	check('locked: no hint', !(await m()).hint);
	// Esc gives the pointer back (as the browser does): the hideout's Esc menu opens (never a
	// stuck view); Resume (its first row, Enter) closes it, the hint again, the next click locks again
	await js(b, 'document.exitPointerLock()');
	v = await until((x) => !x.locked && x.esc, 4000);
	check('the lock given back: the Esc menu opens, still in the hideout', !!v && v.hideout && !v.want && !v.hint, JSON.stringify(await m()));
	await shot(b, join(out, 'hideout_esc_menu.png'));
	await sleep(600);      // (past the menu's hold_open: a late Esc from the browser doesn't shut it)
	await key(...ENTER);   // Resume
	v = await until((x) => !x.esc && x.want && x.hint && !x.locked, 4000);
	check('Resume: the menu closes, the hint again, still in the hideout', !!v && v.hideout, JSON.stringify(await m()));
	await sleep(1500);     // (Chrome refuses a new lock for a moment after one is given back)
	await click();
	v = await until((x) => x.locked, 4000);
	check('the next click takes it again', !!v, JSON.stringify(await m()));
	[t, info] = await turned(false);
	check('locked again: the mouse turns the view (hideout)', t, info);
	await js(b, 'document.exitPointerLock()');
	v = await until((x) => !x.locked && x.esc, 3000);
	check('given back again: the Esc menu again', !!v, JSON.stringify(await m()));
	await sleep(600);
	await key(...ENTER);   // Resume
	check('...and Resume closes it', !!(await until((x) => !x.esc && x.want, 3000)), JSON.stringify(await m()));

	// ---- a browser that refuses the lock: dragging turns the view, and the hint says so
	await js(b, `(() => { const c = document.getElementById('canvas');
		c.requestPointerLock = function () { setTimeout(() => document.dispatchEvent(new Event('pointerlockerror')), 0);
			return Promise.reject(new DOMException('refused', 'NotAllowedError')); }; })()`);
	await sleep(1500);
	await click();
	v = await until((x) => x.failed && x.hint, 4000);
	check('a refused lock: the hint turns to "Drag"', !!v, JSON.stringify(await m()));
	await shot(b, join(out, 'hideout_drag_hint.png'));
	[t, info] = await turned(true);
	check('refused lock: dragging turns the view (hideout)', t, info);
	[t, info] = await turned(false);
	check('refused lock: a plain move still leaves it alone', !t, info);
	await js(b, "delete document.getElementById('canvas').requestPointerLock");

	// ---- a heist: out of the hideout (Esc: the Esc menu, its third row "Back to title"), the title's first row (the training heist)
	await key(...ESC);
	v = await until((x) => x.esc, 4000);
	check('Esc while walking (no lock): the Esc menu', !!v, JSON.stringify(await m()));
	await key(...DOWN);
	await key(...DOWN);
	await key(...ENTER);   // Back to title
	v = await until((x) => x.state === 'TITLE' && !x.hideout && !x.esc, 15000);
	check('Back to title: out of the hideout', !!v, JSON.stringify(await m()));
	await sleep(800);
	await key(...['ArrowUp', 'ArrowUp', 38]);
	await key(...ENTER);
	for (let i = 0; i < 20 && (await m()).state !== 'PLAYING'; i++) { await sleep(1500); if ((await m()).state !== 'PLAYING') await key(...ENTER); }
	v = await until((x) => x.state === 'PLAYING' && x.want, 20000);
	check('a heist wants mouse look', !!v, JSON.stringify(await m()));
	await sleep(1500);
	await click();
	v = await until((x) => x.locked, 4000);
	check('a click takes the pointer (heist)', !!v, JSON.stringify(await m()));
	[t, info] = await turned(false);
	check('locked: the mouse turns the view (heist)', t, info);
	await js(b, 'document.exitPointerLock()');
	v = await until((x) => x.pause, 4000);
	check('the lock given back mid-heist pauses the game (never stuck)', !!v, JSON.stringify(await m()));
	await shot(b, join(out, 'heist_pause.png'));
	await key(...ESC);      // resume
	v = await until((x) => !x.pause && x.want && x.hint, 60000);     // (the hint waits for the level's loading curtain)
	check('resumed: the hint, and the next click takes the pointer again', !!v, JSON.stringify(await m()));
	await sleep(1200);
	await click();
	v = await until((x) => x.locked, 4000);
	check('...it does', !!v, JSON.stringify(await m()));
	[t, info] = await turned(false);
	check('and the mouse turns the view again', t, info);
	const errs = b.logs.filter((l) => /SCRIPT ERROR|USER ERROR/.test(l));
	check('no script errors', errs.length === 0, errs.slice(0, 3).join(' | '));
} catch (e) {
	ok = false;
	console.log('FAIL  ' + e.message);
	await shot(b, join(out, 'error.png'));
} finally {
	close(b);
}
console.log(ok ? 'ALL MOUSE LOOK CHECKS PASSED' : 'SOME MOUSE LOOK CHECKS FAILED');
process.exit(ok ? 0 : 1);
