// Echo Loop signalling server for Cloudflare Workers + Durable Objects (one object per room,
// WebSocket Hibernation: an idle room costs nothing while the crew plays over WebRTC).
// Same JSON protocol and room logic as the local runner (protocol.mjs, server.mjs), including
// the relay fallback (binary frames through the room's sockets) and its daily budget, kept by
// one small Quota object so the account never goes past the free plan (docs/WEB_ONLINE.md).
// Deploy: docs/WEB_ONLINE.md ("npx wrangler deploy" from tools/signal/). Not deployed by the build.
// Privacy: no logging of IPs or messages; the rate limiter keys on the IP but stores nothing.
import { PROTO, LIMITS, FREE_DAY, DailyQuota, RoomCore, parsePath, randomCode, errorMsg, CLOSE, iceServers } from './protocol.mjs';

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
			return new Response(`Echo Loop signalling, protocol ${PROTO}\n`, { headers: CORS });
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
