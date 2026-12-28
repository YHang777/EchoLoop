// Echo Loop WebRTC signalling: the room logic shared by the local Node server (server.mjs)
// and the Cloudflare Worker (worker.js). docs/WEB_ONLINE.md has the protocol.
//
// The server finds rooms and relays the WebRTC handshake (SDP offer / answer and ICE
// candidates) between the host and each joiner: a star, the host is peer 1, joiners 2, 3,
// 4, ... When a direct WebRTC link can't be made (CGNAT on both ends), the pair can opt in
// to the RELAY: game data as binary WebSocket frames through this same socket (still a star,
// with its own limits and a daily free-tier budget). It never logs IP addresses or contents.
//
// RoomCore keeps no state of its own: everything lives in the per-socket metadata the
// transport stores (io.list / io.setMeta), so a Cloudflare Durable Object can hibernate
// between messages and rebuild the room from its sockets' attachments.

export const PROTO = 1;                 // signalling protocol version (the URL's ?v=)
export const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';   // = scripts/room_code.gd
export const CODE_LEN = 6;
export const LIMITS = {
	seats: 4,                           // host + 3 joiners (= Net.MAX_SEATS)
	maxMsg: 16 * 1024,                  // bytes per message (an SDP is 2-6 KB)
	roomTtlMs: 6 * 3600 * 1000,         // a room lives at most this long
	burst: 80,                          // messages per socket: bucket size...
	refillPerSec: 20,                   // ...and refill rate (ICE gathering sends a burst)
	idPool: 1 << 30,                    // joiner ids grow 2, 3, 4, ... and are never reused
	// relay (binary game frames, only after both sides opted in)
	relayMax: 2048,                     // bytes of payload per frame (the game batches and splits)
	relayBurst: 240,                    // frames per socket: bucket size... (a 50 KB snapshot = 25)
	relayPerSec: 100,                   // ...and refill (the game sends ~20/s: one batch per 50 ms)
	relayRoomBytesPerHour: 64 * 1024 * 1024,   // per room (a 4-player session: ~15-30 MB/h)
	relayMaxId: 255,                    // peer ids fit in the frame's one byte
	quotaEvery: 1000,                   // report relayed frames to the daily budget every N frames
};
// Binary relay frame: [type][peer][...]. type 1 = one packet [ch][payload], 2 = a batch of
// [ch][len lo][len hi][payload]..., 3 = a part of a big packet [ch][last 0/1][chunk].
// The sender writes the destination peer (host: a joiner id, or 0 = every relayed joiner;
// joiner: 1); the server rewrites it to the source peer. ch = channel << 2 | transfer mode.
export const FRAME_TYPES = [1, 2, 3];
// WebSocket close codes (the JSON error message is sent first, with the same name)
export const CLOSE = { bad_code: 4001, full: 4002, version: 4003, too_big: 4004, rate: 4005,
	expired: 4006, bad_msg: 4007, host_left: 4008, busy: 4009, kicked: 4010 };
const TEXT = {
	bad_code: 'No room with that code. Check the code, or ask the host for a new one.',
	full: 'That room is full (4 players).',
	version: 'That room runs a different version of Echo Loop. Both players need the same version.',
	too_big: 'Message too large.',
	rate: 'Too many messages.',
	expired: 'The room expired. The host can open a new one.',
	bad_msg: 'Malformed message.',
	host_left: 'The host closed the room.',
	busy: 'Too many rooms are being opened from this connection. Try again in a minute.',
	kicked: 'The host removed you from the room.',
	relay_busy: 'Relay is busy today, try again later or play on the same network.',
	relay_budget: 'This room used up its relay time for this hour. Try again later or play on the same network.',
	relay_id: 'The relay is not available for this seat. Rejoin the room.',
};

export function normalizeCode(raw) {
	const alike = { O: '0', I: '1', L: '1', U: 'V' };
	let out = '';
	for (const ch of String(raw || '').toUpperCase()) {
		if (ALPHABET.includes(ch)) out += ch;
		else if (alike[ch]) out += alike[ch];
		if (out.length >= CODE_LEN) break;
	}
	return out;
}

