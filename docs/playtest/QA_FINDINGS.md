# QA findings: state machine, saves, network, levelgen, soak, display

This pass looked for bugs that the existing suites (docs/QA.md) miss. The game code was not changed. The new scripts are in `tests/qa/`, and every finding below has a script or exact steps to reproduce it.

**Count:** 0 crash, 0 blocker, **8 major**, **15 minor**, 1 cosmetic.

| Script | What it does | Run |
|---|---|---|
| `tests/qa/qa_state_abuse.gd` | Input during the deal wait, gamepad B / Esc, losing the host with menus open, Esc and Settings in every state, the rewind while paused, confirm spam on WON, quitting while a proof runs | `godot_console --headless --path . --script res://tests/qa/qa_state_abuse.gd -- --no-save` (about 1 min; exit code = number of failures) |
| `tests/qa/qa_save_corrupt.gd` + `.ps1` | 15 damaged, hand-edited, injected and future-version saves; recovery from .tmp; quitting mid-purchase; 8 damaged settings.cfg files; unbinding every key | `powershell -File tests/qa/qa_save_corrupt.ps1` (uses a temp APPDATA, never the real save) |
| `tests/qa/qa_net.gd` + `.ps1` | Two ENet copies on localhost: the host killed or quitting mid-loop, the client killed, joining during a deal | `powershell -File tests/qa/qa_net.ps1 -Scenario hostkill\|clientkill\|hostquit\|dealjoin` |
| `tests/qa/qa_levelgen.gd` | Extreme seeds for every tier and crew size, static deals for every tier x crew x modifier, the level argument round trip, daily / weekly dates (year boundary, leap day, Monday weeks, days before 1970) | Run it twice and diff the `LG` lines (the two runs were identical) |
| `tests/qa/qa_soak.gd` | 30 heists in one process with the real game (not test mode) and random bots; tracks nodes, orphans, objects, resources and static memory | `... --script res://tests/qa/qa_soak.gd -- --no-save 30` (about 30 s) |
| `tests/qa/qa_exit_clean.gd` | Boot, then quit, with or without a running proof; checks for leaks and the time to exit | `... --headless --verbose ... -- --no-save [deal]` |
| `tests/qa/qa_display.gd` + `.ps1` (GPU, about 20 s) | A 1x1 resolution in settings.cfg, windows from tiny to ultra-wide, minimise, every risky display option, reset to defaults | `powershell -File tests/qa/qa_display.ps1` |

---

## Major

### M1. A zero-filled or garbage save loads as "empty" and progress is wiped without a word
- **Repro:** `qa_save_corrupt` (case `corrupt_main_good_tmp`). By hand: replace `echo_loop_save.cfg` with 4096 NUL bytes, or with `garbage[[[`, then launch.
- **Observed:** `ConfigFile.load()` returns OK with no sections for NUL-filled files, plain text and keys without a section. The game then:
  - starts with the default $500;
  - shows no message;
  - makes no `.corrupt-*` copy;
  - ignores a valid `.tmp`.

  The next save overwrites the file, so the progress is gone. A zero-filled file is the usual result of a power cut or a full disk on NTFS.
- **Expected:** treat the file as damaged. Try the `.tmp`, keep a copy and tell the player.
- **Root cause:** `scripts/save_io.gd:49-50` (`if cfg.load(path) == OK: return ""`). `settings.gd:501` has the same gap: it runs `_migrate_legacy` instead.
- **Fix:** in `load_safe`, if the file is not empty but has no sections (or contains a NUL byte), go down the corrupt path. That means: try the `.tmp`, then make the backup, then return the message.

### M2. Title input is live during the deal wait, so the dealt job lands on top of whatever the player opened
- **Repro:** `qa_state_abuse` S1 and S2. Start a Pro job from the title while it has to be proven (the curtain says "Casing the building..."). Then press S and Enter to open the Hideout, or open Host.
- **Observed:**
  - **Hideout (S1):** when the proof finishes, `run_cmd("level")` moves the game to BRIEFING and the Hideout stays visible on top of it.
  - **Host (S2):** the host moves to BRIEFING of a solo-dealt level while `net.active` is true. Clients in the lobby never receive a "level" command.
