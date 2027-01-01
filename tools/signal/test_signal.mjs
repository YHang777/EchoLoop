// Signalling protocol tests (Node 22+, no packages): starts server.mjs on a free port and
// checks host / join / relay, bad code, room full, version mismatch, oversized message,
// rate limit, host leaving and room expiry; the relay (opt-in, binary framing, addressing,
// caps, rate, room budget, daily budget refusal) on a second server; then runs the Cloudflare worker's Room class
// against a mock Durable Object context. docs/WEB_ONLINE.md
//   node tools/signal/test_signal.mjs
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const PORT = 18787 + Math.floor(Math.random() * 1000);
const BASE = `ws://127.0.0.1:${PORT}`;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let fails = 0, passes = 0;
function check(ok, what) {
	if (ok) { passes++; console.log('  ok   ' + what); } else { fails++; console.log('  FAIL ' + what); }
}

// A client that queues every message it gets.
function client(path, base = BASE) {
	return new Promise((res) => {
		const ws = new WebSocket(base + path);
		ws.binaryType = 'arraybuffer';
		const c = { ws, q: [], waiters: [], closed: null };
		ws.onmessage = (m) => { const d = typeof m.data === 'string' ? JSON.parse(m.data) : { bin: new Uint8Array(m.data) }; const w = c.waiters.shift(); if (w) w(d); else c.q.push(d); };
		ws.onclose = (e) => { c.closed = e.code; for (const w of c.waiters.splice(0)) w(null); };
		ws.onopen = () => res(c);
		ws.onerror = () => {};
	});
}
function next(c, ms = 3000) {
	if (c.q.length) return Promise.resolve(c.q.shift());
	return new Promise((res) => {
		const w = (d) => { clearTimeout(t); res(d); };
		const t = setTimeout(() => { c.waiters = c.waiters.filter((x) => x !== w); res(null); }, ms);   // (a stale waiter would eat the next message)
		c.waiters.push(w);
	});
}
const send = (c, o) => c.ws.send(typeof o === 'string' || o instanceof Uint8Array ? o : JSON.stringify(o));
const frame = (type, peer, ...rest) => new Uint8Array([type, peer, ...rest]);
async function startServer(port, extra) {
	const p = spawn(process.execPath, [join(here, 'server.mjs'), `--port=${port}`, ...extra], { stdio: ['ignore', 'pipe', 'inherit'] });
	await new Promise((res) => p.stdout.once('data', res));
	return p;
}
async function closedWith(c, ms = 2000) {
	const t0 = Date.now();
	while (c.closed === null && Date.now() - t0 < ms) await sleep(20);
	return c.closed;
}

const srv = spawn(process.execPath, [join(here, 'server.mjs'), `--port=${PORT}`, '--ttl=2'], { stdio: ['ignore', 'pipe', 'inherit'] });
await new Promise((res) => srv.stdout.once('data', res));

