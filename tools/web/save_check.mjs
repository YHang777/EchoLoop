// Do saves survive a new version, also one at another path of the same site? One browser profile opens
// the old build, marks its save folder, then opens the new build and looks what it finds there.
//   python tools/web/serve.py <folder with both builds> 8071
//   node tools/web/save_check.mjs http://127.0.0.1:8071/EchoLoop/ http://127.0.0.1:8071/TakeItBack/
import { launch, send, js, sleep, shot, close } from './cdp.mjs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const [, , oldUrl, newUrl] = process.argv;
const LIST = `window.__k = null; (() => { const r = indexedDB.open('/userfs'); r.onerror = () => { window.__k = 'no db'; };
	r.onsuccess = () => { const db = r.result; if (!db.objectStoreNames.length) { window.__k = '[]'; db.close(); return; }
	const q = db.transaction('FILE_DATA').objectStore('FILE_DATA'); const a = q.getAllKeys(), v = q.getAll();
	v.onsuccess = () => { window.__k = JSON.stringify(a.result.map((k, i) => [k, v.result[i].contents ? v.result[i].contents.length : -1, +v.result[i].timestamp])); db.close(); }; }; })(); 0`;
const b = await launch(Number(process.env.ECHO_PORT || 9351), 'save');
const files = async () => {
	await js(b, LIST);
	for (let i = 0; i < 40; i++) { const v = await js(b, 'window.__k'); if (v) return JSON.parse(v); await sleep(100); }
	return [];
};
const ran = [];
const open = async (url) => {
	await send(b, 'Page.navigate', { url: url + '?stats' });
	await sleep(4000);
	for (let i = 0; i < 6; i++) {      // a click starts it, more skip the intro; the save comes with the title
		for (const type of ['mousePressed', 'mouseReleased']) await send(b, 'Input.dispatchMouseEvent', { type, x: 400, y: 300, button: 'left', clickCount: 1 });
		await sleep(3000);
	}
	ran.push(await js(b, 'String(window.__wasmMem ? window.__wasmMem.buffer.byteLength >> 20 : document.title)'));
	await shot(b, join(tmpdir(), `save_check_${ran.length}.png`));      // (look: is the title up, with the name of each version?)
	return files();
};
const was = await open(oldUrl);
const now = await open(newUrl);
console.log('heap or title, old:', String(ran[0]).slice(0, 300));
console.log('heap or title, new:', String(ran[1]).slice(0, 300));
const own = was.filter((f) => f[1] > 0 && !/shader|cache|logs/.test(f[0])).map((f) => f[0]);
const folders = (l) => [...new Set(l.map((f) => f[0].split('/').slice(0, 5).join('/')))].filter((f) => /app_userdata\/./.test(f));
console.log('files', own, 'in the new one', now.filter((f) => own.includes(f[0])).map((f) => f[1] + ' bytes'));
console.log('folders old', folders(was), 'new', folders(now));
const ok = own.length > 0 && own.every((f) => now.some((n) => n[0] === f)) && folders(now).length === 1;
console.log(ok ? 'SAVE CHECK PASSED' : 'SAVE CHECK FAILED');
await close(b);
process.exit(ok ? 0 : 1);