- **Expected:** while `dealing != ""`, only Cancel works. Or, if the player leaves the title, the result is shelved instead of applied.
- **Root cause:**
  - `scripts/game.gd:1380-1383` only intercepts Esc. Everything else falls through to the TITLE handler (`game.gd:1453-1483`).
  - `_poll_deal` (`game.gd:489-503`) calls `_deal_then` without checking that the context is still the same.
- **Fix:** swallow all non-cancel input while dealing. In `with_level_arg`, record `state`, `net.active` and the session. In `_poll_deal`, `predeal.store(tk)` instead of calling `then` if any of them changed.

### M3. Gamepad B during the deal wait opens "Quit Echo Loop?" instead of cancelling
- **Repro:** `qa_state_abuse` S3.
- **Observed:** `dealing` stays set, and `confirm = QUIT ECHO LOOP?` opens. A player with only a gamepad (Steam Deck) cannot cancel a deal at all, even though the curtain says "Esc  Cancel".
- **Root cause:** `game.gd:1380` tests `event is InputEventKey ... KEY_ESCAPE` only. B is turned into Esc later by `_pad_key`, in the TITLE branch, which calls `_ask_quit`.
- **Fix:** use `_menu_key(event) == KEY_ESCAPE` for the cancel check. Show the pad glyph on the curtain.

### M4. Leaving the lobby or the session doesn't cancel a pending deal: the title jumps to a briefing later
- **Repro:** `qa_state_abuse` S4. Host a lobby, press Enter so the deal starts, then press gamepad B (LOBBY → `net.leave()`, TITLE).
- **Observed:** when the proof finishes, `net.request("level")` runs offline, so `run_cmd` loads the level and the title switches to BRIEFING by itself. The job was dealt for the old crew size.
- **Root cause:** `cancel_deal()` is never called from:
  - the LOBBY Esc branch (`game.gd:1489`);
  - `_leave_to_title` (`game.gd:1679`);
  - `_on_net_left` (`game.gd:629`);
  - `_cancel_join` (`game.gd:685`).
- **Fix:** call `cancel_deal()` in all four (and in `net.leave()` callers), or apply the M2 context check.

### M5. Losing the host leaves the pause menu and confirm prompts open, and a stale "Restart loop?" moves the title to the briefing
- **Repro:** `qa_state_abuse` S5 and S5b. As an online client mid-loop, open Esc, choose "Restart loop" or "Leave to title" (the prompt opens), and let the host drop.
- **Observed:** at the TITLE, `pause_open=true` and the confirm is still up. Enter on a stale restart prompt runs `net.request("briefing")` offline, which moves TITLE → BRIEFING of the dead session's level.
- **Root cause:** `_on_net_left` (`game.gd:629-634`) only resets `lockpick`, the players and the state. It does not clear:
  - `pause_open`
  - `confirm`
  - `keypad_open`
  - `tablet_up`
  - the Hideout
  - the deal wait
- **Fix:** move the UI reset of `_leave_to_title` into a `_reset_ui()` helper (which also clears `confirm`, cancels the deal and closes the Hideout and Settings), and call it from `_on_net_left`, `_on_net_failed` and `_kick`.