try {
	console.log('signalling server (local runner)');
	// host + join + relay both ways
	const h = await client('/host?v=1&g=2');
	const hosted = await next(h);
	check(hosted?.t === 'hosted' && /^[0-9A-HJKMNP-TV-Z]{6}$/.test(hosted.code) && hosted.id === 1, 'host gets a 6-character room code');
	check(Array.isArray(hosted?.ice) && hosted.ice.some((s) => String(s.urls).includes('stun:stun.l.google.com:19302')), 'ICE list has the STUN servers');
	const code = hosted.code;
	const pretty = code.slice(0, 3).toLowerCase() + '-' + code.slice(3).toLowerCase();
	const j1 = await client(`/join/${pretty}?v=1&g=2`);
	const joined = await next(j1);
	check(joined?.t === 'joined' && joined.id === 2, 'joiner by code (lower case, dash) gets peer id 2');
	const pj = await next(h);
	check(pj?.t === 'peer' && pj.id === 2, 'host is told about peer 2');
	send(h, { t: 'sig', to: 2, d: { k: 'offer', sdp: 'v=0 x' } });
	const off = await next(j1);
	check(off?.t === 'sig' && off.from === 1 && off.d.k === 'offer', 'host -> joiner offer relayed');
	send(j1, { t: 'sig', to: 1, d: { k: 'answer', sdp: 'v=0 y' } });
	const ans = await next(h);
	check(ans?.t === 'sig' && ans.from === 2 && ans.d.k === 'answer', 'joiner -> host answer relayed');
	// joiners can only talk to the host
	const j2 = await client(`/join/${code}?v=1&g=2`); await next(j2); await next(h);
	send(j2, { t: 'sig', to: 2, d: { k: 'ice' } });
	check((await next(j1, 400)) === null, 'joiner -> joiner messages are not relayed');
	send(h, { t: 'ping' });
	check((await next(h))?.t === 'pong', 'ping / pong');
	// room full: host + 5
	const j3 = await client(`/join/${code}?v=1&g=2`); await next(j3); await next(h);
	for (let i = 0; i < 2; i++) { const jx = await client(`/join/${code}?v=1&g=2`); await next(jx); await next(h); }
	const j4 = await client(`/join/${code}?v=1&g=2`);
	const full = await next(j4);
	check(full?.t === 'error' && full.code === 'full' && (await closedWith(j4)) === 4002, 'seventh player: room full (6 seats)');
	// a seat frees up when a joiner leaves; ids are never reused
	j3.ws.close();
	const left = await next(h);
	check(left?.t === 'peer_left' && left.id === 4, 'host is told when a joiner leaves');
	const j5 = await client(`/join/${code}?v=1&g=2`);
	const j5m = await next(j5);
	check(j5m?.t === 'joined' && j5m.id === 7, 'the freed seat takes a new peer id (7)');
	await next(h);
	// bad code
	const bad = await client('/join/ZZZZZZ?v=1&g=2');
	const badm = await next(bad);
	check(badm?.code === 'bad_code' && (await closedWith(bad)) === 4001, 'unknown code: bad_code');
	// version mismatch: signalling protocol, then game protocol
	const vv = await client(`/join/${code}?v=9&g=2`);
	check((await next(vv))?.code === 'version' && (await closedWith(vv)) === 4003, 'signalling version mismatch refused');
	const vg = await client(`/join/${code}?v=1&g=3`);
	check((await next(vg))?.code === 'version', 'game protocol mismatch refused');
	const hv = await client('/host?v=0');
	check((await next(hv))?.code === 'version', 'host with a wrong version refused');
	// oversized and malformed messages
	send(j5, { t: 'sig', to: 1, d: { k: 'ice', pad: 'x'.repeat(20000) } });
	const big = await next(j5);
	check(big?.code === 'too_big' && (await closedWith(j5)) === 4004, 'oversized message: too_big + closed');
	await next(h);           // peer_left 5
	send(j2, 'not json');
	check((await next(j2))?.code === 'bad_msg' && (await closedWith(j2)) === 4007, 'malformed message: bad_msg + closed');
	await next(h);
	// rate limit
	for (let i = 0; i < 200; i++) send(j1, { t: 'ping' });
	let rated = null;
	for (let i = 0; i < 210 && !rated; i++) { const m = await next(j1, 1000); if (!m || m.t === 'error') rated = m || { code: 'none' }; }
	check(rated?.code === 'rate' && (await closedWith(j1)) === 4005, 'message flood: rate + closed');
	await next(h);
	// host leaves: joiners are told
	const h2 = await client('/host?v=1&g=2'); const c2 = (await next(h2)).code;
	const k1 = await client(`/join/${c2}?v=1&g=2`); await next(k1);
	h2.ws.close();
	const hl = await next(k1);
	check(hl?.code === 'host_left' && (await closedWith(k1)) === 4008, 'host leaves: joiners get host_left');
	const k2 = await client(`/join/${c2}?v=1&g=2`);
	check((await next(k2))?.code === 'bad_code', 'a closed room\'s code no longer works');
	// expiry (server started with --ttl=2)
	const h3 = await client('/host?v=1&g=2'); const c3 = (await next(h3)).code;
	await sleep(3200);
	const ex = await next(h3, 1500);
	check(ex?.code === 'expired' && (await closedWith(h3)) === 4006, 'room expires after its time to live');
	const k3 = await client(`/join/${c3}?v=1&g=2`);
	check((await next(k3))?.code === 'bad_code', 'an expired room\'s code no longer works');
	check((await closedWith(h)) === 4006, 'the first room expired too');
} catch (e) {
	fails++; console.log('  FAIL exception', e);
} finally {
	srv.kill();
}

