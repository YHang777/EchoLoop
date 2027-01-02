// The web demo in Safari's engine (WebKit), Firefox and Chrome through Playwright (docs/WEB_DEMO.md,
// "Safari / WebKit and Firefox"). Boots the page, records what the browser offers (WebGL 2,
// KHR_parallel_shader_compile, full screen, pointer lock, clipboard, share), checks the
// "Rotate to landscape" cover on a phone, plays title -> training heist 1 with real input
// (keys and mouse; taps on a phone), measures avg fps / 1% low per screen, and runs the page's
// clipboard copy a frame after a press (as Clip.copy does). Writes report.json, log.txt, shots.
// Playwright is NOT a dependency of the repo: install it in a scratch folder
// (npm i playwright && npx playwright install webkit firefox) and point PLAYWRIGHT_DIR at it;
// without it the script says so and exits 0 (skipped).
//   python tools/web/serve.py build/web_demo 8824                  (other shell)
//   PLAYWRIGHT_DIR=<scratch>/node_modules/playwright node tools/web/browsers_check.mjs <webkit|firefox|chromium> <desktop|phone> [url] [out_dir]
// chromium uses the installed Chrome; ECHO_GPU=intel / =1 picks the built-in / fast GPU, ECHO_FHD=1 1920x1080.
// Note: Playwright's WebKit on Windows has no Web Audio and no Touch constructor (taps only), and
// its frame rates say nothing about a real iPhone or Mac.
import { mkdirSync, writeFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const PW = process.env.PLAYWRIGHT_DIR;
if (!PW || !existsSync(PW)) { console.log('SKIPPED: set PLAYWRIGHT_DIR to a Playwright install (node_modules/playwright)'); process.exit(0); }
const { webkit, firefox, chromium, devices } = await import(pathToFileURL(join(PW, 'index.mjs')).href);
const [bname = 'webkit', mode = 'desktop', base = 'http://localhost:8824/', out = 'build/browsers_check'] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const BT = { webkit, firefox, chromium }[bname];
const phone = mode === 'phone';
let ctxOpts;
if (phone) {
	if (bname === 'webkit') ctxOpts = { ...devices['iPhone 13 landscape'] };
	else ctxOpts = { viewport: { width: 844, height: 390 }, deviceScaleFactor: 2, hasTouch: true,
		userAgent: 'Mozilla/5.0 (Android 14; Mobile; rv:133.0) Gecko/133.0 Firefox/133.0' };
} else ctxOpts = { viewport: process.env.ECHO_FHD ? { width: 1920, height: 1080 } : { width: 1600, height: 900 } };
const launchOpts = { headless: true };
if (bname === 'chromium') { launchOpts.channel = 'chrome'; launchOpts.args = ['--mute-audio', '--window-position=3000,0', '--ignore-gpu-blocklist', ...(process.env.ECHO_GPU === 'intel' ? ['--use-angle=d3d11', '--enable-gpu', '--force_low_power_gpu'] : process.env.ECHO_GPU === '1' ? ['--use-angle=d3d11', '--enable-gpu'] : [])]; }
if (bname === 'firefox') launchOpts.firefoxUserPrefs = { 'media.volume_scale': '0.0', 'media.autoplay.default': 0 };
const browser = await BT.launch(launchOpts);
const context = await browser.newContext(ctxOpts);
const page = await context.newPage();
const logs = [];
page.on('console', (m) => logs.push(`[${m.type()}] ${m.text()}`));
page.on('pageerror', (e) => logs.push(`[exception] ${e.message}`));
await page.addInitScript(() => {
	window.__ft = []; let last = 0, drew = false;
	const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
	if (P) for (const f of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements', 'clear']) {
		const o = P[f]; P[f] = function () { drew = true; return o.apply(this, arguments); };
	}
	const R = window.requestAnimationFrame.bind(window);
	window.requestAnimationFrame = (cb) => R((t) => { drew = false; const s = performance.now(); cb(t); if (drew) { if (last) window.__ft.push(s - last); last = s; } });
});
// ECHO_DRAWSYNC=1: the first-draw probe and the program-link counter (tools/web/glprog.mjs):
// which draws / WebGL calls were slow, in which frame, behind the curtain or in view
if (process.env.ECHO_DRAWSYNC === '1') {
	const { GLPROG_SRC, DRAWSYNC_SRC } = await import('./glprog.mjs');
	await page.addInitScript(GLPROG_SRC + '\n' + DRAWSYNC_SRC);
}
const report = { browser: bname, mode, version: browser.version(), steps: [], fps: {} };
const step = (s) => { report.steps.push(s); console.log('STEP', s); };
const shot = async (n) => { try { await page.screenshot({ path: join(out, n + '.png') }); } catch (e) { console.log('shot fail', e.message); } };
const lastState = () => { const l = logs.filter((x) => x.includes('[stats]') && x.includes(' fps ')).pop() || ''; return (l.match(/\[stats\] (\w+) fps/) || [])[1] || ''; };
async function waitState(st, ms) { const t0 = Date.now(); while (Date.now() - t0 < ms) { if (lastState() === st) return true; await sleep(1000); } step(`timeout waiting ${st} (now ${lastState()})`); return false; }
async function measure(name, secs, act) {
	await sleep(1500);
	await page.evaluate(() => { window.__ft = []; });
	const t0 = Date.now(); let stop = false;
	const job = act ? (async () => { while (!stop) await act(); })() : null;
	while (Date.now() - t0 < secs * 1000) await sleep(250);
	stop = true; if (job) await job;
	const ft = (await page.evaluate(() => window.__ft.slice(1))) || [];
	const n = ft.length, tot = ft.reduce((a, x) => a + x, 0);
	const s = [...ft].sort((a, c) => c - a); const k = Math.max(1, Math.floor(n / 100));
	const r = { frames: n, avg: n ? +(1000 * n / tot).toFixed(1) : 0, low1: n ? +(1000 / (s.slice(0, k).reduce((a, x) => a + x, 0) / k)).toFixed(1) : 0, worst: +(s[0] || 0).toFixed(0), state: lastState() };
	report.fps[name] = r; console.log('MEASURE', name, JSON.stringify(r));
	await shot('fps_' + name);
}
const UI = () => page.evaluate(() => { const c = document.getElementById('canvas'); if (!c) return null; const r = c.getBoundingClientRect();
	const u = window.__echoUi || null; return { u, k: (u && u.vw ? u.vw : c.width) / Math.max(1, r.width), x: r.left, y: r.top }; });
const mid = (q, a) => a && a.length >= 4 ? [q.x + (a[0] + a[2] / 2) / q.k, q.y + (a[1] + a[3] / 2) / q.k] : null;
const ctr = (q, a) => a && a.length >= 2 ? [q.x + a[0] / q.k, q.y + a[1] / q.k] : null;
async function where(pick, ms = 15000) { const t0 = Date.now(); do { const q = await UI(); const p = q && q.u ? pick(q.u, q) : null; if (p) return p; await sleep(250); } while (Date.now() - t0 < ms); return null; }
const tap = async (x, y) => { await page.touchscreen.tap(x, y); await sleep(400); };
// synthetic touches (untrusted, but the engine reads only the touch lists): a hold / a drag
const synth = (type, pts) => page.evaluate(([type, pts]) => {
	const c = document.getElementById('canvas');
	const mk = (p, i) => new Touch({ identifier: i, target: c, clientX: p[0], clientY: p[1] });
	const list = pts.map(mk);
	const ev = new TouchEvent(type, { bubbles: true, cancelable: true, touches: type === 'touchend' ? [] : list, targetTouches: type === 'touchend' ? [] : list, changedTouches: list });
	c.dispatchEvent(ev); return true;
}, [type, pts]).catch((e) => { console.log('synth touch failed:', e.message); return false; });

try {
	await page.goto(base + '?stats');
	await page.waitForFunction(() => getComputedStyle(document.getElementById('start') || document.body).display === 'block' ||
		getComputedStyle(document.getElementById('notice')).display === 'block', null, { timeout: 300000 });
	const feat = await page.evaluate(() => {
		const g = document.createElement('canvas').getContext('webgl2');
		const ac = window.__echoAudioCtxs;
		return { notice: document.getElementById('notice').innerText, webgl2: !!g, gpu: window.echoGpu(), khr: !!(g && g.getExtension('KHR_parallel_shader_compile')),
			touchClass: document.body.classList.contains('touch'), start: document.getElementById('start').textContent,
			iosTip: getComputedStyle(document.getElementById('ios')).display, fsApi: !!document.documentElement.requestFullscreen,
			wkFs: !!document.documentElement.webkitRequestFullscreen, plock: !!HTMLCanvasElement.prototype.requestPointerLock,
			readText: !!(navigator.clipboard && navigator.clipboard.readText), writeText: !!(navigator.clipboard && navigator.clipboard.writeText),
			share: !!navigator.share, canShare: !!navigator.canShare, orientLock: !!(screen.orientation && screen.orientation.lock),
			vv: !!window.visualViewport, worklet: !!window.AudioWorkletNode, prelink: window.echoPrelink.stats(), dpr: devicePixelRatio,
			ua: navigator.userAgent, safe: getComputedStyle(document.body).getPropertyValue('padding') };
	});
	report.features = feat; console.log('FEATURES', JSON.stringify(feat, null, 1));
	await shot('00_splash');
	if (feat.notice) throw new Error('notice: ' + feat.notice);
	if (phone) {
		// portrait: the rotate cover
		const vp = page.viewportSize();
		await page.setViewportSize({ width: vp.height, height: vp.width }); await sleep(800);
		report.rotateCover = await page.evaluate(() => getComputedStyle(document.getElementById('rotate')).display);
		await shot('00b_portrait'); step('portrait rotate cover: ' + report.rotateCover);
		await page.setViewportSize(vp); await sleep(800);
		report.rotateCoverLandscape = await page.evaluate(() => getComputedStyle(document.getElementById('rotate')).display);
	}
	const r = await page.evaluate(() => { const e = document.getElementById('start').getBoundingClientRect(); return [e.x + e.width / 2, e.y + e.height / 2]; });
	const t0 = Date.now();
	if (phone) await tap(r[0], r[1]); else await page.mouse.click(r[0], r[1]);
	await page.waitForFunction(() => !document.getElementById('status'), null, { timeout: 300000 });
	step(`game up in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
	report.audio = await page.evaluate(() => (window.__echoAudioCtxs || []).map((c) => c.state + ' ' + c.sampleRate));
	step('audio contexts: ' + report.audio.join(', '));
	report.canvas = await page.evaluate(() => { const c = document.getElementById('canvas'); return `${c.width}x${c.height} css ${c.clientWidth}x${c.clientHeight}`; });
	await sleep(12000);
	await shot('01_after_boot');
	step('state after boot: ' + lastState());
	if (phone) {
		for (let i = 0; i < 3 && lastState() === 'INTRO'; i++) { await synth('touchstart', [[380, 20]]); await sleep(4000); await synth('touchend', [[380, 20]]); await sleep(2500); }
		const ask = await where((u, q) => mid(q, (u.ask || {}).Skip), 30000);
		if (ask) { await tap(ask[0], ask[1]); step('tapped Skip on the guide question'); } else step('no guide question');
		await sleep(2500); await shot('02_title');
		await measure('title', 10);
		const q = await UI();
		const tc = (q.u.jobs || []).findIndex((j) => j[4] === 0 && !j[5]);
		if (q.u.sel === tc) { const p = mid(q, q.u.title['Loop heists']); await tap(p[0], p[1]); step('tap Solo'); }
		else { const p = mid(q, q.u.jobs[tc]); await tap(p[0], p[1]); step('tap training card'); }
		await sleep(3000);
		if (lastState() === 'TITLE') { const q2 = await UI(); const p = mid(q2, q2.u.title['Loop heists']); if (p) { await tap(p[0], p[1]); step('tap Solo (2)'); } }
		if (await waitState('BRIEFING', 120000)) { step('BRIEFING'); await shot('03_briefing'); await measure('briefing', 8); }
		for (let i = 0; i < 10 && lastState() !== 'PLAYING'; i++) {
			const p = await where((u, qq) => u.state === 'BRIEFING' && mid(qq, (u.card || {}).ENTER), 2000);
			if (p) await tap(p[0], p[1]);
			await sleep(4000);
		}
		step('state: ' + lastState());
		if (lastState() === 'PLAYING') {
			await sleep(2000);
			const st = await where((u, qq) => ctr(qq, u.stick), 10000);
			step('stick at ' + JSON.stringify(st));
			let ok = !!st;
			await measure('heist_walk', 15, async () => {
				if (!ok) { await sleep(500); return; }
				ok = await synth('touchstart', [st]);
				for (let i = 0; i < 8 && ok; i++) { await synth('touchmove', [[st[0] + 4, st[1] - 40]]); await sleep(200); }
				await synth('touchend', [[st[0] + 4, st[1] - 40]]);
			});
			const use = await where((u, qq) => ctr(qq, (u.touch || {}).p1_use), 3000);
			if (use) { await tap(use[0], use[1]); step('tapped Use'); }
			await sleep(1500); await shot('05_heist');
		}
	} else {
		await page.mouse.click(800, 40); await sleep(3000);
		await page.keyboard.press('Escape'); await sleep(3000);
		await shot('02_title'); step('state: ' + lastState());
		await measure('title', 10, async () => { await page.mouse.move(100 + Math.random() * 400, 700); await sleep(100); });
		await page.keyboard.press('KeyW'); await sleep(400); await page.keyboard.press('Enter');
		if (await waitState('BRIEFING', 120000)) { await shot('03_briefing'); await measure('briefing', 8); }
		for (let i = 0; i < 8 && lastState() !== 'PLAYING'; i++) { await page.keyboard.press('Enter'); await sleep(3000); }
		step('state: ' + lastState());
		await sleep(8000); await page.mouse.click(800, 450); await sleep(1500);
		report.pointerLock = await page.evaluate(() => ({ locked: document.pointerLockElement === document.getElementById('canvas'), failed: window.echoLook.failed, want: window.echoLook.on }));
		step('pointer lock: ' + JSON.stringify(report.pointerLock));
		await measure('heist_walk', 15, async () => {
			await page.keyboard.down('KeyW');
			for (let i = 0; i < 8; i++) { await page.mouse.move(800 + (i % 2 ? 30 : -30), 450); await sleep(120); }
			await page.keyboard.up('KeyW');
		});
		if (lastState() === 'PLAYING') {
			// (Firefox: the first Esc only ends the pointer lock and never reaches the page)
			await page.evaluate(() => document.exitPointerLock && document.exitPointerLock()); await sleep(500);
			await page.keyboard.press('Escape'); await sleep(1500);     // (the pause menu takes its first keys only once it is up)
			for (let i = 0; i < 3; i++) { await page.keyboard.press('KeyS'); await sleep(400); }
			await page.keyboard.press('Enter');
			await waitState('TITLE', 90000); await sleep(3000);     // (leaving takes a while: the pause menu's last row)
		}
		for (let i = 0; i < 2; i++) { await page.keyboard.press('KeyS'); await sleep(400); }     // (past The Rush)
		 await page.keyboard.press('Enter');
		await sleep(20000);
		await page.mouse.click(800, 450); await sleep(1000);
		await measure('hideout', 12, async () => { await page.keyboard.down('KeyW'); for (let i = 0; i < 6; i++) { await page.mouse.move(800 + (i % 2 ? 40 : -40), 450); await sleep(120); } await page.keyboard.up('KeyW'); await page.keyboard.down('KeyS'); await sleep(700); await page.keyboard.up('KeyS'); });
		await page.keyboard.press('Escape'); await sleep(1000);
	}
	// the page's clipboard copy, run a frame after a real press (as the engine does: Clip.copy)
	const COPY = (t) => `(function (t) { window.__echoCopy = null; var ok = false; try { var a = document.createElement('textarea'); a.value = t; a.setAttribute('readonly', '');
		a.style.position = 'fixed'; a.style.left = '-9999px'; document.body.appendChild(a); a.select(); a.setSelectionRange(0, t.length); ok = document.execCommand('copy'); document.body.removeChild(a); } catch (e) { ok = false; }
		if (ok) { window.__echoCopy = 'ok'; return 'ok'; } try { navigator.clipboard.writeText(t).then(function () { window.__echoCopy = 'ok'; }, function (e) { window.__echoCopy = 'fail ' + e.name; }); return 'wait'; } catch (e) { window.__echoCopy = 'fail ' + e.name; return 'fail'; } })(${JSON.stringify(t)})`;
	await page.evaluate((src) => {
		window.__clipTest = [];
		const once = () => { window.removeEventListener('pointerdown', once, true); requestAnimationFrame(() => { window.__clipTest.push('copy-in-raf ' + eval(src));
			try { navigator.clipboard.readText().then((t) => window.__clipTest.push('readText ok ' + String(t).slice(0, 12)), (e) => window.__clipTest.push('readText fail ' + e.name)); } catch (e) { window.__clipTest.push('readText throws ' + e.name); }
			try { const r = document.documentElement.requestFullscreen && document.documentElement.requestFullscreen(); if (r && r.then) r.then(() => { window.__clipTest.push('fs ok'); document.exitFullscreen(); }, (e) => window.__clipTest.push('fs refused ' + e.name)); } catch (e) { window.__clipTest.push('fs throws ' + e.name); }
		}); };
		window.addEventListener('pointerdown', once, true);
	}, COPY('ABC-123'));
	if (phone) await tap(20, 20); else { await page.keyboard.press('Escape'); await sleep(500); await page.mouse.click(20, 20); }
	await sleep(3000);
	report.clipboard = await page.evaluate(() => [...window.__clipTest, 'async copy: ' + window.__echoCopy]);
	try { report.permClip = await page.evaluate(() => navigator.permissions.query({ name: 'clipboard-read' }).then((p) => p.state, (e) => 'query refused: ' + e.name)); } catch (e) { report.permClip = 'error ' + e.message; }
	step('clipboard: ' + JSON.stringify(report.clipboard) + ' perm ' + report.permClip);
	report.audioEnd = await page.evaluate(() => (window.__echoAudioCtxs || []).map((c) => c.state));
	report.prelink = await page.evaluate(() => window.echoPrelink.stats());
} catch (e) {
	step('error: ' + e.message.split('\n')[0]);
	await shot('zz_error');
} finally {
	if (process.env.ECHO_DRAWSYNC === '1') {
		try {
			const d = await page.evaluate(() => ({ g: window.__gld, links: window.__glp ? window.__glp.links : [] }));
			report.drawsync = d;
			const fmt = (x) => `f${x.f} ${x.ms} ms ${x.call}${x.defs !== undefined ? ' ' + x.body + ' [' + (x.defs || '') + '] vao ' + x.vao + ' fbo ' + x.fbo : ' ' + x.a} ${x.sc}${x.cu ? ' (curtain)' : ' IN VIEW'}`;
			console.log(`DRAWSYNC: ${d.g.firsts} first draws, ${d.g.syncMs.toFixed(0)} ms in them; slow first draws in view:`);
			for (const x of d.g.slow.filter((x) => !x.cu).sort((a, c) => c.ms - a.ms).slice(0, 40)) console.log('  ' + fmt(x));
			console.log('slow first draws behind the curtain: ' + d.g.slow.filter((x) => x.cu).length + ', ' + d.g.slow.filter((x) => x.cu).reduce((a, x) => a + x.ms, 0).toFixed(0) + ' ms');
			console.log('single WebGL calls over 20 ms:');
			for (const x of d.g.calls.sort((a, c) => c.ms - a.ms).slice(0, 30)) console.log('  ' + fmt(x));
			const lv = d.links.filter((x) => !x.cu);
			console.log(`program links in view: ${lv.length}, ${lv.reduce((a, x) => a + x.ms, 0).toFixed(0)} ms: ` + lv.slice(0, 20).map((x) => `${x.ms} ${x.body} ${x.sc}`).join(', '));
		} catch (e) { console.log('drawsync summary failed: ' + e.message); }
	}
	report.errors = logs.filter((l) => l.includes('[exception]') || /SCRIPT ERROR|USER ERROR|^\[error\]/.test(l)).slice(0, 25);
	writeFileSync(join(out, 'log.txt'), logs.join('\n'));
	writeFileSync(join(out, 'report.json'), JSON.stringify(report, null, 1));
	console.log('REPORT', JSON.stringify(report, null, 1));
	await browser.close();
	process.exit(0);
}
