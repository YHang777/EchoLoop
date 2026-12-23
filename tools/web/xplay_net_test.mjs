// Cross-play online test (docs/WEB_ONLINE.md "Cross-play"): desktop Godot processes and
// headless Chrome tabs in one WebRTC room on the local signalling server, every seat replaying
// its scripted inputs in lockstep (scripts/web_selftest.gd, selftest=net). Passes when every
// player ends with its own offline reference result, all end hashes are identical and nobody
// saw a desync. The desktop side needs the webrtc-native GDExtension (addons/webrtc_native).
//   python tools/web/serve.py build/web_demo 8075         (other shell; or --serve=PORT here)
//   node tools/web/xplay_net_test.mjs desk-web  [crew=2] [url]    desktop hosts, browser(s) join
//   node tools/web/xplay_net_test.mjs web-desk  [crew=2] [url]    browser hosts, desktop(s) join
//   node tools/web/xplay_net_test.mjs desk-desk [crew=2]          desktop <-> desktop (no browser)
//   ... --relay        every player skips WebRTC and plays through the room server's relay
//                      (desktop: -- --force-relay, browser: ?force_relay=1; no webrtc-native needed
//                      for a relayed desktop player); the server prints RELAY STATS (frames/s)
//   ... --relay-last   only the last joiner is relayed: a crew mixing direct and relayed links
// GODOT=path/to/godot_console.exe overrides the Godot binary.
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { launch, startGame, js, waitFor, close, sleep } from './cdp.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..', '..');
const args = process.argv.slice(2);
const mode = args.find((a) => /^(desk-web|web-desk|desk-desk)$/.test(a)) || 'desk-web';
const crew = Math.min(4, Math.max(2, parseInt((args.find((a) => a.startsWith('crew=')) || 'crew=2').slice(5), 10)));
const base = args.find((a) => a.startsWith('http')) || 'http://127.0.0.1:8075/';
const serve = args.find((a) => a.startsWith('--serve='));
const GODOT = process.env.GODOT || 'C:/Users/User/AppData/Local/Microsoft/WinGet/Links/godot_console.exe';
const SIG_PORT = 19400 + Math.floor(Math.random() * 500);
const signal = `ws://127.0.0.1:${SIG_PORT}`;
const relayAll = args.includes('--relay');
const relayLast = args.includes('--relay-last');
const relayed = (i) => relayAll || (relayLast && i === crew - 1);     // i: 0 = host
const stats = [];

const kids = [];
const sig = spawn(process.execPath, [join(here, '..', 'signal', 'server.mjs'), `--port=${SIG_PORT}`, '--stats'], { stdio: ['ignore', 'pipe', 'inherit'] });
kids.push(sig);
await new Promise((res) => sig.stdout.once('data', res));
sig.stdout.on('data', (d) => { for (const l of d.toString().split('\n')) if (l.startsWith('RELAY STATS')) stats.push(l.trim()); });
if (serve) {
	kids.push(spawn('python', [join(root, 'tools', 'web', 'serve.py'), join(root, 'build', 'web_demo'), serve.slice(8)], { stdio: 'ignore' }));
	await sleep(1500);
}

// ---- players: a desktop process or a browser tab, same little interface
function desktop(name, role, code = '', relay = false) {
	const a = ['--headless', '--path', root, '--', '--no-save', '--selftest=net', `--role=${role}`, `--crew=${crew}`, `--signal=${signal}`];
	if (relay) a.push('--force-relay');
	if (code) a.push(`--code=${code}`);
	const p = spawn(GODOT, a, { stdio: ['ignore', 'pipe', 'pipe'] });
	kids.push(p);
	const pl = { name, lines: [], done: false, ok: false, code: '', proc: p };
	let buf = '';
	const eat = (d) => {
		buf += d.toString();
		let i;
		while ((i = buf.indexOf('\n')) >= 0) {
			const l = buf.slice(0, i).replace(/\r$/, '');
			buf = buf.slice(i + 1);
			if (/^(OFFLINE|ONLINE|ROOM|CONNECTED|SELFTEST|  [A-Z_]+ loop)/.test(l)) pl.lines.push(l);
			if (/SCRIPT ERROR|desync/i.test(l) && !l.startsWith('ONLINE')) pl.lines.push('! ' + l.slice(0, 300));
			if (l.startsWith('ROOM ')) pl.code = l.slice(5).trim();
			if (l.startsWith('SELFTEST ')) { pl.done = true; pl.ok = l.includes(' PASS '); }
		}
	};
	p.stdout.on('data', eat);
	p.stderr.on('data', eat);
	p.on('exit', () => { if (!pl.done) { pl.done = true; pl.lines.push('(process exited)'); } });
	pl.wait = async (cond, ms) => { const t = Date.now(); while (Date.now() - t < ms) { if (cond(pl)) return true; await sleep(200); } return false; };
	pl.end = () => p.kill();
	return pl;
}