// ---------------------------------------------------------------- relay (local runner)
console.log('relay (local runner)');
const RPORT = PORT + 1000;
const RBASE = `ws://127.0.0.1:${RPORT}`;
const rsrv = await startServer(RPORT, ['--relay-bytes=200000']);
try {
	const h = await client('/host?v=1&g=2', RBASE); const code = (await next(h)).code;
	const a = await client(`/join/${code}?v=1&g=2`, RBASE); await next(a); await next(h);
	const b = await client(`/join/${code}?v=1&g=2`, RBASE); await next(b); await next(h);
	send(a, frame(1, 1, 2, 7, 7));
	check((await next(h, 400)) === null, 'relay: binary frames before both opted in are dropped');
	send(a, { t: 'relay' });
	const ask = await next(h);
	check(ask?.t === 'relay' && ask.from === 2, 'relay: the joiner\'s opt-in reaches the host');
	send(h, { t: 'relay', to: 2 });
	const onH = await next(h), onA = await next(a);
	check(onH?.t === 'relay_on' && onH.id === 2 && onA?.t === 'relay_on' && onA.id === 1, 'relay: both opted in -> relay_on to both');
	send(a, frame(1, 1, 2, 0xAB, 0xCD));
	const got = await next(h);
	check(got?.bin && got.bin[0] === 1 && got.bin[1] === 2 && got.bin[2] === 2 && got.bin[3] === 0xAB && got.bin.length === 5,
		'relay: joiner -> host frame arrives, destination rewritten to the source (2)');
	send(h, frame(2, 2, 2, 1, 0, 9));
	const gotA = await next(a);
	check(gotA?.bin && gotA.bin[0] === 2 && gotA.bin[1] === 1 && gotA.bin[5] === 9, 'relay: host -> joiner batch frame arrives from peer 1');
	send(a, frame(1, 3, 2, 1));
	send(a, frame(1, 0, 2, 1));
	check((await next(b, 300)) === null && (await next(h, 300)) === null, 'relay: a joiner can only address the host (not joiners, not broadcast)');
	send(h, frame(1, 3, 2, 1));
	check((await next(b, 300)) === null, 'relay: the host cannot reach a joiner that did not opt in');
	send(h, frame(1, 0, 2, 5));
	const bc = await next(a);
	check(bc?.bin && bc.bin[1] === 1 && bc.bin[3] === 5 && (await next(b, 300)) === null, 'relay: host broadcast (0) reaches only relayed joiners');
	send(b, frame(1, 1, 2, 1));
	check((await next(h, 300)) === null, 'relay: a joiner that did not opt in cannot send');
	send(a, frame(9, 1, 2, 1));
	check((await next(a))?.code === 'bad_msg' && (await closedWith(a)) === 4007, 'relay: unknown frame type: bad_msg + closed');
	const left = await next(h);
	check(left?.t === 'peer_left' && left.id === 2, 'relay: host told when a relayed joiner leaves');
	// payload cap
	send(b, { t: 'relay' }); await next(h); send(h, { t: 'relay', to: 3 }); await next(h); await next(b);
	send(b, new Uint8Array(2100).fill(1));
	check((await next(b))?.code === 'too_big' && (await closedWith(b)) === 4004, 'relay: frame over 2 KB: too_big + closed');
	await next(h);
	// relay token bucket (separate from signalling): 240 burst, 100/s
	const c = await client(`/join/${code}?v=1&g=2`, RBASE); await next(c); await next(h);
	send(c, { t: 'relay' }); await next(h); send(h, { t: 'relay', to: 4 }); await next(h); await next(c);
	for (let i = 0; i < 400; i++) send(c, frame(1, 1, 2, 1));
	let rated = null;
	for (let i = 0; i < 420 && !rated; i++) { const m = await next(c, 1000); if (!m || m.t === 'error') rated = m || { code: 'none' }; }
	check(rated?.code === 'rate' && (await closedWith(c)) === 4005, 'relay: frame flood: rate + closed (relay bucket)');
	while (await next(h, 300)) {}
	// host kicks: drop closes the joiner
	const k = await client(`/join/${code}?v=1&g=2`, RBASE); await next(k); await next(h);
	send(h, { t: 'drop', to: 5 });
	check((await next(k))?.code === 'kicked' && (await closedWith(k)) === 4010, 'relay: host drop closes that joiner (kicked)');
	await next(h);
	const k2 = await client(`/join/${code}?v=1&g=2`, RBASE); await next(k2); await next(h);
	send(k2, { t: 'drop', to: 1 });
	check((await next(k2))?.code === 'bad_msg', 'relay: a joiner cannot drop anyone');
	await next(h);
	// room hourly byte budget (server started with --relay-bytes=200000)
	const h2 = await client('/host?v=1&g=2', RBASE); const code2 = (await next(h2)).code;
	const d = await client(`/join/${code2}?v=1&g=2`, RBASE); await next(d); await next(h2);
	send(d, { t: 'relay' }); await next(h2); send(h2, { t: 'relay', to: 2 }); await next(h2); await next(d);
	const big = new Uint8Array(2000).fill(3); big[0] = 1; big[1] = 1;
	let off = null;
	for (let i = 0; i < 120 && !off; i++) {
		send(d, big);
		await sleep(20);
		while (true) { const m = await next(h2, 5); if (!m) break; if (m.t === 'relay_off') off = m; }
	}
	check(off?.code === 'relay_budget' && off.id === 2, 'relay: room byte budget spent -> relay_off relay_budget (sockets stay open)');
	check(d.closed === null && h2.closed === null, 'relay: the room stays open after the budget ends the relay');
	// daily budget spent (a server with --relay-day=0) -> new relays refused
	const zsrv = await startServer(RPORT + 1, ['--relay-day=0']);
	const ZBASE = `ws://127.0.0.1:${RPORT + 1}`;
	const h3 = await client('/host?v=1&g=2', ZBASE); const code3 = (await next(h3)).code;
	const e1 = await client(`/join/${code3}?v=1&g=2`, ZBASE); await next(e1); await next(h3);
	send(e1, { t: 'relay' }); await next(h3); send(h3, { t: 'relay', to: 2 });
	const refused = await next(h3), refusedJ = await next(e1);
	check(refused?.t === 'relay_off' && refused.code === 'relay_busy' && /Relay is busy today/.test(refusedJ?.msg || ''),
		'relay: daily free budget spent -> new relays refused: "Relay is busy today, ..."');
	send(h3, { t: 'ping' });
	check((await next(h3))?.t === 'pong', 'relay: the server keeps working after refusing');
	zsrv.kill();
} catch (e) {
	fails++; console.log('  FAIL relay exception', e);
} finally {
	rsrv.kill();
}