export function randomCode() {
	const b = new Uint8Array(CODE_LEN);
	crypto.getRandomValues(b);
	let s = '';
	for (const x of b) s += ALPHABET[x & 31];
	return s;
}

export function errorMsg(code) {
	return { t: 'error', code, msg: TEXT[code] || code };
}

// Parses "/host?v=1&g=2" or "/join/K7Q4MX?v=1&g=2" -> {role, code, v, g} or null.
export function parsePath(url) {
	let u;
	try { u = new URL(url, 'http://x'); } catch { return null; }
	const v = parseInt(u.searchParams.get('v') || '0', 10);
	const g = parseInt(u.searchParams.get('g') || '0', 10);
	if (u.pathname === '/host') return { role: 'host', code: '', v, g };
	const m = u.pathname.match(/^\/join\/([^/]{1,16})$/);
	if (m) return { role: 'peer', code: normalizeCode(decodeURIComponent(m[1])), v, g };
	return null;
}

// ---------------------------------------------------------------- ICE servers

const STUN = [{ urls: ['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478'] }];

function b64(buf) {
	let s = '';
	for (const x of new Uint8Array(buf)) s += String.fromCharCode(x);
	return btoa(s);
}

// STUN always; TURN only when configured on the server (never in the game):
//  - TURN_URLS + TURN_SECRET: any TURN server with the "TURN REST API" shared secret (coturn
//    use-auth-secret): short-lived username "expiry:echo", password base64(HMAC-SHA1).
//  - CF_TURN_KEY_ID + CF_TURN_API_TOKEN: Cloudflare Realtime TURN, credentials generated per room.
export async function iceServers(env, ttlSec = 6 * 3600) {
	const list = STUN.map((s) => ({ ...s }));
	try {
		if (env.CF_TURN_KEY_ID && env.CF_TURN_API_TOKEN) {
			const r = await fetch(`https://rtc.live.cloudflare.com/v1/turn/keys/${env.CF_TURN_KEY_ID}/credentials/generate-ice-servers`, {
				method: 'POST', body: JSON.stringify({ ttl: ttlSec }),
				headers: { Authorization: `Bearer ${env.CF_TURN_API_TOKEN}`, 'Content-Type': 'application/json' },
			});
			if (r.ok) {
				const d = await r.json();
				const got = Array.isArray(d.iceServers) ? d.iceServers : [d.iceServers];
				for (const s of got) if (s && s.urls && s.username) list.push(s);
			}
		} else if (env.TURN_URLS && env.TURN_SECRET) {
			const user = `${Math.floor(Date.now() / 1000) + ttlSec}:echo`;
			const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(env.TURN_SECRET),
				{ name: 'HMAC', hash: 'SHA-1' }, false, ['sign']);
			const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(user));
			list.push({ urls: String(env.TURN_URLS).split(',').map((s) => s.trim()).filter(Boolean), username: user, credential: b64(sig) });
		}
	} catch (e) {
		// TURN is optional: STUN still works for most home connections
	}
	return list;
}

// ---------------------------------------------------------------- the daily relay budget

// Cloudflare's free Workers plan has DAILY limits (reset 00:00 UTC) and, with no card on the
// account, going over them can't cost anything: requests simply start failing. The relay
// stays well inside them so signalling keeps working: Durable Object incoming WebSocket
// messages count 20:1 as requests (100,000 requests / day = 2,000,000 messages), outgoing
// ones are free; a relayed room never hibernates, so it also uses duration (13,000 GB-s /
// day at 128 MB = 104,000 object-seconds). Budget: 1.5 M relayed frames (75 % of the
// requests) and 80,000 relay-seconds a day; new relays stop there, running ones at `hard`.
export const FREE_DAY = { frames: 1500000, hardFrames: 1800000, secs: 80000, hardSecs: 95000 };

export class DailyQuota {
	constructor(limits = FREE_DAY, state = null) {
		this.L = limits;
		this.s = state && typeof state === 'object' ? { ...state } : { day: '', frames: 0, secs: 0 };
	}

