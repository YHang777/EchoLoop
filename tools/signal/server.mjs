// Take It Back signalling server, local / self-hosted runner (Node 18+, no packages: the
// WebSocket handshake and framing are done by hand). Same JSON protocol as worker.js; the
// room logic is shared (protocol.mjs). docs/WEB_ONLINE.md
//   node tools/signal/server.mjs [--port=8787] [--host=127.0.0.1] [--ttl=SECONDS]
//        [--relay-day=FRAMES] (daily relay budget, tests) [--stats] (print relay frame counts
//        per room when it closes: counts only, never codes, addresses or contents)
// Env (optional TURN): TURN_URLS + TURN_SECRET, or CF_TURN_KEY_ID + CF_TURN_API_TOKEN.
// Privacy: never logs IP addresses or messages. Per-IP counters live only in memory for a minute.
import { createServer } from 'node:http';
import { createHash } from 'node:crypto';
import { PROTO, LIMITS, FREE_DAY, DailyQuota, RoomCore, Directory, parsePath, parseList, randomCode, errorMsg, CLOSE, iceServers } from './protocol.mjs';

const arg = (k, d) => {
	const a = process.argv.find((x) => x.startsWith(`--${k}=`));
	return a ? a.slice(k.length + 3) : d;
};
const PORT = parseInt(arg('port', process.env.PORT || '8787'), 10);
const HOST = arg('host', '127.0.0.1');
const limits = { ...LIMITS };
if (arg('ttl')) limits.roomTtlMs = parseFloat(arg('ttl')) * 1000;
if (arg('relay-bytes')) limits.relayRoomBytesPerHour = parseInt(arg('relay-bytes'), 10);
const dayFrames = arg('relay-day') ? parseInt(arg('relay-day'), 10) : FREE_DAY.frames;
const quota = new DailyQuota({ ...FREE_DAY, frames: dayFrames, hardFrames: Math.round(dayFrames * 1.2) });
const STATS = process.argv.includes('--stats');
const PER_IP = { hosts: 10, joins: 30, sockets: 16 };   // per minute / concurrent
const MAX_ROOMS = 5000;

const rooms = new Map();       // code -> {core, socks: Map<sock, meta>}
const directory = new Directory();   // public rooms ("Find a crew"): codes and seat counts only
const ipCount = new Map();     // ip -> {hosts, joins, sockets, t}; never logged, reset every minute
setInterval(() => {
	const now = Date.now();
	for (const [code, r] of rooms) { r.core.sweep(); if (r.core.empty()) { printStats(r); rooms.delete(code); } }
	for (const [ip, c] of ipCount) if (now - c.t > 60000) { c.hosts = 0; c.joins = 0; c.t = now; if (c.sockets <= 0) ipCount.delete(ip); }
}, 1000).unref();

function makeRoom() {
	const socks = new Map();
	const st = { host: 0, joiners: 0, bytes: 0, out: 0, t0: 0, t1: 0, seats: 1, per: new Map() };
	const io = {
		list: () => [...socks].map(([ws, meta]) => ({ ws, meta })),
		setMeta: (ws, meta) => { if (meta) socks.set(ws, meta); else socks.delete(ws); },
		send: (ws, obj) => ws.sendText(JSON.stringify(obj)),
		sendBin: (ws, buf) => { st.out++; ws.sendBinary(buf); },
		close: (ws, code, reason) => ws.close(code, reason),
		now: () => Date.now(),
		quota: (frames, starting, secs) => quota.add(frames, secs, starting),
		dir: (e) => directory.put(e),
	};
	return { core: new RoomCore(io, limits), socks, st };
}