### M6. Desync recovery is a dead end for clients
- **Repro:** read the code, then force a desync (net_exploit's forged-hash path, or desync a client by hand).
- **Observed:**
  - The client's feed says "Out of sync (...)! Restart the loop (Esc menu)." (`net.gd:855`), but for clients "Restart loop" is greyed out as "host only" (`game.gd:1612-1614`).
  - The host only sees a transient feed line (`net.gd:843`). Nothing resyncs automatically.
  - `desynced` latches until `leave()`, so later desyncs are never reported (`net.gd:850`).
- **Expected:** a clear, actionable message, plus host-driven recovery.
- **Fix:** do any of these:
  - when the host sees a desynced seat, it issues "briefing" itself (the loop restarts from the recordings, which are only inputs);
  - allow `briefing` from a desynced client (already in `CLIENT_CMDS`) and enable that pause row;
  - clear `desynced` in `begin_loop`.

  Also show a persistent banner rather than a feed line.

### M7. A damaged `[input]` section in settings.cfg leaves actions without any key
- **Repro:** `qa_save_corrupt` cases `binds_ints` and `binds_null`. Put `p1_use=[1, 2, 3]` or `[null, null, null]` in `[input]`.
- **Observed:**
  - 3× `SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor` at `settings.gd:524`;
  - `binds["p1_use"]` becomes `[null, null, null]`;
  - `apply_bindings()` then fails with `parse_event` and "Cannot convert argument 1 from Nil to String" (`settings.gd:886`). The function aborts, so that action and every action after it in `ACTIONS` keep no events: the controls are dead.
- **Fix:** `binds[a] = arr.map(func(x): return x if x is String else "")`, with `arr.size() == 3 and arr.all(func(x): return x is String)` checked first. Make `parse_event` tolerate a non-String argument.

### M8. Unplugging the controller mid-heist does not pause (offline)
- **Repro:** in solo play with a pad, unplug it mid-loop. The code has no `Input.joy_connection_changed` handler at all.
- **Observed:** the loop and the police clock keep running with nobody steering. `_pad_stick` silently switches to whichever pad is now `pads[0]` (`game.gd:939-944`). Alt-tab does pause (`game.gd:1630`); a disconnect does not.
- **Expected:** pause and show "Controller disconnected" (Steam Deck / Steam Input guidance).
- **Fix:** connect `Input.joy_connection_changed`. When the active pad disconnects while PLAYING offline, call `open_pause()` and show a toast.

---

## Minor

### m1. Quitting waits for a running deal proof (+5 s seen, up to ~15 s on Legend)
- **Repro:** `qa_exit_clean.gd -- deal` took 10.8 s from boot to exit, against 5.7 s without the deal.
- **Observed:** Predeal starts background proofs as soon as the title is up, so pressing Quit at the title often hangs the window until the solver finishes. On Windows this can show "Not responding".
- **Root cause:** WorkerThreadPool tasks (`predeal.gd:48`) are waited for at exit, and `LevelGen.deal` / `tune` have no way to abort.
- **Fix:** a static abort flag in LevelGen, checked in the seed loop (`levelgen.gd:390`) and in the solver's tick loop, and set on `NOTIFICATION_WM_CLOSE_REQUEST` and before `quit()`.

### m2. The list settings (resolution, monitor, output device) are not checked on load
- **Repro:** `qa_save_corrupt` (`bad_lists`, `bad_lists2`, `huge_res`) and `qa_display.ps1` with `resolution="1x1"`.
- **Observed:** "0x0", "abc", "100000x100000", `monitor=99`, `monitor=-3` and unknown devices are all kept as they are.
- **1x1 case:** the game boots into a **120x64 window**. Switching Borderless → Windowed goes back to 120x64.
- **Root cause:** `settings.gd:504-514` validates only sliders and choices. `_apply_display` (`settings.gd:647-652`) accepts any positive size.
- **Fix:** on load, if a resolution is not in `resolutions()` or is smaller than 640x360, use the default. Clamp `monitor` to the screen count.

### m3. There is no minimum window size
- **Repro:** `qa_display` resizes the window to 100x40.
- **Observed:** the window is accepted at 120x64, the OS floor. The HUD and menus can't be used at that size.
- **Fix:** set `get_window().min_size = Vector2i(640, 360)` at boot.

### m4. "Reset to defaults" never resets the display mode, resolution or monitor
- **Observed:** `reset_tab` skips `DISPLAY_KEYS` (`settings.gd:473`), and `reset_all` applies with `display=false` (`settings.gd:467`). In `qa_display`, the window stayed at 120x64 after `reset_all(true)`.
- **Fix:** have the Graphics-tab reset include the display keys, through the existing keep / revert prompt.

### m5. Mashing confirm on the WON screen skips the next briefing
- **Repro:** `qa_state_abuse` S8. On WON, 24 presses of Enter and pad A.
- **Observed:** when the next job is already pre-dealt it loads at once, and the presses still in the queue start the loop (state PLAYING). The player never sees the briefing or the loadout.
- **Fix:** in BRIEFING, ignore confirm for about 0.4 s after `fx_card_at`. Apply the same grace to the FAILED and WON confirms.

### m6. The corrupt-save backup name has only one-second resolution
- **Observed:** two corruptions in the same second overwrite the first `.corrupt-<unix s>` copy. In `qa_save_corrupt`, two cases produced the same name, `...corrupt-1797979819`. A crash loop at launch can therefore destroy the only copy.
- **Root cause:** `save_io.gd:56` (`copy_absolute` overwrites).
- **Fix:** add milliseconds or a counter, and never overwrite an existing backup.

### m7. No last-good backup and no restore path
- **Observed:** the only backup is a copy of a *broken* file. If a bug writes bad but well-formed data (it is clamped and signed, so it is "valid"), nothing older can be recovered, and the game has no "restore backup" option.
- **Fix:** `save_atomic` keeps the previous good file as `.bak` (rename before the swap), and `load_safe` falls back to it.

### m8. After a host crash the client freezes for about 10 s, then gets the same message as a clean quit
- **Repro:** `qa_net.ps1 -Scenario hostkill`.
- **Observed:**
  - **Host killed:** the client's lockstep froze for 9.5 s ("Waiting for the host..."), then showed "The host left the game."
  - **Client killed** (`clientkill`): the host's whole crew froze for 5.8 s.
  - **Clean quit** (`hostquit`): noticed at once.
- **Root cause:** no ENet peer timeouts are set (`net.gd:121-180`, ENet defaults). `_on_server_gone` (`net.gd:419`) uses one message for both cases.
- **Fix:** `peer.get_peer(id).set_timeout(32, 3000, 6000)` on both sides, and say "Lost connection to the host" when the connection timed out.

### m9. Hard-coded keys bypass rebinding
- **Observed:**
  - M toggles mute in a heist even if the player bound M to an action (`game.gd:1547`).
  - The keypad closes on hard-coded E and Tab (`game.gd:1066`).
  - The lockpick accepts a hard-coded E and Space (`game.gd:1411`).
- **Fix:** make Mute a bindable action (or ignore it if the key is bound), and use the `p1_use` / `p1_tablet` actions.

### m10. A failed deal is silent, and `last_deal_proven` is written by threads at the same time
- **Observed:** when no seed proves, `LevelGen.deal` returns the unproven first seed with only a `push_error` (`levelgen.gd:416-418`), and the player gets a possibly impossible job without knowing. `last_deal_proven` is a static var that up to two concurrent proof tasks write (S9 saw 2 tasks), and the game never reads it.
- **Fix:** return the proven flag in the task result (`out = [full, proven]`). On failure, show "couldn't find a fair job, retrying" or deal another seed.

### m11. The tuned-timer bits can decode to impossible clocks
- **Repro:** `qa_levelgen`:
  - `generate(3, 1 << 31, 4)` gives `loop_seconds=0`;
  - `generate(3, SEED_MASK + 1, 4)` gives `loop=5`, `police=0.0`.
- **Observed:** clients accept any seed from the host, so a modified or buggy host can send a 0 s loop.
- **Root cause:** `levelgen.gd:292-296`.
- **Fix:** clamp the decoded `loop_seconds` to at least 20 s and `police_seconds` to at least 5 s, or reject such seeds in `run_cmd("level")`.

### m12. With two gamepads, only pad 0 steers but every pad's buttons act; there is no local split play
- **Observed:**
  - `_pad_stick` reads `get_connected_joypads()[0]` (`game.gd:940`), but menu and action events from *any* device are taken, so a second pad (or a pad plus the keyboard) can press Use or Throw for player 1.
  - `split_active()` always returns false (`game.gd:890`). The brief's "local split play / two gamepads + keyboard co-op" does not exist in this build: co-op is online only.
- **Fix:** filter events to the active device. If local co-op is planned, it needs per-device seats.

### m13. Startup log noise: 3 ERRORs on every launch in a fresh clone or worktree
- **Observed:** `GDExtension dynamic library not found: res://addons/epic-online-services-godot/eosg.gdextension` (plus 2 follow-ups), because `bin/` is gitignored.
- **Effect:** harmless (EOS stays off), but it hides real errors in CI logs.
- **Fix:** have the build or CI script drop the extension from `.godot/extension_list.cfg` when `bin/` is missing, or filter the message in the test runners.

### m14. Ogg playbacks are leaked at exit after heists have played
- **Repro:** `qa_soak.gd -- 3` with `--verbose`.
- **Observed:**
  - `48-50 ObjectDB instances were leaked at exit` and `22-24 resources still in use at exit`;
  - the instances are `AudioStreamPlaybackOggVorbis`, `OggPacketSequencePlayback` and `AudioStreamPlaybackSynchronized`;
  - the files include `title.ogg`, `museum_*` music, `amb_hideout.ogg` and footstep / throw SFX.
- **Scope:** booting to the title and quitting is clean (`qa_exit_clean`), and the counts don't grow at runtime (see the soak results), so this happens only at exit.
- **Likely cause:** music layers and SFX players still playing when the tree is torn down (`scripts/sfx.gd`, `AudioStreamSynchronized` at :577).
- **Fix:** stop every player and drop the playbacks in `Sfx._exit_tree()` or on `NOTIFICATION_WM_CLOSE_REQUEST`.

### m15. `deal_thread_test` is flaky under CPU load
- **Observed:** run next to 5 other suites, it failed with "main thread stalled over 50 ms" (worst gap 1074 ms). Alone it passed (worst gap 22 ms).
- **Cause:** either OS scheduling or lock contention between the proof threads and the main thread (`LevelGen._lock`).
- **Next step:** run it with `--fixed-fps` or a looser limit when the machine is busy, and profile the 1 s gap to rule out a real contention on the main thread.

---

## Cosmetic

### c1. A system clock before 1970 gives a negative weekday
`Modes.weekday(-6) = -3` (`modes.gd:206` uses `%`, which can be negative in GDScript), so the daily tier mapping is wrong. Nothing crashes, because negative array indices wrap. Fix: `posmod(day + 3, 7)`, and use floor division in `week_of`.

---

## Checked and solid (no bug found)

- **Save hardening:**
  - Negative, huge (more than int64), inf / NaN and string money are all clamped.
  - Wrong types everywhere (owned, stock, loadout, perks, intel, outfit, wardrobe, history) are handled.
  - `Object(...)` and `Resource(...)` injection is refused: the values fall back to defaults and are never written back.
  - Future-version sections are ignored.
  - Duplicate keys: the last one wins.
  - A history of 20,000 entries loads in 231 ms and is trimmed to 6.
  - Binary garbage and truncated files are backed up, and the player is told.
  - A save with only a `.tmp` is recovered.
  - After quitting mid-purchase, the purchase is still there after a relaunch (it is saved immediately).
- **Settings:**
  - Float choices are accepted, NaN / inf / out-of-range sliders are clamped, and presets out of range fall back.
  - Unbinding every key leaves 0 events, but the menus still work through hard-coded Esc and Enter, so the player can reset.
- **Determinism:** two runs gave identical output for:
  - 176 `generate` calls (4 tiers × 4 crew sizes × 11 seeds, from 0 and ±max to ±2^63);
  - 160 static deals (tier × crew × 10 modifier masks).

  Raw generation at those seeds never crashed. The level argument round trip is lossless up to 32-bit full seeds. Dailies and weeklies:
  - the year boundary 2026-12-31 → 2027-01-01 is consecutive with a new seed;
  - the leap day is handled;
  - weeks roll over on Monday.

  The daily uses the UTC date by design, so it rolls over at 16:00 in UTC-8. Consider showing the reset time.
- **Soak (30 heists, crews 1-4, every hand-made heist and tier):**
  - orphan nodes stayed at 0 throughout;
  - the node count follows the level size;
  - the object count is flat;
  - resources plateau at 307;
  - static memory rises from 149 to about 270 MB over the first ~15 heists (generator, mesh and shader caches), then drifts about +0.7 MB per heist.

  Watch that drift; it is not yet a leak.
- **Settings in every state:** Settings opens and closes from BRIEFING, PLAYING, REWIND, FAILED, WON and OUT_OF_TURNS, even with Esc and Start spammed 14 times. Minimising mid-heist opens the pause menu.
- **GPU:** every risky display option applied without a single error:
  - render scale 50 with FSR 1 / FSR 2.2;
  - vsync off with no frame cap;
  - TAA and MSAA 8x;
  - SDFGI;
  - SSR;
  - high volumetric fog;
  - Ultra SSAO and shadows;
  - all presets;
  - borderless and exclusive fullscreen;
  - windows of 640x360, 320x180, 3440x1440 and 5120x1080.
- **Existing suites, re-run:** run_tests, exploit_test, settings_test, modes_test and gadgets_test pass. deal_thread_test passes when run alone (see m15).