	// Adds usage; returns true while relaying may go on (starting: a new relay asks).
	add(frames, secs, starting, now = Date.now()) {
		const day = new Date(now).toISOString().slice(0, 10);
		if (this.s.day !== day) this.s = { day, frames: 0, secs: 0 };
		this.s.frames += Math.max(0, Number(frames) || 0);
		this.s.secs += Math.max(0, Number(secs) || 0);
		if (starting) return this.s.frames < this.L.frames && this.s.secs < this.L.secs;
		return this.s.frames < this.L.hardFrames && this.s.secs < this.L.hardSecs;
	}
}

// ---------------------------------------------------------------- public rooms ("Find a crew")

// Quick play: a host may make its room PUBLIC; the room then reports {code, seats taken, game
// protocol, open?, demo/full} to one small directory, and GET /list?v=1&g=<proto> returns a
// random handful of public rooms that are waiting in their lobby with a free seat. Only codes
// and seat counts are listed: never names, addresses or anything else. A host refreshes its
// entry every 30 s while it waits; an entry not refreshed for ttlMs drops out by itself.
export const DIR = { ttlMs: 75 * 1000, max: 400, list: 12 };

export class Directory {
	constructor(state = null, limits = DIR) {
		this.L = limits;
		this.rooms = state && typeof state === 'object' ? { ...state } : {};
	}

	// e: {code, g, n, open, m}. open false (or a full room) removes the entry. True = stored / removed.
	put(e, now = Date.now()) {
		if (!e || typeof e.code !== 'string' || e.code.length !== CODE_LEN || normalizeCode(e.code) !== e.code) return false;
		const n = Math.max(1, Math.min(LIMITS.seats, Number(e.n) | 0));
		if (!e.open || n >= LIMITS.seats) { delete this.rooms[e.code]; return true; }
		this.prune(now);
		if (!this.rooms[e.code] && Object.keys(this.rooms).length >= this.L.max) return false;
		this.rooms[e.code] = { g: Number(e.g) | 0, n, m: e.m === 'full' ? 'full' : 'demo', t: now };
		return true;
	}

	prune(now = Date.now()) {
		for (const [k, r] of Object.entries(this.rooms)) if (!r || now - r.t > this.L.ttlMs) delete this.rooms[k];
	}

	// Up to L.list waiting rooms of game protocol g, in random order: [{code, n, m}].
	list(g, now = Date.now(), rnd = Math.random) {
		this.prune(now);
		const out = Object.entries(this.rooms).filter(([, r]) => r.g === (Number(g) | 0) && r.n < LIMITS.seats)
			.map(([code, r]) => ({ code, n: r.n, m: r.m }));
		for (let i = out.length - 1; i > 0; i--) { const j = Math.floor(rnd() * (i + 1)); [out[i], out[j]] = [out[j], out[i]]; }
		return out.slice(0, this.L.list);
	}
}

// "/list?v=1&g=13" -> {v, g} or null.
export function parseList(url) {
	let u;
	try { u = new URL(url, 'http://x'); } catch { return null; }
	if (u.pathname !== '/list') return null;
	return { v: parseInt(u.searchParams.get('v') || '0', 10), g: parseInt(u.searchParams.get('g') || '0', 10) };
}

// ---------------------------------------------------------------- the room

// io: { list(): [{ws, meta}], setMeta(ws, meta), send(ws, obj), sendBin(ws, Uint8Array),
//       close(ws, code, reason), now(), quota(frames, starting, secs) -> bool | Promise<bool>,
//       dir(entry) (optional: the public-room directory, Directory.put's entry) }
// quota(): the runner's daily relay budget (account-wide on Cloudflare): `frames` relayed
// frames are added; false = the budget is spent (new relays are refused, running ones end).
export class RoomCore {
	constructor(io, limits = LIMITS) {
		this.io = io;
		this.L = limits;
	}

	host() { return this.io.list().find((s) => s.meta && s.meta.role === 'host') || null; }
	peers() { return this.io.list().filter((s) => s.meta && s.meta.role === 'peer'); }

	fail(ws, code) {
		try { this.io.send(ws, errorMsg(code)); } catch {}
		try { this.io.close(ws, CLOSE[code] || 4000, code); } catch {}
	}

