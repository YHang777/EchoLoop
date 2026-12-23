// Echo Loop WebRTC signalling: the room logic shared by the local Node server (server.mjs)
// and the Cloudflare Worker (worker.js). docs/WEB_ONLINE.md has the protocol.
//
// The server only finds rooms and relays the WebRTC handshake (SDP offer / answer and ICE
// candidates) between the host and each joiner: a star, the host is peer 1, joiners 2, 3,
// 4, ... No game traffic goes through it. It never logs IP addresses or message contents.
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
};
// WebSocket close codes (the JSON error message is sent first, with the same name)
export const CLOSE = { bad_code: 4001, full: 4002, version: 4003, too_big: 4004, rate: 4005,
	expired: 4006, bad_msg: 4007, host_left: 4008, busy: 4009 };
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

// ---------------------------------------------------------------- the room

// io: { list(): [{ws, meta}], setMeta(ws, meta), send(ws, obj), close(ws, code, reason), now() }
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
		return true;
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
		if (d.t !== 'sig' || !Number.isInteger(d.to) || !d.d || typeof d.d !== 'object' || Array.isArray(d.d)) {
			this.fail(ws, 'bad_msg'); return;
		}
		// star: joiners talk only to the host; the host only to its joiners
		const target = m.role === 'peer' ? (d.to === 1 ? this.host() : null)
			: this.peers().find((p) => p.meta.id === d.to) || null;
		if (!target) return;           // already gone: nothing to relay to (not an error)
		this.io.send(target.ws, { t: 'sig', from: m.id, d: d.d });
	}

	// A socket closed (or errored).
	close(ws) {
		const me = this.io.list().find((s) => s.ws === ws);
		if (!me || !me.meta) return;
		const role = me.meta.role;
		const id = me.meta.id;
		this.io.setMeta(ws, null);
		if (role === 'host') {
			for (const p of this.peers()) { this.fail(p.ws, 'host_left'); this.io.setMeta(p.ws, null); }
		} else {
			const h = this.host();
			if (h) this.io.send(h.ws, { t: 'peer_left', id });
		}
	}

	// Closes the room when its time is up. Returns the expiry time (0 = no room).
	sweep() {
		const h = this.host();
		if (!h) return 0;
		if (this.io.now() < h.meta.exp) return h.meta.exp;
		for (const s of this.io.list()) { if (s.meta) { this.fail(s.ws, 'expired'); this.io.setMeta(s.ws, null); } }
		return 0;
	}

	empty() { return !this.io.list().some((s) => s.meta); }
}
