// Take It Back signalling server for Cloudflare Workers + Durable Objects (one object per room,
// WebSocket Hibernation: an idle room costs nothing while the crew plays over WebRTC).
// Same JSON protocol and room logic as the local runner (protocol.mjs, server.mjs), including
// the relay fallback (binary frames through the room's sockets) and its daily budget, kept by
// one small Quota object so the account never goes past the free plan (docs/WEB_ONLINE.md).
// Deploy: docs/WEB_ONLINE.md ("npx wrangler deploy" from tools/signal/). Not deployed by the build.
// Privacy: no logging of IPs or messages; the rate limiter keys on the IP but stores nothing.
import { PROTO, LIMITS, FREE_DAY, DailyQuota, RoomCore, Directory, parsePath, parseList, randomCode, errorMsg, CLOSE, iceServers } from './protocol.mjs';

const CORS = { 'Access-Control-Allow-Origin': '*' };

// A WebSocket that only says why it was refused, then closes (browsers can't read HTTP errors).
function refuse(code) {
	const pair = new WebSocketPair();
	pair[1].accept();
	pair[1].send(JSON.stringify(errorMsg(code)));
	pair[1].close(CLOSE[code], code);
	return new Response(null, { status: 101, webSocket: pair[0] });
}

async function limited(env, binding, ip) {
	const rl = env[binding];
	if (!rl || typeof rl.limit !== 'function') return false;
	try { return !(await rl.limit({ key: ip })).success; } catch { return false; }
}

export default {
	async fetch(req, env) {
		const url = new URL(req.url);
		if (req.headers.get('Upgrade') !== 'websocket') {
			const l = parseList(url.pathname + url.search);
			if (l) {       // GET /list?v=1&g=<proto>: public rooms waiting for a crew (one Directory object)
				const head = { ...CORS, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' };
				if (await limited(env, 'JOIN_LIMIT', req.headers.get('CF-Connecting-IP') || '')) return new Response(JSON.stringify(errorMsg('busy')), { status: 429, headers: head });
				if (l.v !== PROTO) return new Response(JSON.stringify(errorMsg('version')), { headers: head });
				if (!env.DIR) return new Response(JSON.stringify({ t: 'list', rooms: [] }), { headers: head });
				const r = await env.DIR.get(env.DIR.idFromName('dir')).fetch(`https://dir/list?g=${l.g}`);
				return new Response(await r.text(), { headers: head });
			}
			return new Response(`Take It Back signalling, protocol ${PROTO}\n`, { headers: CORS });
		}
		const p = parsePath(url.pathname + url.search);
		if (!p) return new Response('not found', { status: 404 });
		const ip = req.headers.get('CF-Connecting-IP') || '';
		if (await limited(env, p.role === 'host' ? 'HOST_LIMIT' : 'JOIN_LIMIT', ip)) return refuse('busy');
		if (p.v !== PROTO) return refuse('version');
		if (p.role === 'peer') {
			if (p.code.length !== 6) return refuse('bad_code');
			return env.ROOMS.get(env.ROOMS.idFromName(p.code)).fetch(new Request(`https://room/join?code=${p.code}&v=${p.v}&g=${p.g}`, req));
		}
		for (let i = 0; i < 6; i++) {
			const code = randomCode();
			const r = await env.ROOMS.get(env.ROOMS.idFromName(code)).fetch(new Request(`https://room/host?code=${code}&v=${p.v}&g=${p.g}`, req));
			if (r.status !== 409) return r;              // 409: that code is taken, roll again
		}
		return refuse('busy');
	},
};

export class Room {
	constructor(ctx, env) {
		this.ctx = ctx;
		this.env = env;
		const limits = { ...LIMITS };
		if (env.ROOM_TTL_SECONDS) limits.roomTtlMs = Number(env.ROOM_TTL_SECONDS) * 1000;
		this.core = new RoomCore({
			list: () => this.ctx.getWebSockets().map((ws) => ({ ws, meta: ws.deserializeAttachment() })),
			setMeta: (ws, meta) => ws.serializeAttachment(meta),
			send: (ws, obj) => { try { ws.send(JSON.stringify(obj)); } catch {} },
			sendBin: (ws, buf) => { try { ws.send(buf); } catch {} },
			quota: (frames, starting, secs) => this.quota(frames, starting, secs),
			dir: (e) => this.dirPut(e),
			close: (ws, code, reason) => { try { ws.close(code, reason); } catch {} },
			now: () => Date.now(),
		}, limits);
		this.limits = limits;
		// keep-alive pings are answered without waking the object
		this.ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('{"t":"ping"}', '{"t":"pong"}'));
	}

	async fetch(req) {
		const u = new URL(req.url);
		const role = u.pathname === '/host' ? 'host' : 'peer';
		if (role === 'host' && this.core.host()) return new Response('taken', { status: 409 });
		const pair = new WebSocketPair();
		this.ctx.acceptWebSocket(pair[1]);
		const ice = await iceServers(this.env, Math.floor(this.limits.roomTtlMs / 1000));
		const ok = this.core.open(pair[1], role, u.searchParams.get('code'), Number(u.searchParams.get('v')), Number(u.searchParams.get('g')), ice);
		if (ok && role === 'host') await this.ctx.storage.setAlarm(Date.now() + this.limits.roomTtlMs);
		return new Response(null, { status: 101, webSocket: pair[0] });
	}

	async webSocketMessage(ws, msg) {
		if (typeof msg !== 'string') { this.core.binary(ws, new Uint8Array(msg)); return; }
		await this.core.message(ws, msg, new TextEncoder().encode(msg).length);
	}

	// The account-wide daily relay budget (one Quota object). Fails closed: no answer = no relay.
	async quota(frames, starting, secs) {
		try {
			const q = this.env.QUOTA;
			if (!q) return false;
			const r = await q.get(q.idFromName('day')).fetch(`https://quota/add?f=${frames}&s=${secs.toFixed(1)}&start=${starting ? 1 : 0}`);
			return r.ok && (await r.json()).ok === true;
		} catch { return false; }
	}

	// Public rooms: this room's entry in the one Directory object (codes and seat counts only).
	async dirPut(e) {
		try {
			const d = this.env.DIR;
			if (d) await d.get(d.idFromName('dir')).fetch('https://dir/put', { method: 'POST', body: JSON.stringify(e) });
		} catch {}
	}

	async webSocketClose(ws) { this.core.close(ws); }
	async webSocketError(ws) { this.core.close(ws); }

	async alarm() {
		const next = this.core.sweep();
		if (next) await this.ctx.storage.setAlarm(next);
	}
}