	// A socket arrived with ?v=&g= already parsed. Returns false when it was refused.
	open(ws, role, code, v, g, ice) {
		if (v !== PROTO) { this.fail(ws, 'version'); return false; }
		const now = this.io.now();
		const h = this.host();
		if (role === 'host') {
			if (h) { this.fail(ws, 'busy'); return false; }
			this.io.setMeta(ws, { role: 'host', id: 1, code, g, exp: now + this.L.roomTtlMs, next: 2, tok: this.L.burst, tt: now });
			this.io.send(ws, { t: 'hosted', code, id: 1, ice, ttl: Math.floor(this.L.roomTtlMs / 1000) });
			return true;
		}
		if (!h || now >= h.meta.exp) { this.fail(ws, h ? 'expired' : 'bad_code'); return false; }
		if (h.meta.g !== g) { this.fail(ws, 'version'); return false; }
		if (this.peers().length >= this.L.seats - 1) { this.fail(ws, 'full'); return false; }
		const id = h.meta.next;
		this.io.setMeta(h.ws, { ...h.meta, next: id + 1 >= this.L.idPool ? 2 : id + 1 });
		this.io.setMeta(ws, { role: 'peer', id, tok: this.L.burst, tt: now });
		this.io.send(ws, { t: 'joined', code: h.meta.code, id, ice });
		this.io.send(h.ws, { t: 'peer', id });
		this.report();
		return true;
	}

	// Public rooms: tells the directory how this room stands (seats, waiting or not).
	report(gone = false) {
		const h = this.host();
		if (!this.io.dir || !h || (!h.meta.pub && !gone && !h.meta.wasPub)) return;
		const n = 1 + this.peers().length;
		const open = !gone && !!(h.meta.pub && h.meta.po) && n < this.L.seats;
		try { Promise.resolve(this.io.dir({ code: h.meta.code, g: h.meta.g, n, open, m: h.meta.pm })).catch(() => {}); } catch {}
	}

	// A text message from a socket (size already known: `bytes`).
	message(ws, text, bytes) {
		const me = this.io.list().find((s) => s.ws === ws);
		if (!me || !me.meta) return;
		if (bytes > this.L.maxMsg) { this.fail(ws, 'too_big'); return; }
		const now = this.io.now();
		const m = { ...me.meta };
		m.tok = Math.min(this.L.burst, m.tok + (now - m.tt) * this.L.refillPerSec / 1000);
		m.tt = now;
		if (m.tok < 1) { this.fail(ws, 'rate'); return; }
		m.tok -= 1;
		this.io.setMeta(ws, m);
		let d;
		try { d = JSON.parse(text); } catch { this.fail(ws, 'bad_msg'); return; }
		if (!d || typeof d !== 'object' || typeof d.t !== 'string') { this.fail(ws, 'bad_msg'); return; }
		if (d.t === 'ping') { this.io.send(ws, { t: 'pong' }); return; }
		if (d.t === 'relay') return this.relayOptIn(ws, m, d);
		if (d.t === 'pub') {           // host: {"t":"pub","on":bool,"open":bool,"m":"demo"|"full"} (Find a crew)
			if (m.role !== 'host' || typeof d.on !== 'boolean') { this.fail(ws, 'bad_msg'); return; }
			this.io.setMeta(ws, { ...m, pub: d.on ? 1 : 0, po: d.open === false ? 0 : 1, pm: d.m === 'full' ? 'full' : 'demo',
				wasPub: m.wasPub || (d.on ? 1 : 0) });
			this.report();
			return;
		}
		if (d.t === 'drop') {          // host: remove a joiner (Net kicked it): closes its socket
			if (m.role !== 'host' || !Number.isInteger(d.to)) { this.fail(ws, 'bad_msg'); return; }
			const p = this.peers().find((x) => x.meta.id === d.to);
			if (p) this.fail(p.ws, 'kicked');
			return;
		}
		if (d.t !== 'sig' || !Number.isInteger(d.to) || !d.d || typeof d.d !== 'object' || Array.isArray(d.d)) {
			this.fail(ws, 'bad_msg'); return;
		}
		// star: joiners talk only to the host; the host only to its joiners
		const target = m.role === 'peer' ? (d.to === 1 ? this.host() : null)
			: this.peers().find((p) => p.meta.id === d.to) || null;
		if (!target) return;           // already gone: nothing to relay to (not an error)
		this.io.send(target.ws, { t: 'sig', from: m.id, d: d.d });
	}

