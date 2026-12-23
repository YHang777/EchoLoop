// Signalling protocol tests (Node 22+, no packages): starts server.mjs on a free port and
// checks host / join / relay, bad code, room full, version mismatch, oversized message,
// rate limit, host leaving and room expiry; then runs the Cloudflare worker's Room class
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
function client(path) {
	return new Promise((res) => {
		const ws = new WebSocket(BASE + path);
		const c = { ws, q: [], waiters: [], closed: null };
		ws.onmessage = (m) => { const d = JSON.parse(m.data); const w = c.waiters.shift(); if (w) w(d); else c.q.push(d); };
		ws.onclose = (e) => { c.closed = e.code; for (const w of c.waiters.splice(0)) w(null); };
		ws.onopen = () => res(c);
		ws.onerror = () => {};
	});
}
function next(c, ms = 3000) {
	if (c.q.length) return Promise.resolve(c.q.shift());
	return new Promise((res) => {
		const t = setTimeout(() => res(null), ms);
		c.waiters.push((d) => { clearTimeout(t); res(d); });
	});
}
const send = (c, o) => c.ws.send(typeof o === 'string' ? o : JSON.stringify(o));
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
	// room full: host + 3
	const j3 = await client(`/join/${code}?v=1&g=2`); await next(j3); await next(h);
	const j4 = await client(`/join/${code}?v=1&g=2`);
	const full = await next(j4);
	check(full?.t === 'error' && full.code === 'full' && (await closedWith(j4)) === 4002, 'fifth player: room full (4 seats)');
	// a seat frees up when a joiner leaves; ids are never reused
	j3.ws.close();
	const left = await next(h);
	check(left?.t === 'peer_left' && left.id === 4, 'host is told when a joiner leaves');
	const j5 = await client(`/join/${code}?v=1&g=2`);
	const j5m = await next(j5);
	check(j5m?.t === 'joined' && j5m.id === 5, 'the freed seat takes a new peer id (5)');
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

// ---------------------------------------------------------------- the Cloudflare worker's Room (mock DO)
console.log('Cloudflare worker Room (mock Durable Object)');
try {
	globalThis.WebSocketPair = class { constructor() { const a = mockWs(), b = mockWs(); this[0] = a; this[1] = b; } };
	globalThis.WebSocketRequestResponsePair = class { constructor(a, b) { this.a = a; this.b = b; } };
	const origResponse = globalThis.Response;
	globalThis.Response = class { constructor(body, init = {}) { this.status = init.status || 200; this.webSocket = init.webSocket; } };
	function mockWs() { return { att: null, out: [], closed: null, accept() {}, send(s) { this.out.push(JSON.parse(s)); }, close(c) { this.closed = c; },
		serializeAttachment(m) { this.att = m; }, deserializeAttachment() { return this.att; } }; }
	const { Room } = await import('./worker.js');
	let socks = [];
	let alarm = 0;
	const ctx = { getWebSockets: () => socks.filter((s) => s.closed === null), acceptWebSocket: (ws) => socks.push(ws),
		setWebSocketAutoResponse() {}, storage: { setAlarm: async (t) => { alarm = t; } } };
	const room = new Room(ctx, { ROOM_TTL_SECONDS: '60' });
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
	await room.webSocketMessage(js, 'x'.repeat(20000));
	check(js.closed === 4004, 'worker: oversized message closed');
	for (let i = 0; i < 4; i++) await room.fetch({ url: 'https://room/join?code=K7Q4MX&v=1&g=2' });
	check(socks[4].out[0]?.t === 'joined' && socks[5].out[0]?.code === 'full', 'worker: room full after 4 seats');
	await room.webSocketClose(hs);
	hs.closed = 1000;
	check(socks[2].closed === 4008, 'worker: host leaving closes the joiners');
	globalThis.Response = origResponse;
} catch (e) {
	fails++; console.log('  FAIL worker exception', e);
}

console.log(fails ? `SIGNAL TESTS FAIL (${fails} failed, ${passes} passed)` : `SIGNAL TESTS PASS (${passes})`);
process.exit(fails ? 1 : 0);