// --stats: relayed frames per room (what Cloudflare would bill as incoming messages)
function countFrame(room, ws, len) {
	const m = room.socks.get(ws);
	if (!STATS || !m || !(m.role === 'host' ? (m.ra || []).length : m.ra)) return;
	const st = room.st, now = Date.now();
	if (!st.t0) st.t0 = now;
	st.t1 = now;
	if (m.role === 'host') st.host++; else st.joiners++;
	st.bytes += len;
	const sec = Math.floor(now / 1000);
	st.per.set(sec, (st.per.get(sec) || 0) + 1);
	st.seats = Math.max(st.seats, 1 + room.core.peers().filter((p) => p.meta.ra).length);
}
function printStats(room) {
	const st = room.st;
	if (!STATS || !st.t0) return;
	const secs = Math.max(0.001, (st.t1 - st.t0) / 1000), n = st.host + st.joiners;
	console.log(`RELAY STATS seats=${st.seats} secs=${secs.toFixed(1)} frames_in=${n} (host ${st.host}, joiners ${st.joiners}) ` +
		`in/s=${(n / secs).toFixed(1)} per_player/s=${(n / secs / st.seats).toFixed(1)} out=${st.out} KB_in=${(st.bytes / 1024).toFixed(0)} ` +
		`KB/s=${(st.bytes / 1024 / secs).toFixed(2)}`);
	// while playing (seconds with real lockstep traffic, not the lobby's pings)
	const busy = [...st.per.values()].filter((n) => n >= st.seats * 5);
	if (busy.length) {
		const f = busy.reduce((a, b) => a + b, 0) / busy.length;
		console.log(`RELAY STATS playing: ${busy.length} s, in/s=${f.toFixed(1)} per_player/s=${(f / st.seats).toFixed(1)} ` +
			`-> free-tier relay hours/day for such rooms: ${(FREE_DAY.frames / f / 3600).toFixed(1)}`);
	}
}

// ---------------------------------------------------------------- minimal WebSocket (RFC 6455)

class Sock {
	constructor(socket) {
		this.s = socket;
		this.buf = Buffer.alloc(0);
		this.frag = [];
		this.fragLen = 0;
		this.closed = false;
		this.onText = null;
		this.onBinary = null;
		this.onClose = null;
		socket.on('data', (d) => this._data(d));
		socket.on('close', () => this._gone());
		socket.on('error', () => this._gone());
		socket.setNoDelay(true);
	}
	_frame(op, payload) {
		const n = payload.length;
		const head = n < 126 ? Buffer.from([0x80 | op, n])
			: n < 65536 ? Buffer.from([0x80 | op, 126, n >> 8, n & 255])
				: Buffer.concat([Buffer.from([0x80 | op, 127]), (() => { const b = Buffer.alloc(8); b.writeBigUInt64BE(BigInt(n)); return b; })()]);
		return Buffer.concat([head, payload]);
	}
	sendText(t) { if (!this.closed) this.s.write(this._frame(1, Buffer.from(t, 'utf8'))); }
	sendBinary(u8) { if (!this.closed) this.s.write(this._frame(2, Buffer.from(u8.buffer, u8.byteOffset, u8.length))); }
	close(code = 1000, reason = '') {
		if (this.closed) return;
		const p = Buffer.alloc(2 + Buffer.byteLength(reason));
		p.writeUInt16BE(code); p.write(reason, 2);
		try { this.s.write(this._frame(8, p)); } catch {}
		this.closed = true;
		setTimeout(() => this.s.destroy(), 200).unref();
		this._gone();
	}
	_gone() {
		this.closed = true;
		const cb = this.onClose; this.onClose = null;
		if (cb) cb();
	}
	_data(d) {
		this.buf = Buffer.concat([this.buf, d]);
		while (!this.closed && this.buf.length >= 2) {
			const b0 = this.buf[0], b1 = this.buf[1];
			const fin = (b0 & 0x80) !== 0, op = b0 & 15, masked = (b1 & 0x80) !== 0;
			let len = b1 & 127, off = 2;
			if (len === 126) { if (this.buf.length < 4) return; len = this.buf.readUInt16BE(2); off = 4; }
			else if (len === 127) { if (this.buf.length < 10) return; const big = this.buf.readBigUInt64BE(2); len = big > 1n << 40n ? Infinity : Number(big); off = 10; }
			if (!masked) { this.close(1002, 'unmasked'); return; }
			if (len + this.fragLen > limits.maxMsg + 1024 && op !== 8 && op !== 9 && op !== 10) {
				this.onText?.(null, Infinity);     // too big: refused without buffering it
				return;
			}
			if (this.buf.length < off + 4 + len) return;
			const mask = this.buf.subarray(off, off + 4);
			const p = Buffer.from(this.buf.subarray(off + 4, off + 4 + len));
			for (let i = 0; i < p.length; i++) p[i] ^= mask[i & 3];
			this.buf = this.buf.subarray(off + 4 + len);
			if (op === 8) { this.close(1000); return; }
			if (op === 9) { this.s.write(this._frame(10, p)); continue; }
			if (op === 10) continue;
			if (op === 1 || op === 2 || op === 0) {
				if (op !== 0) this.fragOp = op;
				this.frag.push(p); this.fragLen += p.length;
				if (fin) {
					const all = Buffer.concat(this.frag); this.frag = []; this.fragLen = 0;
					if (this.fragOp === 2) this.onBinary?.(new Uint8Array(all.buffer, all.byteOffset, all.length));
					else this.onText?.(all.toString('utf8'), all.length);
				}
			}
		}
	}
}

