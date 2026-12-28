// Desktop browser: a click on a tip card's × closes the tip and takes no pointer lock (the game
// lists its clickable bits in window.echoLook.ui, packaging/web/shell.html skips the lock on them);
// a click anywhere else still takes it. And the room-code copy (scripts/clip.gd Clip.COPY_JS, read
// from the script itself) puts the text on the clipboard inside a key press, as the walkable
// lobby's C does. Reads window.__echoMouse (?stats, scripts/game.gd).
//   python tools/web/serve.py build/final_t 8814      (in another shell)
//   node tools/web/ui_veto_check.mjs [url] [out_dir]
// ECHO_PORT: the browser's debug port (default 9471). ECHO_HEADED=1 ECHO_WINDOW_POS=3000,0: off screen.
import { mkdirSync, readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { launch, send, js, waitFor, sleep, shot, close } from './cdp.mjs';

const base = process.argv[2] || 'http://localhost:8814/';
const out = process.argv[3] || 'build/ui_veto';
mkdirSync(out, { recursive: true });
const b = await launch(Number(process.env.ECHO_PORT || 9471), 'uiveto');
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
const ENTER = ['Enter', 'Enter', 13], ESC = ['Escape', 'Escape', 27];
const mouse = (type, x, y, extra = {}) => send(b, 'Input.dispatchMouseEvent', { type, x, y, ...extra });
const clickAt = async (x, y) => {
	await mouse('mouseMoved', x, y);
	await sleep(80);
	await mouse('mousePressed', x, y, { button: 'left', buttons: 1, clickCount: 1 });
	await sleep(60);
	await mouse('mouseReleased', x, y, { button: 'left', buttons: 0, clickCount: 1 });
};
// the copy script exactly as the game runs it
const src = readFileSync(join(dirname(fileURLToPath(import.meta.url)), '../../scripts/clip.gd'), 'utf8');
const copyJs = src.slice(src.indexOf('const COPY_JS := """') + 20, src.indexOf('"""', src.indexOf('const COPY_JS := """') + 20));

try {
	await send(b, 'Page.bringToFront');
	await send(b, 'Page.navigate', { url: base + '?stats' });
	if (!await waitFor(b, "getComputedStyle(document.getElementById('start')||document.body).display==='block'", 240000)) throw new Error('no start button');
	const r = await js(b, "(()=>{const e=document.getElementById('start').getBoundingClientRect();return [e.x+e.width/2,e.y+e.height/2]})()");
	await clickAt(r[0], r[1]);
	if (!await waitFor(b, "!document.getElementById('status')", 240000)) throw new Error('the game never showed');
	for (let i = 0; i < 240 && !b.logs.some((l) => l.includes('[boot] first_frame')); i++) await sleep(500);
	await sleep(3000);
	for (let i = 0; i < 12 && (await m()).state !== 'TITLE'; i++) await key(...ENTER);
	await until((v) => v.ask, 8000);
	if ((await m()).ask) { await sleep(500); await key(...ESC); }
	check('the title is up', !!(await until((v) => v.state === 'TITLE' && !v.ask, 15000)), JSON.stringify(await m()));

	// ---- the room code copy, inside a key press (a user gesture), as the lobby's C does
	await send(b, 'Browser.grantPermissions', { permissions: ['clipboardReadWrite', 'clipboardSanitizedWrite'] }).catch(() => {});
	await js(b, `(() => { window.__copyRes = null; window.addEventListener('keydown', (e) => {
		if (e.code === 'F9') window.__copyRes = ${copyJs.replace('%s', JSON.stringify('K7Q-XD4'))}; }, { capture: true, once: true }); })()`);
	await key('F9', 'F9', 120);
	await sleep(600);
	const res = await js(b, 'window.__copyRes');
	const flag = await js(b, 'window.__echoCopy');
	const clip = await js(b, 'navigator.clipboard.readText().then((t) => t, (e) => "ERR " + e.name)', true).catch((e) => 'ERR ' + e.message);
	check('copy: the page copy says it worked', res === 'ok' || (res === 'wait' && flag === 'ok'), `${res} / ${flag}`);
	check('copy: the clipboard holds only the code', clip === 'K7Q-XD4', JSON.stringify(clip));
	check('copy: the game canvas keeps the keyboard', await js(b, "document.activeElement === document.getElementById('canvas') || document.activeElement === document.body"));

	// ---- training heist 1: its tutorial tip card is up with a ×
	await key(...['ArrowUp', 'ArrowUp', 38]);
	await key(...ENTER);
	for (let i = 0; i < 20 && (await m()).state !== 'PLAYING'; i++) { await sleep(1500); if ((await m()).state !== 'PLAYING') await key(...ENTER); }
	let v = await until((x) => x.state === 'PLAYING' && x.want && x.hint && x.tips > 0, 60000);
	check('a heist: mouse look wanted, a tip card up', !!v, JSON.stringify(await m()));
	await sleep(1500);
	const ui = await js(b, 'window.echoLook.ui || []');
	check('the game lists the tip\'s × for the page', ui.length > 0, JSON.stringify(ui));
	if (ui.length > 0) {
		const p = await js(b, `(() => { const c = document.getElementById('canvas'), r = c.getBoundingClientRect(), u = ${JSON.stringify(ui[0])};
			return [r.left + (u[0] + u[2] / 2) * r.width / c.width, r.top + (u[1] + u[3] / 2) * r.height / c.height]; })()`);
		const tips0 = (await m()).tips;
		await shot(b, join(out, 'tip_before.png'));
		await clickAt(p[0], p[1]);
		await sleep(800);
		v = await m();
		check('a click on the × takes no pointer lock', !v.locked && !(await js(b, 'document.pointerLockElement === document.getElementById("canvas")')), JSON.stringify(v));
		check('...and closes the tip', v.tips < tips0, `${tips0} -> ${v.tips}`);
		await shot(b, join(out, 'tip_after.png'));
		await sleep(1200);
		const C = await js(b, "(()=>{const e=document.getElementById('canvas').getBoundingClientRect();return [Math.round(e.x+e.width/2),Math.round(e.y+e.height*0.55)]})()");
		await clickAt(C[0], C[1]);
		v = await until((x) => x.locked, 4000);
		check('a click elsewhere still takes the pointer', !!v, JSON.stringify(await m()));
		await js(b, 'document.exitPointerLock()');
	}
	const errs = b.logs.filter((l) => /SCRIPT ERROR|USER ERROR/.test(l));
	check('no script errors', errs.length === 0, errs.slice(0, 3).join(' | '));
} catch (e) {
	ok = false;
	console.log('FAIL  ' + e.message);
	await shot(b, join(out, 'error.png'));
} finally {
	close(b);
}
console.log(ok ? 'ALL UI VETO CHECKS PASSED' : 'SOME UI VETO CHECKS FAILED');
process.exit(ok ? 0 : 1);