	// ------------------------------------------------------------ relay

	// {"t":"relay"} (joiner: to the host) / {"t":"relay","to":id} (host): this side gives up on
	// a direct link and wants the relay. When both sides have asked, the pair is switched on
	// (or refused: daily budget, room budget) and both get relay_on / relay_off.
	relayOptIn(ws, m, d) {
		const h = this.host();
		if (!h) return;
		let peer;
		if (m.role === 'peer') {
			peer = this.peers().find((p) => p.ws === ws);
			if (!peer || peer.meta.rl) return;
			this.io.setMeta(ws, { ...peer.meta, rl: 1 });
			peer = { ws, meta: { ...peer.meta, rl: 1 } };
		} else {
			if (!Number.isInteger(d.to)) { this.fail(ws, 'bad_msg'); return; }
			peer = this.peers().find((p) => p.meta.id === d.to);
			if (!peer) return;
			const rl = h.meta.rl || [];
			if (rl.includes(peer.meta.id)) return;
			this.io.setMeta(h.ws, { ...h.meta, rl: [...rl, peer.meta.id] });
		}
		const hm = this.host().meta;
		const hostIn = (hm.rl || []).includes(peer.meta.id);
		if (!(peer.meta.rl && hostIn)) {           // the other side hasn't asked yet: tell it
			if (m.role === 'peer') this.io.send(h.ws, { t: 'relay', from: peer.meta.id });
			else this.io.send(peer.ws, { t: 'relay', from: 1 });
			return;
		}
		return this.relayStart(peer);
	}

	async relayStart(peer) {
		const id = peer.meta.id;
		let why = '';
		if (id > this.L.relayMaxId) why = 'relay_id';
		else if (this.budgetLeft() <= 0) why = 'relay_budget';
		else {
			let ok = false;
			try { ok = await this.io.quota(0, true, 0); } catch { ok = false; }
			if (!ok) why = 'relay_busy';
		}
		const h = this.host();
		const p = this.peers().find((x) => x.meta.id === id);
		if (!h || !p) return;
		if (why) { this.relayOff([id], why); return; }
		this.io.setMeta(p.ws, { ...p.meta, ra: 1, rtok: this.L.relayBurst, rtt: this.io.now() });
		const hm = h.meta;
		const ra = (hm.ra || []).filter((x) => x !== id);
		const now = this.io.now();
		this.io.setMeta(h.ws, { ...hm, ra: [...ra, id], rtok: hm.rtok ?? this.L.relayBurst, rtt: hm.rtt ?? now,
			rw: hm.rw ?? now, rb: hm.rb ?? 0, rn: hm.rn ?? 0, rq: (hm.ra || []).length ? (hm.rq ?? now) : now });
		this.io.send(h.ws, { t: 'relay_on', id });
		this.io.send(p.ws, { t: 'relay_on', id: 1 });
	}

	// Ends the relay for these joiners (both sides told why); the sockets stay open.
	relayOff(ids, why) {
		const h = this.host();
		const msg = { ...errorMsg(why), t: 'relay_off' };
		for (const id of ids) {
			const p = this.peers().find((x) => x.meta.id === id);
			if (p) {
				const pm = { ...p.meta }; delete pm.ra; delete pm.rl;
				this.io.setMeta(p.ws, pm);
				this.io.send(p.ws, { ...msg, id: 1 });
			}
			if (h) {
				const hm = this.host().meta;
				this.io.setMeta(h.ws, { ...hm, ra: (hm.ra || []).filter((x) => x !== id), rl: (hm.rl || []).filter((x) => x !== id) });
				this.io.send(h.ws, { ...msg, id });
			}
		}
	}

	budgetLeft() {
		const h = this.host();
		if (!h) return 0;
		const now = this.io.now();
		const hm = h.meta;
		if (hm.rw === undefined || now - hm.rw >= 3600 * 1000) return this.L.relayRoomBytesPerHour;
		return this.L.relayRoomBytesPerHour - (hm.rb || 0);
	}