// ---------------------------------------------------------------- public rooms ("Find a crew")
console.log('public rooms (local runner + Directory)');
const PPORT = PORT + 2000;
const PBASE = `ws://127.0.0.1:${PPORT}`;
const psrv = await startServer(PPORT, []);
const list = async (g, v = 1) => (await fetch(`http://127.0.0.1:${PPORT}/list?v=${v}&g=${g}`)).json();
try {
	const ph = await client('/host?v=1&g=13', PBASE); const pc = (await next(ph)).code;
	check((await list(13)).rooms.length === 0, 'list: a new room is private (not listed)');
	send(ph, { t: 'pub', on: true, open: true, m: 'demo' });
	await sleep(100);
	let l = await list(13);
	check(l.t === 'list' && l.rooms.length === 1 && l.rooms[0].code === pc && l.rooms[0].n === 1 && l.rooms[0].m === 'demo',
		'list: after "pub" the room is listed with 1 of 6 seats');
	check(Object.keys(l.rooms[0]).sort().join(',') === 'code,m,n', 'list: only the code, seat count and demo/full (nothing identifying)');
	check((await list(12)).rooms.length === 0, 'list: another game protocol sees none');
	check((await list(13, 9)).code === 'version', 'list: a wrong signalling version is refused');
	const pj = await client(`/join/${pc}?v=1&g=13`, PBASE); await next(pj); await next(ph);
	await sleep(100);
	check((await list(13)).rooms[0]?.n === 2, 'list: a joiner raises the seat count');
	send(ph, { t: 'pub', on: true, open: false, m: 'demo' });     // the heist started
	await sleep(100);
	check((await list(13)).rooms.length === 0, 'list: a room mid-heist is not listed');
	send(ph, { t: 'pub', on: true, open: true, m: 'full' });
	await sleep(100);
	check((await list(13)).rooms[0]?.m === 'full', 'list: back in the lobby: listed again (a full-game host)');
	const pk = await client(`/join/${pc}?v=1&g=13`, PBASE); await next(pk); await next(ph);
	const pl = await client(`/join/${pc}?v=1&g=13`, PBASE); await next(pl); await next(ph);
	for (let i = 0; i < 2; i++) { const px = await client(`/join/${pc}?v=1&g=13`, PBASE); await next(px); await next(ph); }
	await sleep(100);
	check((await list(13)).rooms.length === 0, 'list: a full room (6 of 6) is not listed');
	pl.ws.close(); await next(ph);
	await sleep(100);
	check((await list(13)).rooms[0]?.n === 5, 'list: a seat frees up: listed again with 5');
	send(pj, { t: 'pub', on: true, open: true });
	check((await next(pj))?.code === 'bad_msg', 'pub: only the host may make the room public');
	send(ph, { t: 'pub', on: false });
	await sleep(100);
	check((await list(13)).rooms.length === 0, 'list: Public off: gone from the list');
	send(ph, { t: 'pub', on: true, open: true });
	await sleep(100);
	ph.ws.close();
	await sleep(150);
	check((await list(13)).rooms.length === 0, 'list: the host leaving takes the room off the list');
	// the Directory alone: expiry, cap, random order, filtering
	const { Directory } = await import('./protocol.mjs');
	const dd = new Directory(null, { ttlMs: 1000, max: 3, list: 2 });
	check(dd.put({ code: 'K7Q4MX', g: 13, n: 1, open: true }, 0) && dd.put({ code: 'AAAAAA', g: 13, n: 3, open: true }, 0), 'directory: put');
	check(!dd.put({ code: 'bad!', g: 13, n: 1, open: true }, 0) && !dd.put({ code: 'K7Q4M', g: 13, n: 1, open: true }, 0), 'directory: malformed codes refused');
	dd.put({ code: 'BBBBBB', g: 13, n: 2, open: true }, 0);
	check(!dd.put({ code: 'CCCCCC', g: 13, n: 1, open: true }, 0), 'directory: capped');
	check(dd.list(13, 10).length === 2, 'directory: a list returns at most L.list rooms');
	check(dd.list(13, 1500).length === 0, 'directory: entries not refreshed expire');
	dd.put({ code: 'DDDDDD', g: 13, n: 6, open: true }, 2000);
	check(dd.list(13, 2000).length === 0, 'directory: a full room is never listed');
} catch (e) {
	fails++; console.log('  FAIL public rooms exception', e);
} finally {
	psrv.kill();
}