// ---------------------------------------------------------------- HTTP + upgrade

const http = createServer((req, res) => {
	const l = parseList(req.url || '');
	if (l) {      // GET /list?v=1&g=<proto>: public rooms waiting for a crew
		const ip = req.socket.remoteAddress || '?';
		const c = ipCount.get(ip) || { hosts: 0, joins: 0, sockets: 0, t: Date.now() };
		ipCount.set(ip, c);
		const busy = ++c.joins > PER_IP.joins;
		res.writeHead(busy ? 429 : 200, { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*', 'Cache-Control': 'no-store' });
		res.end(JSON.stringify(busy ? errorMsg('busy') : l.v !== PROTO ? errorMsg('version') : { t: 'list', rooms: directory.list(l.g) }));
		return;
	}
	res.writeHead(200, { 'Content-Type': 'text/plain', 'Access-Control-Allow-Origin': '*' });
	res.end(`Take It Back signalling, protocol ${PROTO}\n`);
});

http.on('upgrade', async (req, socket) => {
	const key = req.headers['sec-websocket-key'];
	const p = parsePath(req.url);
	if (!key || !p || (req.headers.upgrade || '').toLowerCase() !== 'websocket') {
		socket.end('HTTP/1.1 400 Bad Request\r\n\r\n'); return;
	}
	const ip = req.socket.remoteAddress || '?';
	const c = ipCount.get(ip) || { hosts: 0, joins: 0, sockets: 0, t: Date.now() };
	ipCount.set(ip, c);
	const accept = createHash('sha1').update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
	socket.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n' +
		`Sec-WebSocket-Accept: ${accept}\r\n\r\n`);
	const ws = new Sock(socket);
	c.sockets++;
	let counted = true;
	const uncount = () => { if (counted) { counted = false; c.sockets--; } };
	const refuse = (code) => { ws.sendText(JSON.stringify(errorMsg(code))); ws.close(CLOSE[code], code); uncount(); };
	if (c.sockets > PER_IP.sockets) return refuse('busy');
	if (p.role === 'host' ? ++c.hosts > PER_IP.hosts : ++c.joins > PER_IP.joins) return refuse('busy');
	let room = null, code = p.code;
	if (p.role === 'host') {
		if (rooms.size >= MAX_ROOMS) return refuse('busy');
		for (let i = 0; i < 8 && (!code || rooms.has(code)); i++) code = randomCode();
		if (rooms.has(code)) return refuse('busy');
		room = makeRoom();
		rooms.set(code, room);
	} else {
		room = rooms.get(code);
		if (!room) {
			if (p.v !== PROTO) return refuse('version');
			return refuse('bad_code');
		}
	}
	const ice = await iceServers(process.env, Math.floor(limits.roomTtlMs / 1000));
	ws.onClose = () => {
		uncount(); room.core.close(ws);
		if (room.core.empty() && rooms.get(code) === room) { printStats(room); rooms.delete(code); }
	};
	ws.onText = (text, bytes) => room.core.message(ws, text, bytes);
	ws.onBinary = (buf) => { countFrame(room, ws, buf.length); room.core.binary(ws, buf); };
	if (ws.closed) { ws.onClose?.(); return; }
	if (!room.core.open(ws, p.role, code, p.v, p.g, ice)) {
		uncount();
		if (room.core.empty() && rooms.get(code) === room) rooms.delete(code);
	}
});

http.listen(PORT, HOST, () => console.log(`Take It Back signalling (protocol ${PROTO}) on ws://${HOST}:${PORT}  room ttl ${limits.roomTtlMs / 1000}s`));