	// A binary frame (Uint8Array) from a socket: game data for the other end of a relayed pair.
	binary(ws, buf) {
		const me = this.io.list().find((s) => s.ws === ws);
		if (!me || !me.meta) return;
		const len = buf ? buf.length : 0;
		if (len > this.L.relayMax + 4) { this.fail(ws, 'too_big'); return; }
		const m = { ...me.meta };
		const now = this.io.now();
		const host = m.role === 'host';
		const active = host ? (m.ra || []).length > 0 : !!m.ra;
		if (!active) return;                 // not (or no longer) relayed: dropped, not an error
		if (len < 3 || !FRAME_TYPES.includes(buf[0])) { this.fail(ws, 'bad_msg'); return; }
		m.rtok = Math.min(this.L.relayBurst, (m.rtok ?? this.L.relayBurst) + (now - (m.rtt ?? now)) * this.L.relayPerSec / 1000);
		m.rtt = now;
		if (m.rtok < 1) { this.fail(ws, 'rate'); return; }
		m.rtok -= 1;
		this.io.setMeta(ws, m);
		// the destination: a joiner only ever reaches the host; the host only its relayed joiners
		const to = buf[1];
		let targets;
		const h = host ? { ws, meta: m } : this.host();
		if (!h) return;
		if (host) {
			const ids = to === 0 ? (m.ra || []) : (m.ra || []).includes(to) ? [to] : [];
			targets = this.peers().filter((p) => ids.includes(p.meta.id) && p.meta.ra);
		} else {
			targets = to === 1 && (h.meta.ra || []).includes(m.id) ? [h] : [];
		}
		if (!targets.length) return;
		// the room's hourly byte budget and the daily frame count (the host's metadata)
		const hm = { ...h.meta };
		if (hm.rw === undefined || now - hm.rw >= 3600 * 1000) { hm.rw = now; hm.rb = 0; }
		hm.rb = (hm.rb || 0) + len;
		hm.rn = (hm.rn || 0) + 1;
		const report = hm.rn >= this.L.quotaEvery;
		let secs = 0;
		if (report) { hm.rn = 0; secs = Math.min(3600, Math.max(0, (now - (hm.rq ?? now)) / 1000)); hm.rq = now; }
		this.io.setMeta(h.ws, hm);
		if (hm.rb > this.L.relayRoomBytesPerHour) { this.relayOff([...(hm.ra || [])], 'relay_budget'); return; }
		const out = new Uint8Array(buf);     // a copy: the source peer replaces the destination
		out[1] = m.id;
		for (const t of targets) this.io.sendBin(t.ws, out);
		if (report) {
			Promise.resolve(this.io.quota(this.L.quotaEvery, false, secs)).then((ok) => {
				if (!ok) { const hh = this.host(); if (hh) this.relayOff([...(hh.meta.ra || [])], 'relay_busy'); }
			}, () => {});
		}
	}

	// A socket closed (or errored).
	close(ws) {
		const me = this.io.list().find((s) => s.ws === ws);
		if (!me || !me.meta) return;
		const role = me.meta.role;
		const id = me.meta.id;
		if (role === 'host') {
			this.report(true);         // (a public room leaves the list with its host)
			this.io.setMeta(ws, null);
			for (const p of this.peers()) { this.fail(p.ws, 'host_left'); this.io.setMeta(p.ws, null); }
		} else {
			this.io.setMeta(ws, null);
			this.report();
			const h = this.host();
			if (h) {
				if ((h.meta.ra || []).includes(id) || (h.meta.rl || []).includes(id)) {
					this.io.setMeta(h.ws, { ...h.meta, ra: (h.meta.ra || []).filter((x) => x !== id), rl: (h.meta.rl || []).filter((x) => x !== id) });
				}
				this.io.send(h.ws, { t: 'peer_left', id });
			}
		}
	}

	// Closes the room when its time is up. Returns the expiry time (0 = no room).
	sweep() {
		const h = this.host();
		if (!h) return 0;
		if (this.io.now() < h.meta.exp) return h.meta.exp;
		this.report(true);
		for (const s of this.io.list()) { if (s.meta) { this.fail(s.ws, 'expired'); this.io.setMeta(s.ws, null); } }
		return 0;
	}

	empty() { return !this.io.list().some((s) => s.meta); }
}