// ---------------------------------------------------------------- the Cloudflare worker's Room (mock DO)
console.log('Cloudflare worker Room (mock Durable Object)');
try {
	globalThis.WebSocketPair = class { constructor() { const a = mockWs(), b = mockWs(); this[0] = a; this[1] = b; } };
	globalThis.WebSocketRequestResponsePair = class { constructor(a, b) { this.a = a; this.b = b; } };
	const origResponse = globalThis.Response;
	globalThis.Response = class { constructor(body, init = {}) { this.body = body; this.status = init.status || 200; this.ok = this.status < 300; this.webSocket = init.webSocket; } };
	function mockWs() { return { att: null, out: [], closed: null, accept() {}, send(s) { this.out.push(typeof s === 'string' ? JSON.parse(s) : { bin: new Uint8Array(s) }); }, close(c) { this.closed = c; },
		serializeAttachment(m) { this.att = m; }, deserializeAttachment() { return this.att; } }; }
	const { Room } = await import('./worker.js');
	const LIMITS_RELAY_BURST = (await import('./protocol.mjs')).LIMITS.relayBurst;
	let socks = [];
	let alarm = 0;
	const ctx = { getWebSockets: () => socks.filter((s) => s.closed === null), acceptWebSocket: (ws) => socks.push(ws),
		setWebSocketAutoResponse() {}, storage: { setAlarm: async (t) => { alarm = t; } } };
	let quotaCalls = 0, quotaOk = true;
	const env = { ROOM_TTL_SECONDS: '60', QUOTA: { idFromName: () => 'q', get: () => ({ fetch: async () => { quotaCalls++; return { ok: true, json: async () => ({ ok: quotaOk }) }; } }) } };
	const room = new Room(ctx, env);
	await room.fetch({ url: 'https://room/host?code=K7Q4MX&v=1&g=2' });
	const hs = socks[0];
	check(hs.out[0]?.t === 'hosted' && hs.out[0].code === 'K7Q4MX' && alarm > Date.now(), 'worker: host gets the code, expiry alarm set');
	const taken = await room.fetch({ url: 'https://room/host?code=K7Q4MX&v=1&g=2' });
	check(taken.status === 409, 'worker: a taken code answers 409 (the router rolls another)');
	await room.fetch({ url: 'https://room/join?code=K7Q4MX&v=1&g=2' });
	const js = socks[1];
	check(js.out[0]?.t === 'joined' && js.out[0].id === 2 && hs.out[1]?.t === 'peer', 'worker: join + host told');
	await room.webSocketMessage(js, JSON.stringify({ t: 'sig', to: 1, d: { k: 'answer' } }));
	check(hs.out[2]?.t === 'sig' && hs.out[2].from === 2, 'worker: relay');
	// relay through a hibernated object: a fresh Room rebuilds everything from the attachments
	await room.webSocketMessage(js, JSON.stringify({ t: 'relay' }));
	const woke = new Room(ctx, env);
	await woke.webSocketMessage(hs, JSON.stringify({ t: 'relay', to: 2 }));
	check(hs.out.at(-1)?.t === 'relay_on' && js.out.at(-1)?.t === 'relay_on' && quotaCalls === 1,
		'worker: relay opt-in survives hibernation (state in attachments), daily budget asked once');
	const again = new Room(ctx, env);
	await again.webSocketMessage(js, new Uint8Array([1, 1, 2, 42]).buffer);
	check(hs.out.at(-1)?.bin?.[1] === 2 && hs.out.at(-1).bin[3] === 42, 'worker: binary frame relayed after another wake-up');
	check(js.att.rtok < LIMITS_RELAY_BURST && hs.att.rb === 4, 'worker: relay bucket and room bytes live in the attachments');
	await room.webSocketMessage(js, 'x'.repeat(20000));
	check(js.closed === 4004, 'worker: oversized message closed');
	// the Quota object: the daily budget, refusing once spent, a new UTC day resets it
	const { Quota } = await import('./worker.js');
	const store = {};
	const qctx = { storage: { get: async (k) => store[k], put: async (k, v) => { store[k] = v; } }, blockConcurrencyWhile: async (f) => f() };
	const q = new Quota(qctx, { RELAY_DAY_FRAMES: '2000' });
	await sleep(0);
	const askq = async (f, start) => { const r = await q.fetch({ url: `https://quota/add?f=${f}&s=1&start=${start}` }); return JSON.parse(r.body).ok; };
	check(await askq(0, 1) === true && await askq(1000, 0) === true, 'worker Quota: under budget: ok');
	check(await askq(1200, 0) === true && await askq(0, 1) === false, 'worker Quota: past the budget, new relays refused (running ones go on up to +20 %)');
	check(await askq(1000, 0) === false && store.q.frames === 3200, 'worker Quota: past the hard cap even running relays stop; persisted');
	const q2 = new Quota(qctx, { RELAY_DAY_FRAMES: '2000' });
	await sleep(0);
	check(q2.q.s.frames === 3200, 'worker Quota: the count survives the object restarting');
	store.q.day = '2000-01-01';
	const q3 = new Quota(qctx, { RELAY_DAY_FRAMES: '2000' });
	await sleep(0);
	check(JSON.parse((await q3.fetch({ url: 'https://quota/add?f=0&s=0&start=1' })).body).ok === true, 'worker Quota: a new UTC day starts from zero');
	for (let i = 0; i < 6; i++) await room.fetch({ url: 'https://room/join?code=K7Q4MX&v=1&g=2' });
	check(socks[4].out[0]?.t === 'joined' && socks[6].out[0]?.t === 'joined' && socks[7].out[0]?.code === 'full', 'worker: room full after 6 seats');
	// public rooms: the room reports to the Directory object; GET /list reads it
	const { DirectoryDO } = await import('./worker.js');
	const dstore = {};
	const dobj = new DirectoryDO({ storage: { get: async (k) => dstore[k], put: async (k, v) => { dstore[k] = v; } }, blockConcurrencyWhile: async (f) => f() });
	await sleep(0);
	const dcalls = [];
	env.DIR = { idFromName: () => 'dir', get: () => ({ fetch: async (u, init) => { dcalls.push(u); return dobj.fetch({ url: u, text: async () => init?.body || '' }); } }) };
	const proom = new Room(ctx, env);
	await proom.webSocketMessage(hs, JSON.stringify({ t: 'pub', on: true, open: true, m: 'demo' }));
	await sleep(0);
	const dl0 = JSON.parse((await dobj.fetch({ url: 'https://dir/list?g=2' })).body);
	check(dcalls.length === 1 && dl0.rooms.length === 0, 'worker: a public room reports to the Directory object; full (6 of 6): not listed');
	await proom.webSocketClose(socks[4]);
	socks[4].closed = 1000;
	await sleep(0);
	const dl = JSON.parse((await dobj.fetch({ url: 'https://dir/list?g=2' })).body);
	check(dl.rooms.length === 1 && dl.rooms[0].code === 'K7Q4MX' && dl.rooms[0].n === 5 && dstore.d?.K7Q4MX,
		'worker: a seat frees up: listed with 5 of 6 (persisted in the object\'s storage)');
	await room.webSocketClose(hs);
	hs.closed = 1000;
	await sleep(0);
	check(socks[2].closed === 4008, 'worker: host leaving closes the joiners');
	check(JSON.parse((await dobj.fetch({ url: 'https://dir/list?g=2' })).body).rooms.length === 0, 'worker: the closed room leaves the list');
	globalThis.Response = origResponse;
} catch (e) {
	fails++; console.log('  FAIL worker exception', e);
}

console.log(fails ? `SIGNAL TESTS FAIL (${fails} failed, ${passes} passed)` : `SIGNAL TESTS PASS (${passes})`);
process.exit(fails ? 1 : 0);