async function browser(name, port, role, code = '', relay = false) {
	const b = await launch(port, name);
	const url = `${base}?selftest=net&role=${role}&crew=${crew}${code ? `&code=${code}` : ''}&signal=${encodeURIComponent(signal)}${relay ? '&force_relay=1' : ''}`;
	if (!await startGame(b, url) && !await startGame(b, url)) throw new Error(`${name} did not start`);
	const pl = { name, lines: [], done: false, ok: false, code: '', b };
	const sync = async () => {
		const st = await js(b, 'window.echoSelftest');
		if (st) Object.assign(pl, { lines: st.lines, done: st.done, ok: st.ok, code: st.code || '' });
	};
	pl.wait = async (cond, ms) => { const t = Date.now(); while (Date.now() - t < ms) { await sync(); if (cond(pl)) return true; await sleep(500); } return false; };
	pl.end = () => close(b);
	return pl;
}

const players = [];
let ok = false;
const t0 = Date.now();
try {
	const hostWeb = mode === 'web-desk';
	const joinWeb = mode === 'desk-web';
	const host = hostWeb ? await browser('web-host', 9361, 'host', '', relayed(0)) : desktop('desk-host', 'host', '', relayed(0));
	players.push(host);
	if (!await host.wait((p) => p.code || p.done, 300000) || !host.code) throw new Error('host never opened a room: ' + host.lines.join(' | '));
	console.log(`${host.name}: room ${host.code} (${((Date.now() - t0) / 1000).toFixed(0)} s)`);
	for (let i = 1; i < crew; i++) {
		players.push(joinWeb ? await browser(`web-join${i}`, 9361 + i, 'join', host.code, relayed(i)) : desktop(`desk-join${i}`, 'join', host.code, relayed(i)));
	}
	await Promise.all(players.map((p) => p.wait((q) => q.done, 900000)));
	const res = [];
	for (const p of players) {
		console.log(`== ${p.name}`);
		for (const l of p.lines) console.log('   ' + l);
		const online = (p.lines.find((l) => l.startsWith('ONLINE')) || '').replace(/\s+desync=.*/, '');
		res.push({ ok: p.ok, online });
	}
	for (const p of players.splice(0)) p.end();     // the room closes: the server prints its relay stats
	await sleep(1500);
	for (const l of stats) console.log(l);
	if ((relayAll || relayLast) && !stats.length) console.log('(no relay traffic seen: the run did not use the relay)');
	const same = new Set(res.map((r) => r.online)).size === 1 && res[0].online !== '';
	ok = res.every((r) => r.ok) && same && (!(relayAll || relayLast) || stats.length > 0);
	console.log(ok ? `XPLAY NET PASS ${mode}${relayAll ? ' relayed' : relayLast ? ' mixed direct + relay' : ''} (crew ${crew}; identical end hashes, no desync; ${((Date.now() - t0) / 1000).toFixed(0)} s)`
		: `XPLAY NET FAIL ${mode} (${res.filter((r) => r.ok).length}/${crew} passed, end states ${same ? 'equal' : 'differ'})`);
} catch (e) {
	console.error(`XPLAY NET FAIL ${mode}`, e.message || e);
	for (const p of players) console.log(`  [${p.name}] ${p.lines.slice(-10).join(' | ')}`);
} finally {
	for (const p of players) p.end();
	for (const k of kids) k.kill();
}
process.exit(ok ? 0 : 1);