// The daily relay budget for the whole account (FREE_DAY in protocol.mjs). Rooms report every
// 1000 relayed frames (one request) and ask before a relay starts. Optional overrides:
// RELAY_DAY_FRAMES / RELAY_DAY_SECONDS (lower them to be extra careful; raising them past the
// free plan's limits only makes requests fail later, it can't cost anything without a card).
export class Quota {
	constructor(ctx, env) {
		this.ctx = ctx;
		const L = { ...FREE_DAY };
		if (env.RELAY_DAY_FRAMES) { L.frames = Number(env.RELAY_DAY_FRAMES); L.hardFrames = Math.round(L.frames * 1.2); }
		if (env.RELAY_DAY_SECONDS) { L.secs = Number(env.RELAY_DAY_SECONDS); L.hardSecs = Math.round(L.secs * 1.2); }
		this.q = new DailyQuota(L);
		ctx.blockConcurrencyWhile(async () => { this.q = new DailyQuota(L, await ctx.storage.get('q')); });
	}

	async fetch(req) {
		const u = new URL(req.url);
		const ok = this.q.add(Number(u.searchParams.get('f')), Number(u.searchParams.get('s')), u.searchParams.get('start') === '1');
		await this.ctx.storage.put('q', this.q.s);
		return new Response(JSON.stringify({ ok }), { headers: { 'Content-Type': 'application/json' } });
	}
}

// Public rooms for "Find a crew" (protocol.mjs Directory): rooms whose host flipped Public
// report their code and seat count; GET /list reads a random handful. Kept in memory and in
// the object's storage (so a restart keeps the list); entries expire after 75 s unless the
// waiting host refreshes them (every 30 s). Never stores names, addresses or contents.
export class DirectoryDO {
	constructor(ctx) {
		this.ctx = ctx;
		this.d = new Directory();
		ctx.blockConcurrencyWhile(async () => { this.d = new Directory(await ctx.storage.get('d')); });
	}

	async fetch(req) {
		const u = new URL(req.url);
		if (u.pathname === '/put') {
			let e = null;
			try { e = JSON.parse(await req.text()); } catch {}
			const ok = this.d.put(e);
			if (ok) await this.ctx.storage.put('d', this.d.rooms);
			return new Response(JSON.stringify({ ok }), { headers: { 'Content-Type': 'application/json' } });
		}
		return new Response(JSON.stringify({ t: 'list', rooms: this.d.list(Number(u.searchParams.get('g'))) }),
			{ headers: { 'Content-Type': 'application/json' } });
	}
}
