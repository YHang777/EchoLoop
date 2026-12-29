class_name Clip
extends RefCounted
## Puts text on the clipboard and says whether it got there. A desktop: the engine's clipboard,
## read back. The web: the engine's clipboard_set fails silently in a browser, so the page copies
## it itself, inside the input event's user activation (call it from the click / key handler):
## a hidden textarea and execCommand("copy") first (synchronous, works on plain http too), else
## navigator.clipboard.writeText, whose answer comes a moment later (poll()).

## The page's copy (one expression; %s: the text, as a JSON string). tools/web/ui_veto_check.mjs
## runs this same text in a browser.
const COPY_JS := """(function (t) {
		window.__echoCopy = null;
		var ok = false, prev = document.activeElement;
		try {
			var a = document.createElement('textarea');
			a.value = t; a.setAttribute('readonly', '');
			a.style.position = 'fixed'; a.style.left = '-9999px'; a.style.opacity = '0';
			document.body.appendChild(a); a.select(); a.setSelectionRange(0, t.length);
			ok = document.execCommand('copy');
			document.body.removeChild(a);
		} catch (e) { ok = false; }
		try { if (prev && prev.focus) prev.focus(); else { var c = document.querySelector('canvas'); if (c) c.focus(); } } catch (e) {}
		if (ok) { window.__echoCopy = 'ok'; return 'ok'; }
		try {
			navigator.clipboard.writeText(t).then(function () { window.__echoCopy = 'ok'; }, function () { window.__echoCopy = 'fail'; });
			return 'wait';
		} catch (e) { window.__echoCopy = 'fail'; return 'fail'; }
	})(%s)"""

## The last text copied (headless tests: there is no clipboard there).
static var last := ""


## "ok", "fail" or "wait" (web: ask poll() on the next frames).
static func copy(text: String) -> String:
	last = text
	if OS.has_feature("web"):
		var r = JavaScriptBridge.eval(COPY_JS % JSON.stringify(text), true)
		return String(r) if String(r) in ["ok", "wait", "fail"] else "fail"
	if DisplayServer.get_name() == "headless":
		return "ok"
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		return "fail"
	DisplayServer.clipboard_set(text)
	return "ok" if same_text(DisplayServer.clipboard_get(), text) else "fail"


## The clipboard's read-back equals what went in, line endings aside (Windows turns \n into \r\n).
static func same_text(got: String, want: String) -> bool:
	return got.replace("\r\n", "\n").replace("\r", "\n") == want.replace("\r\n", "\n").replace("\r", "\n")


## Web, after copy() said "wait": "ok", "fail" or "wait" (still waiting).
static func poll() -> String:
	if not OS.has_feature("web"):
		return "fail"
	var r = JavaScriptBridge.eval("window.__echoCopy", true)
	return "wait" if r == null else ("ok" if String(r) == "ok" else "fail")
