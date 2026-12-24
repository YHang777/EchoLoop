// Web <-> web online test (docs/WEB_ONLINE.md): the local signalling server, the exported
// demo served by serve.py, and N headless Chrome instances (separate profiles). Tab 1 hosts a
// WebRTC room, the others join by its code, and every tab replays its seat's scripted inputs
// in lockstep (scripts/web_selftest.gd, ?selftest=net). Passes when every tab ends with the
// offline reference result, the same end hash, and no desync.
//   python tools/web/serve.py           (other shell; or --serve to start it here)
//   node tools/web/net_web_test.mjs [crew=4] [--serve] [--relay] [--shots=build/web_net_shots] [url]
//   --relay: every tab skips WebRTC and plays through the room server's relay (?force_relay=1)
//   --phone: the joining tabs are phones (844 x 390 landscape, touch, an iPhone user agent): the
//            page passes --web-touch, so they run the touch mode and the phone graphics level
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { launch, startGame, js, waitFor, shot, close, sleep, send } from './cdp.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..', '..');
const args = process.argv.slice(2);
const crew = Math.min(4, Math.max(2, parseInt((args.find((a) => a.startsWith('crew=')) || 'crew=4').slice(5), 10)));
const shots = (args.find((a) => a.startsWith('--shots=')) || '--shots=build/web_net_shots').slice(8);
const base = args.find((a) => a.startsWith('http')) || 'http://127.0.0.1:8060/';
const SIG_PORT = 18900 + Math.floor(Math.random() * 500);
const relay = args.includes('--relay');
const phone = args.includes('--phone');
const rq = relay ? '&force_relay=1' : '';
const stats = [];
mkdirSync(shots, { recursive: true });

const kids = [];
const sig = spawn(process.execPath, [join(here, '..', 'signal', 'server.mjs'), `--port=${SIG_PORT}`, '--stats'], { stdio: ['ignore', 'pipe', 'inherit'] });
kids.push(sig);
await new Promise((res) => sig.stdout.once('data', res));
sig.stdout.on('data', (d) => { for (const l of d.toString().split('\n')) if (l.startsWith('RELAY STATS')) stats.push(l.trim()); });
if (args.includes('--serve')) {
	const srv = spawn('python', [join(root, 'tools', 'web', 'serve.py'), join(root, 'build', 'web_demo')], { stdio: 'ignore' });
	kids.push(srv);
	await sleep(1500);
}

const signal = `ws://127.0.0.1:${SIG_PORT}`;
const tabs = [];
let ok = false;
try {
	for (let i = 0; i < crew; i++) tabs.push(await launch(9350 + i, i === 0 ? 'host' : (phone ? `phone${i}` : `join${i}`)));
	if (phone) {
		for (const b of tabs.slice(1)) {
			await send(b, 'Emulation.setDeviceMetricsOverride', { width: 844, height: 390, deviceScaleFactor: 2, mobile: true,
				screenOrientation: { type: 'landscapePrimary', angle: 90 } });
			await send(b, 'Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
			await send(b, 'Emulation.setUserAgentOverride', { userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1', platform: 'iPhone' });
		}
	}
	const t0 = Date.now();
	const hostUrl = `${base}?selftest=net&role=host&crew=${crew}&signal=${encodeURIComponent(signal)}${rq}`;
	if (!await startGame(tabs[0], hostUrl)) throw new Error('host tab did not start');
	console.log(`host tab started (${((Date.now() - t0) / 1000).toFixed(0)} s)`);
	if (!await waitFor(tabs[0], "window.echoSelftest && (window.echoSelftest.code || window.echoSelftest.done)", 300000)) throw new Error('host never opened a room');
	const code = await js(tabs[0], 'window.echoSelftest.code');
	if (!code) throw new Error('host failed: ' + JSON.stringify(await js(tabs[0], 'window.echoSelftest.lines')));
	console.log('room code', code);
	for (const b of tabs.slice(1)) {          // one at a time: each boot downloads ~85 MB and compiles the wasm
		const url = `${base}?selftest=net&role=join&crew=${crew}&code=${code}&signal=${encodeURIComponent(signal)}${rq}`;
		if (!await startGame(b, url) && !await startGame(b, url)) throw new Error(`${b.name} did not start`);
	}
	console.log(`joiner tabs started (${((Date.now() - t0) / 1000).toFixed(0)} s)`);
	await Promise.all(tabs.map((b) => waitFor(b, "window.echoSelftest && (window.echoSelftest.state === 'playing' || window.echoSelftest.done)", 300000)));
	await sleep(4000);
	for (const b of tabs) await shot(b, join(shots, `net_${b.name}_playing.png`));
	await Promise.all(tabs.map((b) => waitFor(b, 'window.echoSelftest && window.echoSelftest.done', 900000)));
	for (const b of tabs) await shot(b, join(shots, `net_${b.name}_end.png`));
	const res = [];
	for (const b of tabs) {
		const st = (await js(b, 'window.echoSelftest')) || { lines: ['(no self-test state)'], ok: false };
		console.log(`== ${b.name}`);
		for (const l of st.lines) console.log('   ' + l);
		const online = (st.lines.find((l) => l.startsWith('ONLINE')) || '').replace(/\s+desync=.*/, '');
		res.push({ ok: st.ok, online });
	}
	if (relay) {
		for (const b of tabs.splice(0)) close(b);      // the room closes: the server prints its relay stats
		await sleep(1500);
		for (const l of stats) console.log(l);
	}
	const same = new Set(res.map((r) => r.online)).size === 1 && res[0].online !== '';
	ok = res.every((r) => r.ok) && same && (!relay || stats.length > 0);
	console.log(ok ? `WEB NET PASS (${crew} browsers over ${relay ? 'the relay' : 'WebRTC'}; identical end hashes, no desync; ${((Date.now() - t0) / 1000).toFixed(0)} s)`
		: `WEB NET FAIL (${res.filter((r) => r.ok).length}/${crew} passed, end states ${same ? 'equal' : 'differ'})`);
	if (!ok) for (const b of tabs) for (const l of b.logs.slice(-15)) console.log(`  [${b.name}] ${l.slice(0, 300)}`);
} catch (e) {
	console.error('WEB NET FAIL', e.message || e);
	for (const b of tabs) for (const l of b.logs.slice(-15)) console.log(`  [${b.name}] ${l.slice(0, 300)}`);
} finally {
	for (const b of tabs) close(b);
	for (const k of kids) k.kill();
}
process.exit(ok ? 0 : 1);
