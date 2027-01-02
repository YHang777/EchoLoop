class_name Sfx
extends Node
## Take It Back's audio director. Presentation only: it reads the game and the sim (level.sounds,
## guards, echoes, the police countdown) and never writes to them, so world_hash and the
## netcode cannot hear it (tests/audio_test.gd checks).
##  - One-shot events (EVENTS) from the sim, the HUD and the menus, each 1-6 recorded variations
##    (assets/audio/sfx, rendered by tools/audio/build.py) with pitch / volume randomisation,
##    a per-event voice cap and cooldown, and a priority voice pool: 4 players plus 12 echoes
##    hitting the same plates never stack up (the Master limiter catches the rest).
##  - Positional voices panned against the local player's camera, with distance roll-off.
##  - The score: title, hideout lounge, briefing, and per-theme heist stems (calm / tension /
##    chase) that the guards' and police state layer in on the beat; stingers duck the music.
##  - Ambience per theme (tight vent air in crawl spaces), the police siren closing in, laser
##    hum, camera servos, guard and echo footsteps.
##  - Interactive (docs/AUDIO.md "Interactive audio"): the heist score has six stems; signals
##    from the game (suspicion, alerted guards, the nearest guard, loot in hand, time left, the
##    police) set their gains; sections change on bar lines, stems enter on the beat; a clock
##    ticks on the beat in the last 10 s; near-miss, vault and triumph stingers; a tape dip on
##    the rewind; low-pass sweeps (vents, tablet, pause). Echoes' sounds play as faint ghosts.
##    Hold tones, lockpick tension clicks, throw whooshes, crew emotes, a stumble when shoved.
##    Sounds behind walls are muffled (AudioWorld: grid line of sight, cached, 10 Hz), the room
##    reverb follows the space, the siren comes from the exits, room beds (vault, office, hall).

const RATE := 22050      # the story intro's foley is synthesised at runtime (see the bottom)
const DIR := "res://assets/audio/"
const POOL := 24         # positional voices
const FLAT := 8          # non-positional voices (menus, the local crew voice, stingers' tails)

## name: [file (sfx/ unless "music/..."), bus, dB, priority 0-10, max voices, cooldown s,
##        pitch variation, dB variation, audible range in tiles (0: not positional)]
const EVENTS := {
	# interface
	"ui_move": ["ui_move", "UI", -9.0, 2, 2, 0.03, 0.03, 1.0, 0],
	"ui_select": ["ui_select", "UI", -6.0, 4, 2, 0.05, 0.02, 1.0, 0],
	"ui_back": ["ui_back", "UI", -7.0, 4, 2, 0.05, 0.02, 1.0, 0],
	"ui_tab": ["ui_tab", "UI", -6.0, 4, 2, 0.05, 0.03, 1.0, 0],
	"ui_error": ["ui_error", "UI", -6.0, 5, 1, 0.08, 0.02, 0.5, 0],
	"ui_confirm": ["ui_confirm", "UI", -6.0, 5, 1, 0.05, 0.0, 0.5, 0],
	"ui_toggle": ["ui_toggle", "UI", -7.0, 3, 2, 0.03, 0.03, 1.0, 0],
	"ui_locked": ["ui_locked", "UI", -7.0, 4, 1, 0.1, 0.03, 1.0, 0],
	"ui_toast": ["ui_toast", "UI", -7.0, 5, 1, 0.1, 0.0, 0.5, 0],
	"ui_stamp": ["ui_stamp", "UI", -3.0, 6, 1, 0.2, 0.02, 0.5, 0],
	"ui_tick": ["ui_tick", "UI", -12.0, 1, 2, 0.04, 0.05, 1.0, 0],
	"ui_type": ["ui_type", "UI", -12.0, 1, 2, 0.02, 0.06, 1.5, 0],
	"ui_open": ["ui_open", "UI", -6.0, 4, 1, 0.1, 0.02, 0.5, 0],
	"purchase": ["music/sting_purchase", "UI", -8.0, 7, 1, 0.2, 0.0, 0.0, 0],
	"rank_up": ["music/sting_rank_up", "Sting", -6.0, 8, 1, 1.0, 0.0, 0.0, 0],
	# score stingers (Music bus, duck the score)
	"go": ["music/sting_go", "Sting", -8.0, 8, 1, 0.5, 0.0, 0.0, 0],
	"win": ["music/sting_win", "Sting", -5.0, 9, 1, 1.0, 0.0, 0.0, 0],
	"fail": ["music/sting_fail", "Sting", -6.0, 9, 1, 1.0, 0.0, 0.0, 0],
	"spotted": ["music/sting_spotted", "Sting", -6.0, 9, 1, 1.5, 0.0, 0.0, 0],
	"rewind": ["music/sting_rewind", "Sting", -6.0, 9, 1, 1.0, 0.0, 0.0, 0],
	# footsteps (the "step" event resolves to the floor under the local player)
	"step_wood": ["step_wood", "World", -14.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_marble": ["step_marble", "World", -14.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_carpet": ["step_carpet", "World", -11.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_concrete": ["step_concrete", "World", -14.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_metal": ["step_metal", "World", -13.0, 1, 3, 0.06, 0.07, 2.0, 0],
	"step_guard": ["step_guard", "World", -13.0, 1, 4, 0.05, 0.06, 2.0, 9],
	"step_echo": ["step_wood", "World", -22.0, 0, 3, 0.05, 0.06, 2.0, 7],
	"carry": ["carry", "World", -16.0, 1, 1, 0.12, 0.08, 2.0, 0],
	# doors, locks, keypads, devices (sim events, positional)
	"door": ["door", "World", -6.0, 6, 3, 0.1, 0.05, 1.5, 16],
	"unlock": ["unlock", "World", -5.0, 6, 2, 0.08, 0.03, 1.0, 14],
	"lever": ["lever", "World", -5.0, 5, 2, 0.08, 0.05, 1.5, 14],
	"button": ["button", "World", -5.0, 5, 2, 0.06, 0.05, 1.5, 12],
	"keyturn": ["keyturn", "World", -5.0, 5, 2, 0.08, 0.03, 1.0, 12],
	"rattle": ["rattle", "World", -6.0, 4, 1, 0.15, 0.06, 1.5, 12],
	"clunk": ["clunk", "World", -4.0, 6, 2, 0.1, 0.05, 1.5, 18],
	"creak": ["creak", "World", -7.0, 4, 2, 0.2, 0.06, 1.5, 14],
	"click": ["click", "World", -8.0, 3, 2, 0.1, 0.06, 1.5, 6],
	"hum": ["hum", "World", -10.0, 2, 1, 0.5, 0.02, 1.0, 5],
	"grab": ["grab", "World", -4.0, 6, 2, 0.06, 0.03, 1.0, 14],
	"coin": ["coin", "World", -7.0, 4, 2, 0.05, 0.05, 1.0, 10],
	"throw": ["throw", "World", -6.0, 5, 2, 0.06, 0.06, 1.0, 14],
	"catch": ["catch", "World", -6.0, 5, 2, 0.06, 0.04, 1.0, 14],
	"drop": ["drop", "World", -5.0, 5, 3, 0.05, 0.06, 1.5, 14],
	"fall": ["fall", "World", -6.0, 5, 1, 0.2, 0.03, 1.0, 14],
	"give": ["give", "World", -6.0, 5, 2, 0.06, 0.03, 1.0, 12],
	"climb": ["climb", "World", -6.0, 5, 2, 0.1, 0.05, 1.5, 12],
	"beep": ["beep", "World", -9.0, 4, 2, 0.04, 0.0, 1.0, 10],
	"code_ok": ["code_ok", "World", -4.0, 7, 1, 0.2, 0.0, 0.0, 14],
	"code_bad": ["code_bad", "World", -4.0, 7, 1, 0.2, 0.0, 0.0, 14],
	"mirror": ["mirror", "World", -7.0, 4, 2, 0.08, 0.04, 1.0, 12],
	"palm": ["palm", "World", -6.0, 5, 1, 0.2, 0.0, 0.0, 12],
	"swipe": ["swipe", "World", -6.0, 5, 1, 0.1, 0.03, 1.0, 12],
	"tape": ["tape", "World", -6.0, 5, 1, 0.3, 0.0, 0.0, 14],
	"tape_end": ["tape_end", "World", -6.0, 5, 1, 0.3, 0.0, 0.0, 14],
	"fuse": ["fuse", "World", -5.0, 5, 2, 0.08, 0.05, 1.0, 12],
	"power_off": ["power_off", "World", -3.0, 7, 1, 0.5, 0.0, 0.0, 24],
	"power_on": ["power_on", "World", -4.0, 7, 1, 0.5, 0.0, 0.0, 24],
	"relay": ["relay", "World", -7.0, 4, 2, 0.06, 0.05, 1.0, 12],
	"relay_ok": ["relay_ok", "World", -5.0, 6, 1, 0.2, 0.0, 0.0, 14],
	"relay_fail": ["relay_fail", "World", -5.0, 6, 1, 0.2, 0.0, 0.0, 14],
	"radio_on": ["radio_on", "World", -6.0, 6, 1, 0.3, 0.0, 0.0, 16],
	"radio_off": ["radio_off", "World", -7.0, 5, 1, 0.2, 0.03, 1.0, 14],
	"ring": ["ring", "World", -7.0, 4, 2, 0.05, 0.03, 1.0, 12],
	"ring_back": ["ring_back", "World", -7.0, 4, 1, 0.2, 0.0, 0.0, 12],
	"chute": ["chute", "World", -5.0, 6, 1, 0.2, 0.02, 0.5, 14],
	"scale_creak": ["scale_creak", "World", -7.0, 4, 1, 0.3, 0.05, 1.0, 12],
	"scale_tip": ["scale_tip", "World", -4.0, 7, 1, 0.3, 0.0, 0.0, 16],
	"key_0": ["key_0", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_1": ["key_1", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_2": ["key_2", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_3": ["key_3", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_4": ["key_4", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_5": ["key_5", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_6": ["key_6", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_7": ["key_7", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_8": ["key_8", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"key_9": ["key_9", "World", -8.0, 4, 2, 0.03, 0.0, 0.5, 8],
	"pick_hit": ["pick_hit", "World", -6.0, 6, 2, 0.03, 0.06, 1.0, 0],
	"pick_miss": ["pick_miss", "World", -6.0, 6, 1, 0.1, 0.05, 1.0, 0],
	"cuffs": ["cuffs", "World", -4.0, 7, 2, 0.2, 0.03, 0.5, 18],
	# alarms, police, echoes
	"alarm": ["alarm", "World", -4.0, 9, 1, 1.0, 0.0, 0.0, 40],
	"siren": ["siren", "World", -4.0, 9, 1, 1.0, 0.0, 0.0, 0],
	"ping": ["ping", "UI", -6.0, 7, 3, 0.05, 0.0, 0.0, 0],
	"paradox": ["paradox", "World", -4.0, 8, 1, 0.5, 0.0, 0.0, 0],
	"echo_spawn": ["echo_spawn", "World", -9.0, 5, 1, 1.0, 0.0, 0.0, 0],
	# gadgets
	"emp": ["emp", "World", -4.0, 7, 1, 0.2, 0.03, 0.5, 18],
	"dart": ["dart", "World", -6.0, 6, 2, 0.1, 0.05, 1.0, 14],
	"grapple": ["grapple", "World", -5.0, 6, 2, 0.2, 0.03, 1.0, 16],
	"bang": ["bang", "World", -3.0, 7, 1, 0.15, 0.04, 1.0, 20],
	"skates": ["skates", "World", -6.0, 5, 1, 0.3, 0.03, 1.0, 12],
	"box": ["box", "World", -6.0, 5, 1, 0.2, 0.05, 1.0, 12],
	"anchor": ["anchor", "World", -4.0, 6, 1, 0.3, 0.02, 0.5, 18],
	"veil": ["veil", "World", -6.0, 6, 1, 0.3, 0.0, 0.0, 14],
	"magnet": ["magnet", "World", -6.0, 5, 1, 0.2, 0.03, 1.0, 14],
	"jam": ["jam", "World", -7.0, 5, 1, 0.3, 0.0, 0.0, 14],
	"goo": ["goo", "World", -5.0, 5, 2, 0.15, 0.06, 1.0, 14],
	"chirp": ["chirp", "World", -7.0, 5, 2, 0.2, 0.06, 1.0, 16],
	"drone_beep": ["drone_beep", "World", -8.0, 5, 1, 0.3, 0.03, 1.0, 14],
	# voices (cute non-words)
	"huh": ["huh", "Voice", -3.0, 7, 2, 0.4, 0.05, 1.0, 18],
	"guard_hey": ["guard_hey", "Voice", -2.0, 8, 2, 0.4, 0.04, 1.0, 20],
	"chat": ["chat", "Voice", -6.0, 3, 2, 0.6, 0.06, 1.0, 12],
	"radio": ["radio", "Voice", -5.0, 6, 2, 0.6, 0.0, 1.0, 16],
	"static": ["static", "Voice", -8.0, 4, 1, 0.4, 0.04, 1.0, 12],
	"snore": ["snore", "Voice", -6.0, 4, 2, 1.0, 0.05, 1.0, 12],
	"sniff": ["sniff", "Voice", -6.0, 4, 2, 0.5, 0.05, 1.0, 12],
	"hoot": ["hoot", "Voice", -5.0, 5, 1, 0.8, 0.03, 1.0, 16],
	"crew_yay": ["crew_yay", "Voice", -7.0, 5, 1, 0.8, 0.04, 1.0, 0],
	# the emote wheel's piano gestures (tools/audio/emote_sfx.py): the key stays put (no pitch spread)
	"emote_party": ["emote_party", "World", -9.0, 4, 2, 0.15, 0.0, 0.5, 24],
	"emote_twirl": ["emote_twirl", "World", -9.0, 4, 2, 0.15, 0.0, 0.5, 24],
	"emote_flex": ["emote_flex", "World", -9.0, 4, 2, 0.15, 0.0, 0.5, 24],
	"emote_slide": ["emote_slide", "World", -9.0, 4, 2, 0.15, 0.0, 0.5, 24],
	"emote_faint": ["emote_faint", "World", -9.0, 4, 2, 0.15, 0.0, 0.5, 24],
	"emote_roll": ["emote_roll", "World", -9.0, 4, 2, 0.15, 0.0, 0.5, 24],
	"emote_sideeye": ["emote_sideeye", "World", -9.0, 4, 2, 0.15, 0.0, 0.5, 24],
	"emote_bonk": ["emote_bonk", "World", -9.0, 4, 2, 0.15, 0.0, 0.5, 24],
	"crew_eep": ["crew_eep", "Voice", -5.0, 7, 1, 0.5, 0.04, 1.0, 0],
	"crew_hey": ["crew_hey", "Voice", -8.0, 5, 2, 0.3, 0.04, 1.0, 0],
	"crew_hmm": ["crew_hmm", "Voice", -8.0, 4, 1, 0.5, 0.04, 1.0, 0],
	"crew_cheer": ["crew_cheer", "Voice", -5.0, 7, 1, 1.0, 0.03, 1.0, 0],
	"crew_oops": ["crew_oops", "Voice", -5.0, 7, 1, 1.0, 0.03, 1.0, 0],
	"crew_huff": ["crew_huff", "Voice", -10.0, 3, 1, 0.5, 0.04, 1.0, 0],
	# interactive layer (tools/audio/interactive.py)
	"near_miss": ["music/sting_near_miss", "Sting", -9.0, 7, 1, 6.0, 0.0, 0.0, 0],
	"vault": ["music/sting_vault", "Sting", -6.0, 8, 1, 3.0, 0.0, 0.0, 0],
	"triumph": ["music/sting_triumph", "Sting", -5.0, 9, 1, 1.0, 0.0, 0.0, 0],
	"clock_tick": ["clock_tick", "Music", -10.0, 6, 2, 0.1, 0.0, 0.0, 0],
	"clock_tock": ["clock_tock", "Music", -10.0, 6, 2, 0.1, 0.0, 0.0, 0],
	"hold_done": ["hold_done", "UI", -7.0, 5, 1, 0.2, 0.0, 0.5, 0],
	"hold_cancel": ["hold_cancel", "UI", -10.0, 4, 1, 0.2, 0.03, 1.0, 0],
	"pick_tick": ["pick_tick", "UI", -13.0, 3, 2, 0.03, 0.02, 1.0, 0],
	"gadget_charge": ["gadget_charge", "UI", -12.0, 4, 1, 0.2, 0.02, 0.5, 0],
	"gadget_ready": ["gadget_ready", "UI", -10.0, 5, 1, 0.3, 0.0, 0.5, 0],
	"gadget_empty": ["gadget_empty", "UI", -8.0, 5, 1, 0.2, 0.03, 1.0, 0],
	"wheel_open": ["wheel_open", "UI", -10.0, 4, 1, 0.15, 0.0, 0.5, 0],
	"wheel_tick": ["wheel_tick", "UI", -12.0, 3, 2, 0.04, 0.0, 0.5, 0],
	"windup": ["windup", "UI", -12.0, 4, 1, 0.1, 0.05, 1.0, 0],
	"whoosh": ["whoosh", "UI", -9.0, 5, 2, 0.08, 0.06, 1.0, 0],
	"land_soft": ["land_soft", "World", -6.0, 5, 2, 0.08, 0.06, 1.0, 16],
	"land_hard": ["land_hard", "World", -6.0, 5, 2, 0.08, 0.06, 1.0, 18],
	"land_metal": ["land_metal", "World", -7.0, 5, 2, 0.08, 0.05, 1.0, 18],
	"land_heavy": ["land_heavy", "World", -4.0, 6, 2, 0.1, 0.04, 1.0, 18],
	"shove": ["shove", "World", -5.0, 6, 2, 0.15, 0.05, 1.0, 14],
	"stumble": ["stumble", "World", -8.0, 4, 2, 0.3, 0.05, 1.0, 12],
	"step_heavy": ["step_heavy", "World", -15.0, 1, 2, 0.1, 0.06, 1.5, 0],
	"ghost_swell": ["ghost_swell", "Ghost", -14.0, 1, 2, 0.4, 0.04, 2.0, 16],
	"crew_gasp": ["crew_gasp", "Voice", -6.0, 6, 1, 0.6, 0.04, 1.0, 0],
	"crew_phew": ["crew_phew", "Voice", -7.0, 6, 2, 0.6, 0.04, 1.0, 0],
	"crew_ready": ["crew_ready", "Voice", -8.0, 5, 2, 0.3, 0.04, 1.0, 0],
	"crew_high5": ["crew_high5", "Voice", -6.0, 6, 1, 1.0, 0.03, 1.0, 0],
	"ui_hover": ["ui_hover", "UI", -16.0, 1, 2, 0.035, 0.03, 1.0, 0],
	"ui_slider": ["ui_slider", "UI", -13.0, 2, 2, 0.03, 0.0, 0.5, 0],
	"ui_on": ["ui_on", "UI", -8.0, 3, 1, 0.05, 0.0, 0.5, 0],
	"ui_off": ["ui_off", "UI", -8.0, 3, 1, 0.05, 0.0, 0.5, 0],
	"ui_swipe": ["ui_swipe", "UI", -10.0, 3, 1, 0.05, 0.03, 1.0, 0],
	"ui_buzz": ["ui_buzz", "UI", -10.0, 4, 1, 0.12, 0.03, 0.5, 0],
	"ui_count": ["ui_count", "UI", -15.0, 1, 2, 0.045, 0.0, 0.5, 0],
	"ui_count_end": ["ui_count_end", "UI", -8.0, 5, 1, 0.5, 0.0, 0.5, 0],
	# the newer features' own small sounds (tools/audio/feature_sfx.py: piano, soft pops and swishes)
	"trophy_new": ["trophy_new", "UI", -7.0, 7, 1, 1.0, 0.0, 0.0, 0],
	"trophy_card": ["trophy_card", "UI", -11.0, 3, 1, 0.6, 0.0, 0.5, 0],
	"hat_on": ["hat_on", "UI", -8.0, 4, 1, 0.1, 0.03, 0.5, 0],
	"wear_on": ["wear_on", "UI", -9.0, 4, 1, 0.1, 0.03, 0.5, 0],
	"ping_here": ["ping_here", "UI", -9.0, 5, 2, 0.08, 0.0, 0.5, 0],
	"ping_guard": ["ping_guard", "UI", -8.0, 5, 2, 0.08, 0.0, 0.5, 0],
	"ping_loot": ["ping_loot", "UI", -9.0, 5, 2, 0.08, 0.0, 0.5, 0],
	"ping_door": ["ping_door", "UI", -9.0, 5, 2, 0.08, 0.0, 0.5, 0],
	"note_drop": ["note_drop", "UI", -8.0, 4, 1, 0.15, 0.03, 0.5, 0],
	"note_bounce": ["note_bounce", "World", -12.0, 2, 2, 0.3, 0.03, 0.5, 12],
	"echo_warn": ["echo_warn", "World", -17.0, 2, 2, 0.35, 0.0, 1.0, 10],
	"ready_step": ["ready_step", "UI", -10.0, 3, 1, 0.3, 0.03, 0.5, 0],
	"ready_on": ["ready_on", "UI", -7.0, 5, 1, 0.2, 0.0, 0.0, 0],
	"count_beep": ["count_beep", "UI", -6.0, 6, 1, 0.3, 0.0, 0.0, 0],
	"ready_go": ["ready_go", "UI", -5.0, 7, 1, 1.0, 0.0, 0.0, 0],
	"star_lo": ["star_lo", "UI", -7.0, 6, 1, 0.05, 0.0, 0.0, 0],
	"star_mid": ["star_mid", "UI", -7.0, 6, 1, 0.05, 0.0, 0.0, 0],
	"star_hi": ["star_hi", "UI", -7.0, 6, 1, 0.05, 0.0, 0.0, 0],
	"record_new": ["record_new", "UI", -6.0, 7, 1, 1.0, 0.0, 0.0, 0],
	"loot_tick": ["loot_tick", "UI", -13.0, 2, 2, 0.08, 0.0, 0.5, 0],
	"rewind_whoosh": ["rewind_whoosh", "UI", -7.0, 5, 1, 0.3, 0.0, 0.0, 0],
	"start_swish": ["start_swish", "UI", -10.0, 4, 1, 0.3, 0.0, 0.0, 0],
	"choice_tick": ["choice_tick", "UI", -15.0, 2, 1, 0.3, 0.0, 0.0, 0],
	"guide_step": ["guide_step", "UI", -8.0, 5, 1, 0.4, 0.0, 0.0, 0],
	"guide_skip": ["guide_skip", "UI", -9.0, 4, 1, 0.3, 0.0, 0.0, 0],
	"peek_boop": ["peek_boop", "UI", -22.0, 1, 1, 2.0, 0.04, 1.0, 0],
	# synthesised here at runtime ("@": no file, see _synth_event): the echo-combo sting
	"combo_sting": ["@combo_sting", "UI", -7.0, 7, 1, 0.3, 0.0, 0.0, 0],
	# sound pass 2 (tools/audio/sound_pass2.py, docs/AUDIO.md "Sound pass 2")
	# guard voices (GuardVoice: one set per guard type, each guard its own pitch)
	"bark_idle": ["bark_idle", "Voice", -13.0, 2, 1, 2.0, 0.02, 1.0, 12],
	"bark_sus": ["bark_sus", "Voice", -4.0, 7, 2, 0.4, 0.03, 1.0, 18],
	"bark_hey": ["bark_hey", "Voice", -2.0, 8, 2, 0.4, 0.03, 1.0, 22],
	"bark_search": ["bark_search", "Voice", -8.0, 5, 2, 0.8, 0.03, 1.0, 14],
	"bark_giveup": ["bark_giveup", "Voice", -8.0, 5, 2, 0.8, 0.03, 1.0, 14],
	"bark_gotcha": ["bark_gotcha", "Voice", -4.0, 7, 1, 1.0, 0.03, 1.0, 18],
	"bark_talk": ["bark_talk", "Voice", -9.0, 4, 2, 0.7, 0.03, 1.0, 14],
	"dog_idle": ["dog_idle", "Voice", -13.0, 2, 1, 2.0, 0.02, 1.0, 10],
	"dog_sus": ["dog_sus", "Voice", -5.0, 7, 2, 0.4, 0.03, 1.0, 18],
	"dog_hey": ["dog_hey", "Voice", -3.0, 8, 2, 0.4, 0.03, 1.0, 22],
	"dog_giveup": ["dog_giveup", "Voice", -9.0, 5, 2, 0.8, 0.03, 1.0, 14],
	"dog_gotcha": ["dog_gotcha", "Voice", -5.0, 7, 1, 1.0, 0.03, 1.0, 18],
	"bot_idle": ["bot_idle", "Voice", -15.0, 2, 1, 2.0, 0.02, 1.0, 10],
	"bot_sus": ["bot_sus", "Voice", -7.0, 7, 2, 0.4, 0.02, 1.0, 16],
	"bot_hey": ["bot_hey", "Voice", -5.0, 8, 2, 0.4, 0.02, 1.0, 20],
	"bot_search": ["bot_search", "Voice", -11.0, 5, 2, 0.8, 0.02, 1.0, 12],
	"bot_giveup": ["bot_giveup", "Voice", -11.0, 5, 2, 0.8, 0.02, 1.0, 12],
	"owl_idle": ["owl_idle", "Voice", -12.0, 2, 1, 2.0, 0.02, 1.0, 14],
	"owl_sus": ["owl_sus", "Voice", -5.0, 7, 2, 0.4, 0.03, 1.0, 18],
	"owl_hey": ["owl_hey", "Voice", -3.0, 8, 2, 0.4, 0.03, 1.0, 22],
	"cat_idle": ["cat_idle", "Voice", -13.0, 2, 1, 2.0, 0.03, 1.0, 12],
	"cat_sus": ["cat_sus", "Voice", -6.0, 7, 2, 0.4, 0.04, 1.0, 18],
	"cat_hey": ["cat_hey", "Voice", -3.0, 8, 2, 0.4, 0.03, 1.0, 22],
	"meow": ["meow", "Voice", -4.0, 7, 1, 0.5, 0.04, 1.0, 20],
	"purr": ["purr", "Voice", -10.0, 4, 1, 1.0, 0.03, 1.0, 10],
	"pointer": ["pointer", "World", -8.0, 5, 2, 0.2, 0.02, 1.0, 12],
	# footsteps by floor: guards' boots, pups' paws; the crew's tiptoe, sprint patter, goo
	"gstep_carpet": ["gstep_carpet", "World", -15.0, 1, 4, 0.05, 0.06, 2.0, 9],
	"gstep_marble": ["gstep_marble", "World", -14.0, 1, 4, 0.05, 0.06, 2.0, 9],
	"gstep_wood": ["gstep_wood", "World", -14.0, 1, 4, 0.05, 0.06, 2.0, 9],
	"gstep_metal": ["gstep_metal", "World", -14.0, 1, 4, 0.05, 0.06, 2.0, 9],
	"gstep_concrete": ["gstep_concrete", "World", -14.0, 1, 4, 0.05, 0.06, 2.0, 9],
	"step_paw": ["step_paw", "World", -17.0, 1, 3, 0.05, 0.08, 2.0, 7],
	"cstep_carpet": ["step_carpet", "World", -15.0, 1, 3, 0.05, 0.07, 2.0, 8],
	"cstep_marble": ["step_marble", "World", -17.0, 1, 3, 0.05, 0.07, 2.0, 8],
	"cstep_wood": ["step_wood", "World", -17.0, 1, 3, 0.05, 0.07, 2.0, 8],
	"cstep_metal": ["step_metal", "World", -16.0, 1, 3, 0.05, 0.07, 2.0, 8],
	"cstep_concrete": ["step_concrete", "World", -17.0, 1, 3, 0.05, 0.07, 2.0, 8],
	"step_tiptoe": ["step_tiptoe", "World", -20.0, 0, 2, 0.05, 0.08, 2.0, 0],
	"step_run": ["step_run", "World", -17.0, 1, 2, 0.05, 0.08, 2.0, 0],
	"step_goo": ["step_goo", "World", -12.0, 2, 2, 0.08, 0.06, 1.5, 0],
	# far-off one-shots over the beds (Ambience slider): the city outside, and each building's own
	"amb1_siren": ["amb1_siren", "Ambience", 3.0, 1, 1, 6.0, 0.06, 1.5, 40],
	"amb1_dog": ["amb1_dog", "Ambience", 3.0, 1, 1, 6.0, 0.08, 1.5, 40],
	"amb1_car": ["amb1_car", "Ambience", 2.0, 1, 1, 6.0, 0.08, 1.5, 40],
	"amb1_chime": ["amb1_chime", "Ambience", 2.0, 1, 1, 6.0, 0.0, 1.0, 40],
	"amb1_creak": ["amb1_creak", "Ambience", 2.0, 1, 1, 6.0, 0.08, 1.5, 40],
	"amb1_pipe": ["amb1_pipe", "Ambience", 1.0, 1, 1, 6.0, 0.08, 1.5, 40],
	"amb1_phone": ["amb1_phone", "Ambience", 0.0, 1, 1, 6.0, 0.02, 1.0, 40],
	"amb1_slots": ["amb1_slots", "Ambience", 2.0, 1, 1, 6.0, 0.04, 1.5, 40],
	"amb1_horn": ["amb1_horn", "Ambience", 2.0, 1, 1, 6.0, 0.03, 1.0, 40],
	"amb1_gull": ["amb1_gull", "Ambience", 2.0, 1, 1, 6.0, 0.08, 1.5, 40],
	"amb1_buoy": ["amb1_buoy", "Ambience", 1.0, 1, 1, 6.0, 0.03, 1.0, 40],
	# loot, gadgets, echoes
	"loot_sparkle": ["loot_sparkle", "UI", -9.0, 5, 1, 0.15, 0.0, 0.5, 0],
	"kaching": ["kaching", "UI", -8.0, 6, 2, 0.25, 0.0, 0.5, 0],
	"smoke_hiss": ["smoke_hiss", "World", -6.0, 5, 2, 0.2, 0.05, 1.0, 16],
	"wedge": ["wedge", "World", -6.0, 5, 2, 0.2, 0.05, 1.0, 12],
	"cam_stick": ["cam_stick", "World", -7.0, 5, 2, 0.2, 0.03, 1.0, 12],
	"decoy_land": ["decoy_land", "World", -6.0, 5, 2, 0.2, 0.05, 1.0, 16],
	"echo_whoosh": ["echo_whoosh", "Ghost", -10.0, 3, 3, 0.05, 0.04, 1.0, 20],
}

## Sound pass 2's events (tools/audio/sound_pass2.py; tests/sound_pass2_test.gd).
const PASS2_EVENTS := ["bark_idle", "bark_sus", "bark_hey", "bark_search", "bark_giveup", "bark_gotcha", "bark_talk",
	"dog_idle", "dog_sus", "dog_hey", "dog_giveup", "dog_gotcha", "bot_idle", "bot_sus", "bot_hey", "bot_search",
	"bot_giveup", "owl_idle", "owl_sus", "owl_hey", "gstep_carpet", "gstep_marble", "gstep_wood", "gstep_metal",
	"gstep_concrete", "step_paw", "step_tiptoe", "step_run", "step_goo", "amb1_siren", "amb1_dog", "amb1_car", "amb1_chime",
	"amb1_creak", "amb1_pipe", "amb1_phone", "amb1_slots", "amb1_horn", "amb1_gull", "amb1_buoy", "loot_sparkle",
	"kaching", "smoke_hiss", "wedge", "cam_stick", "decoy_land", "echo_whoosh",
	"cat_idle", "cat_sus", "cat_hey", "meow", "purr", "pointer"]
## Far-off one-shots per heist theme (over its bed, every AMB_EVERY s or so), plus the city's.
const AMB_SHOTS := {"museum": ["amb1_chime", "amb1_creak", "amb1_pipe"], "bank": ["amb1_phone", "amb1_pipe", "amb1_chime"],
	"casino": ["amb1_slots", "amb1_pipe", "amb1_slots"], "docks": ["amb1_horn", "amb1_gull", "amb1_buoy", "amb1_creak"]}
const CITY_SHOTS := ["amb1_siren", "amb1_dog", "amb1_car"]
const AMB_EVERY := Vector2(9.0, 22.0)     # s between two far-off sounds (random in this range)
const AMB_FAR := 10.0                     # tiles away they are placed (panned, rolled off)
## The city at night through the doors (amb/amb_city, in the browser's heist music pack): louder
## near the way out. dB far / at the door.
const CITY_DB := Vector2(-15.0, -7.0)
const CITY_NEAR := 12.0                   # tiles from an exit where it starts to rise
## The crew's gaits (m/s, game._update_bob's speed): below SNEAK_MPS a step tiptoes.
const SNEAK_MPS := 2.6
const RUN_MPS := 4.6


## The run's floors -> what a landing sounds like (after a climb, a vent leg-up, a grapple).
static func land_for(floor: String) -> String:
	return {"carpet": "land_soft", "metal": "land_metal"}.get(floor, "land_hard")


## The crew's positional footstep on a floor (teammates; StealthFx.floor_kind names).
static func crew_step(floor: String) -> String:
	return "cstep_" + ("marble" if floor == "tile" else floor)


## The pick-up sparkle's pitch for a valuable worth `value`: a diamond (250) about as written,
## a gold bar (400) a tone up, the money bag (1000) a fourth-and-a-bit up.
static func value_pitch(value: int) -> float:
	return clampf(0.84 + 0.13 * log(maxf(float(value), 50.0) / 100.0) / log(2.0), 0.8, 1.35)


## The far-off one-shots a theme draws from.
static func amb_shots(theme: String) -> Array:
	return (AMB_SHOTS.get(theme, AMB_SHOTS["bank"]) as Array) + CITY_SHOTS

## Events that pull the score down a little while they ring (dB, seconds), off the Sting bus:
## the combo sting is a flat voice (it never cuts a stinger off), with a short soft duck.
const SOFT_DUCK := {"combo_sting": [4.0, 0.6]}

## The newer features' sounds (tools/audio/feature_sfx.py; tests/sound_pass_test.gd).
const FEATURE_EVENTS := ["trophy_new", "trophy_card", "hat_on", "wear_on", "ping_here", "ping_guard", "ping_loot",
	"ping_door", "note_drop", "note_bounce", "echo_warn", "ready_step", "ready_on", "count_beep", "ready_go", "star_lo",
	"star_mid", "star_hi", "record_new", "loot_tick", "rewind_whoosh", "start_swish", "choice_tick", "guide_step",
	"guide_skip", "peek_boop"]
## A pin's context (ping.gd CTX_*: Here, Guard, Loot, Door) -> its sound.
const PING_CTX := ["ping_here", "ping_guard", "ping_loot", "ping_door"]
## The results card's stars, rising one step per star.
const STAR_POPS := ["star_lo", "star_mid", "star_hi"]


## The sound of star `i` (0..2) popping in on the results card, for the met goals `mask`:
## the 1st, 2nd, 3rd star met rises lo, mid, hi (whichever goals they are).
static func star_pop(mask: int, i: int) -> String:
	var n := 0
	for k in i + 1:
		n += (mask >> k) & 1
	return STAR_POPS[clampi(n - 1, 0, STAR_POPS.size() - 1)]

## How far each stinger pulls the score down (dB); the rest duck 10 dB.
const STING_DUCK := {"near_miss": 4.0, "vault": 7.0}

## Extra sounds an event brings along: [event, chance, delay s]
const LAYERS := {
	"grab": [["crew_yay", 0.35, 0.12]],
	"ping": [["crew_hey", 1.0, 0.0]],
	"cuffs": [["crew_eep", 1.0, 0.05]],
	"win": [["crew_cheer", 1.0, 0.5]],
	"fail": [["crew_oops", 1.0, 0.2]],
	"climb": [["crew_huff", 0.5, 0.1]],
	"alarm": [["spotted", 1.0, 0.0]],
	"code_bad": [["crew_hmm", 0.4, 0.3]],
	"door": [["creak", 0.35, 0.06]],
	"shove": [["stumble", 1.0, 0.1]],
	"triumph": [["crew_cheer", 1.0, 0.9]],
	"land_heavy": [["land_hard", 0.6, 0.0]],
}

## The menus' generic names (game._play_ui) mapped onto the interface set.
const UI_ALIAS := {"lever": "ui_move", "button": "ui_select", "drop": "ui_error", "unlock": "ui_confirm",
	"rattle": "ui_buzz"}

const SURFACE := {"museum": "step_wood", "bank": "step_marble", "casino": "step_carpet", "docks": "step_concrete"}
const LOOPS := ["music/title", "music/lounge", "music/briefing", "amb/", "sfx/loop_"]
const THEMES := ["museum", "bank", "casino", "docks"]
const SEAT_PITCH := {"A": 1.0, "B": 1.12, "C": 0.9, "D": 1.22, "E": 0.82, "F": 1.32}

# game.State values (scripts/game.gd), mirrored to avoid a cyclic preload
const S_TITLE := 0
const S_LOBBY := 1
const S_BRIEFING := 2
const S_PLAYING := 3
const S_REWIND := 4
const S_FAILED := 5
const S_WON := 6
const S_OUT := 7

var game: Node            # the game (our parent); null in tests
var muted := false
var _music_on := true
var _streams := {}        # the story intro's sounds: runtime foley + recorded hits (see the bottom)
var _bank := {}           # file -> Array of AudioStream
var _last := {}           # event -> time last played
var _pool: Array = []     # positional voices: {"p": AudioStreamPlayer2D, "ev", "pr", "t", "pos", "db"}
var _flat: Array = []     # non-positional voices: {"p": AudioStreamPlayer, "ev", "pr", "t"}
var _listener: AudioListener2D
var _rng := RandomNumberGenerator.new()
var _delayed: Array = []  # [time, event, pos or null, pitch]
var _t := 0.0

# listener (local player): sim position, right vector, crawling
var _lpos := Vector2.ZERO
var _lright := Vector2.RIGHT
var _lhas := false
var _in_vent := false

# score
var _slots: Array = []    # two music players for crossfades: {"p", "cue", "db", "to", "rate", "stems", "quiet"}
var _cue := ""
var _sting: AudioStreamPlayer
var _duck_db := 0.0
var _duck_until := 0.0
var _duck_depth := 0.0
var _layers := [1.0, 0.0, 0.0]     # heist layer gains (linear)
var _layer_to := [1.0, 0.0, 0.0]
var _intensity := 0
var _pending := -1
var _tension_until := 0.0
var _last_beat := -1
var _pending_at := 0.0
var _prev_state := -1
var _state_at := 0.0

# beds and loops
var _amb: Array = []      # two players: {"p", "name", "to"}
var _amb_name := ""
var _siren_far: AudioStreamPlayer2D
var _siren_near: AudioStreamPlayer2D
var _laser: AudioStreamPlayer2D
var _servo: AudioStreamPlayer2D
var _laser_pos := Vector2.ZERO
var _servo_pos := Vector2.ZERO
var _theme := ""
var _gpos := {}           # guard / echo index -> [last position, distance walked since a step]

# interactive (see the header): signals, stems, filters, the world grid
const STEMS := ["calm", "tension", "chase", "stalk", "groove", "lift"]
## A phone (the browser demo, docs/WEB_DEMO.md "Phone score: six stems, only the audible ones
## decoded"): every stem of an AudioStreamSynchronized is decoded and mixed all the time, silent
## or not, on the page's thread in the browser (six Vorbis stems were ~10 % of the thread on a
## mid-range CPU). There the heist cue plays its stems on separate players instead (split_stems):
## the calm stem is the slot's own player and the clock; every other stem's player runs only
## while that stem is heard. It starts at the calm player's position when its level begins to
## rise (from silence: no click) and stops once it has been silent for STEM_REST. Usually one or
## two stems decode, at most five (a chase with the loot and the getaway). Same notes, same
## levels: the gains are the ones the synchronized stream gets elsewhere.
var split_stems := false
const STEM_QUIET := 0.003     # linear (-50 dB): a stem this quiet, and heading there, is silent
const STEM_REST := 1.0        # s silent before its player stops (a level that flickers keeps it)
## At most this many stems decode at once (the calm one included): the loudest win. Only a chase
## with the loot near the exit wants five (calm, tension, chase, groove, lift); the quietest of
## the extras (the groove, at 75 % there) then bows out over a beat. The old three-stem phone
## score decoded three all the time; this is one more at the peak, one or two most of the time.
const STEM_MAX := 4
const BPM := {"museum": 96.0, "bank": 104.0, "casino": 112.0, "docks": 100.0}
var dynamic := true       # Settings > Audio > Dynamic music
var ghosts_on := true     # Settings > Audio > Echo ghost sounds
var sig := {"sus": 0.0, "alerted": 0, "near": 0.0, "carry": 0.0, "escape": 0.0, "left": 99.0, "police": 0.0,
	"section": 0, "spotted": false}
## Adaptive tension 0..1 (docs/AUDIO.md "Tension"): one smoothed level the score leans on. It rises
## quickly with the guards' suspicion (a "?" filling, a guard looking), jumps to 1 on a spot or
## the alarm, and eases back down over a few seconds once they settle (presentation only).
var tension := 0.0
var _tension_db := 0.0
const TENSION_RISE := 1.6      # per second (0 -> 1 in ~0.6 s)
const TENSION_FALL := 0.22     # per second (1 -> 0 in ~4.5 s: the band settles back gently)
var transitions: Array = []   # [time, playback s, distance to the nearest bar line s, from, to] (tests, logs)
var log_transitions := false
var fired := {}
var _cue_t := 0.0
var _full := false        # the parent is the real game (views, prog, ghosts): checked once
var _live: Array = []     # positional voices started and maybe still playing (re-placed each frame)
var _lat_t := -99.0
var _latency := 0.0
var _bpm_v := 104.0
var _crew_t := 0.0
var _headless := DisplayServer.get_name() == "headless"              # event -> times started (tests)  # --audio-log: print every section change against the beat grid
var world: AudioWorld
var _world_lv = null
var _sig_t := 0.0
var _occ_t := 0.0
var _last_bar := -1
var _beat_n := 0
var _cuts := {"Music": 20000.0, "World": 20000.0, "Ambience": 20000.0}
var _filter_db := 0.0
var _lcell := Vector2i(-999, -999)
var _room_amb: Array = []     # two players: {"p", "name", "db", "to"}
var _room_name := ""
var _room_want := ""
var _room_db := 0.0
var _lvent := false
var _scan_t := 0.0
var _laser_d := 1e9
var _servo_d := 1e9
var _cam_period := 240.0
var _vw := 1152.0
var _exit_pos := Vector2.ZERO
var _hold: AudioStreamPlayer
var _hold_k := -1.0
var _pick_next := 0.0
var _wheel_was := false
var _wheel_pick := -2
var _throw_at := -10.0
var _push_was := 0.0
var _cuffed_was := {}
var _done_was := {}
var _held_was := {}
var _charges_was := {}
var _sus_was := {}
var _sus_peak := {}
var _vault_done := false
var _vault_door = null
var _hot := false          # the police came this loop (the escape gets the triumphant win)
var _heavy := false        # the local player carries something heavy (footsteps)
var _sweet := 0.0          # lockpick: closeness to the sweet spot (0..1)
# sound pass 2
var voice := GuardVoice.new()     # the guards' barks (presentation only)
var _bark_gap := ""      # the next _fire is guard r[6]'s danger bark: its gap key
var _voice_t := 0.0
var _city: AudioStreamPlayer2D
var _city_try := 0.0
var _amb_next := 0.0
var _gseen := -1           # the last sim tick the gadget watcher looked at
var _wedged := {}          # door index -> wedged
var _climb_was := {}       # crew index -> climbing
var _haul_was := -1
var _echo_floor := ""      # the floor under the echo whose step is being played


## Quitting: stop every voice and drop its stream first, so no Ogg / synchronized playback is
## still alive when the tree is torn down (they were reported as leaked at exit).
func shutdown() -> void:
	set_process(false)
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D:
			n.stop()
			n.stream = null
	_delayed.clear()
	_live.clear()
	_bank.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		shutdown()
	if (what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE) and _intro_task >= 0:
		# the intro is still being built on a worker: join it before this node goes away, so the
		# task never calls _note on a freed Sfx
		WorkerThreadPool.wait_for_task_completion(_intro_task)
		_intro_task = -1


func _ready() -> void:
	game = get_parent() if get_parent() != null and "level" in get_parent() else null
	_full = game != null and "views" in game and "prog" in game and "ghosts" in game and "loop_ticks" in game
	_rng.seed = 7
	split_stems = split_stems or phone_web() or "--split-stems" in OS.get_cmdline_user_args()
	if "--web-chase" in OS.get_cmdline_user_args() or "--test-chase" in OS.get_cmdline_user_args():
		_test_chase = 0.0
	if phone_web():
		ring_s = web_ring_s()
	_listener = AudioListener2D.new()
	add_child(_listener)
	_listener.make_current()
	for i in POOL:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 1e7
		p.attenuation = 1.0
		p.bus = "World"
		add_child(p)
		_pool.append({"p": p, "ev": "", "pr": -1, "t": 0.0, "pos": null, "db": 0.0})
	for i in FLAT:
		var p := AudioStreamPlayer.new()
		p.bus = "UI"
		add_child(p)
		_flat.append({"p": p, "ev": "", "pr": -1, "t": 0.0})
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		long_loop(m)
		add_child(m)
		var stems: Array = []
		if split_stems:
			for k in STEMS.size() - 1:
				var sp := AudioStreamPlayer.new()
				sp.bus = "Music"
				sp.volume_db = -80.0
				long_loop(sp)
				add_child(sp)
				stems.append(sp)
		_slots.append({"p": m, "cue": "", "db": -80.0, "to": -80.0, "rate": 40.0, "stems": stems,
			"quiet": [0.0, 0.0, 0.0, 0.0, 0.0], "cap": [1.0, 1.0, 1.0, 1.0, 1.0]})
		var a := AudioStreamPlayer.new()
		a.bus = "Ambience"
		a.volume_db = -80.0
		long_loop(a)
		add_child(a)
		_amb.append({"p": a, "name": "", "db": -80.0, "to": -80.0})
	_sting = AudioStreamPlayer.new()
	_sting.bus = "Music"
	add_child(_sting)
	_siren_far = _loop_player2d("sfx/loop_siren_far", "World")
	_siren_near = _loop_player2d("sfx/loop_siren_near", "World")
	_laser = AudioStreamPlayer2D.new()
	_laser.bus = "World"
	_laser.max_distance = 1e7
	_laser.stream = _load("sfx/loop_laser")[0] if not _load("sfx/loop_laser").is_empty() else null
	_laser.volume_db = -80.0
	add_child(_laser)
	_servo = AudioStreamPlayer2D.new()
	_servo.bus = "World"
	_servo.max_distance = 1e7
	_servo.stream = _load("sfx/loop_servo")[0] if not _load("sfx/loop_servo").is_empty() else null
	_servo.volume_db = -80.0
	add_child(_servo)
	for i in 2:
		var a := AudioStreamPlayer.new()
		a.bus = "Ambience"
		a.volume_db = -80.0
		long_loop(a)
		add_child(a)
		_room_amb.append({"p": a, "name": "", "db": -80.0, "to": -80.0})
	_city = AudioStreamPlayer2D.new()
	_city.bus = "Ambience"
	_city.max_distance = 1e7
	_city.volume_db = -80.0
	add_child(_city)
	_hold = AudioStreamPlayer.new()
	_hold.bus = "UI"
	_hold.volume_db = -80.0
	var hs := _load("sfx/loop_hold")
	_hold.stream = hs[0] if not hs.is_empty() else null
	add_child(_hold)
	log_transitions = "--audio-log" in OS.get_cmdline_user_args() or "--audio-log" in OS.get_cmdline_args()
	if phone_web():
		var hw := _HushWatch.new()
		hw.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(hw)


## Phones (the browser demo on a touch device, docs/WEB_DEMO.md): a long loop (the score, the
## ambience beds) is mixed by the engine as it plays rather than handed to the browser as a Web
## Audio sample. A sample is the whole file decoded at once: a minute of music is ~20 MB of PCM,
## decoded inside the game's memory (a spike that grew its heap from 199 to 239 MB at the first
## title cue) and then kept by the browser for as long as the stream is cached. Short sounds
## stay samples. Elsewhere this changes nothing (streaming is the default off the web).
static func long_loop(p: AudioStreamPlayer) -> void:
	if Touch.on and OS.has_feature("web"):
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM


## Phones: the streamed mix (Sfx.long_loop) is fed from the game's thread, so a frame longer
## than the browser's audio buffer empties it and the music cuts out mid-note. Three layers:
##  1. the buffer is ~0.68 s on a phone (audio/driver/output_latency.phone=600 -> 32768 frames;
##     50 ms elsewhere on the web): ordinary slow frames, and most single stalls, never empty it.
##  2. hush(): before a known long synchronous step (a level build: LoadCurtain.cover; the
##     intro handing over to the title, whose 3D backdrop then draws for the first time) the
##     engine's whole mixed output (the music and ambience; short sounds are Web Audio samples
##     and aren't in it) fades to silence on the browser's audio thread (window.echoDuck,
##     packaging/web/shell.html): the fade stays smooth while the game's thread is busy, and
##     the gap that follows lands in silence.
##     A loop's start and end too (game.start_turn, the rewind): the cue changes there anyway
##     (briefing -> heist, heist -> silence), so the new cue simply fades in once play is steady.
##  3. a frame that took most of the buffer (HUSH_HITCH: a shader compile, the first rewind)
##     hushes too: such stalls come in bursts, and the rest of the burst then lands in silence.
## Either way the mix fades back in once frames have been steady for HUSH_STEADY (or after
## HUSH_MAX at most). A heist build holds it down until its briefing is up (hush(true, true)
## in game.load_level, unhold() in game._show_briefing): the briefing's first frames stall
## again a second or two after the build. Elsewhere (desktop, the desktop browser) none of
## this runs.
const HUSH_OUT := 0.15        # s: the fade out (the buffer still holds ~0.68 s: it ends in time)
const HUSH_IN := 0.8          # s: the fade back in
const HUSH_HITCH := 500       # ms: a frame this long hushes (the buffer is ~680 ms; ~340 until 2026-12-26)
const HUSH_STEADY := 700      # ms of frames under HUSH_FRAME before it comes back
const HUSH_STEADY_HELD := 1500   # ms: the same after a heist build (its briefing stalls once more)
const HUSH_FRAME := 100       # ms
const HUSH_MAX := 6000        # ms: back regardless (a phone that never gets steady)
const HUSH_HOLD_MAX := 10000  # ms: a held hush (a build waiting for its briefing) at most
static var hushed := false
static var _held := false
static var _was_held := false
static var _hush_at := 0
static var _steady_ms := 0
static var _last_ms := 0


static func phone_web() -> bool:
	return Touch.on and OS.has_feature("web")


## Fades the streamed mix out now; it comes back by itself once frames are steady again.
## (A long frame, _hush_frame, doesn't restart the HUSH_MAX clock: a phone that never gets
## steady still hears its music most of the time.)
static func hush(known := true, hold := false) -> void:
	if not phone_web():
		return
	_held = _held or hold
	if known or not hushed:
		_hush_at = Time.get_ticks_msec()
	_steady_ms = 0
	if not hushed:
		hushed = true
		_web_fade(true, HUSH_OUT)


## The held hush (a heist build) may end: back once frames are steady.
static func unhold() -> void:
	if _held:
		_held = false
		_was_held = true
		_hush_at = Time.get_ticks_msec()
		_steady_ms = 0


static func _web_fade(out: bool, secs: float) -> void:
	JavaScriptBridge.eval("window.echoDuck && window.echoDuck(%s, %.2f)" % ["true" if out else "false", secs], true)


## Every frame on a phone (a child node that runs while paused, _ready): long frames hush,
## steady ones bring the music back.
static func _hush_frame() -> void:
	var now := Time.get_ticks_msec()
	var dt := now - _last_ms if _last_ms > 0 else 0
	_last_ms = now
	if dt >= HUSH_HITCH:
		hush(false)
		return
	if not hushed:
		return
	_steady_ms = _steady_ms + dt if dt < HUSH_FRAME else 0
	if _held:
		if now - _hush_at < HUSH_HOLD_MAX:
			return
		_held = false
		_was_held = true
	if _steady_ms >= (HUSH_STEADY_HELD if _was_held else HUSH_STEADY) or now - _hush_at >= HUSH_MAX:
		hushed = false
		_was_held = false
		_web_fade(false, HUSH_IN)


class _HushWatch extends Node:
	func _process(_delta: float) -> void:
		Sfx._hush_frame()


func _loop_player2d(file: String, bus: String) -> AudioStreamPlayer2D:
	var p := AudioStreamPlayer2D.new()
	p.bus = bus
	p.max_distance = 1e7
	p.volume_db = -80.0
	var s := _load(file)
	p.stream = s[0] if not s.is_empty() else null
	add_child(p)
	return p


func _loop_player(file: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.volume_db = -80.0
	var s := _load(file)
	p.stream = s[0] if not s.is_empty() else null
	add_child(p)
	return p


# ---------------------------------------------------------------- streams

## The variations of a file stem: "door" -> sfx/door_1.ogg .. door_N.ogg (or sfx/door.ogg).
func _load(file: String) -> Array:
	if _bank.has(file):
		return _bank[file]
	if file.begins_with("@"):          # synthesised in code, built once and kept (no file)
		_bank[file] = _synth_event(file.substr(1))
		return _bank[file]
	var out: Array = []
	var base := DIR + (file if "/" in file else "sfx/" + file)
	if ResourceLoader.exists(base + ".ogg"):
		out.append(load(base + ".ogg"))
	else:
		for i in range(1, 9):
			if not ResourceLoader.exists("%s_%d.ogg" % [base, i]):
				break
			out.append(load("%s_%d.ogg" % [base, i]))
	for s in out:
		if s is AudioStreamOggVorbis:
			s.loop = is_loop(file)
	if out.is_empty() and WebBoot.music_pending():
		return out     # (the browser's heist music pack is still downloading: asked again later, not remembered as missing)
	_bank[file] = out
	return out


## The browser's heist music pack was just mounted (scripts/web_boot.gd, from game.gd): files that
## were missing are looked up again, and the score, the bed and the room bed that wanted one of
## them start now (a heist that began before the pack arrived gets its music mid-way).
func music_pack_loaded() -> void:
	for k in _bank.keys():
		if (_bank[k] as Array).is_empty():
			_bank.erase(k)
	if _cue != "" and not _slots.any(func(sl: Dictionary) -> bool: return sl["cue"] == _cue):
		_cue = ""
	if _amb_name != "" and not _amb.any(func(a: Dictionary) -> bool: return a["name"] == _amb_name):
		_amb_name = ""
	if _room_name != "" and not _room_amb.any(func(a: Dictionary) -> bool: return a["name"] == _room_name):
		_room_name = ""


static func is_loop(file: String) -> bool:
	for k in LOOPS:
		if file.begins_with(k):
			return true
	return file.begins_with("music/") and not file.begins_with("music/sting_")


## Every file an event can play (tests).
static func event_files(ev: String) -> Array:
	return [EVENTS[ev][0]]


func streams_of(ev: String) -> Array:
	if ev == "step" or ev == "step_echo":
		if ev == "step_echo" and _echo_floor != "":
			return _load(StealthFx.STEP_SOUND.get(_echo_floor, "step_wood"))
		return _load(SURFACE.get(_theme, "step_wood"))
	return _load(EVENTS[ev][0]) if EVENTS.has(ev) else []


# ---------------------------------------------------------------- playing

## Non-positional (menus, HUD, the local player). `bus` "UI" maps the menus' generic names.
func play(name: String, vol_db := 0.0, pitch := 1.0, bus := "") -> void:
	if muted:
		return
	if bus == "UI" and UI_ALIAS.has(name):
		name = "ui_back" if name == "button" and pitch < 1.0 else UI_ALIAS[name]
		pitch = 1.0
		vol_db = 0.0
	_fire(name, null, vol_db, pitch)


## From the sim: a sound at a sim position (pixels). Distance and pan come from the listener.
func play_at(name: String, pos: Vector2, vol_db := 0.0, pitch := 1.0) -> void:
	if muted:
		return
	_fire(name, pos, vol_db, pitch)


## Would a sim sound `name` at `pos` be heard here (within its range of the listener)? Muted or
## not: Settings > Sound captions only shows what would play (game.gd).
func audible(name: String, pos) -> bool:
	if pos == null or not _lhas or not EVENTS.has(name):
		return true
	var range_t: float = EVENTS[name][8]
	return range_t <= 0.0 or (pos as Vector2).distance_to(_lpos) / 32.0 <= range_t


## The local player's footstep by the floor under them (carpet, metal, tile, wood, concrete:
## StealthFx.floor_kind), or the heist's usual floor.
func _surface_here() -> String:
	var h = game.get("heist") if game != null else null
	if h != null and h.get("stealth_fx") != null and h.stealth_fx != null and game.has_method("local_view"):
		var me = game.local_view().actor
		if me != null:
			return h.stealth_fx.step_sound(me.position)
	return SURFACE.get(_theme, "step_wood")


func _fire(name: String, pos, vol_db: float, pitch: float) -> void:
	var gap_key := _bark_gap  # a warning cue (a guard's "Hm?" / "Hey!"): its repeat gap is per
	_bark_gap = ""            # guard, so one guard's bark never silences another's
	if gap_key != "" and EVENTS.has(name) and _t - float(_last.get(gap_key, -99.0)) < float(EVENTS[name][5]):
		return
	if name == "step":
		name = "step_metal" if _in_vent else _surface_here()
		if _heavy:          # the loot's weight: a deeper, heavier step with a thud under it
			pitch *= 0.93
			vol_db += 2.0
			_fire("step_heavy", null, 0.0, 1.0)
		var me = _local_actor()
		if me != null:
			var mps: float = (me.vel as Vector2).length() * 60.0 * Heist3D.S
			if me.sprinting or mps >= RUN_MPS:
				_fire("step_run", null, 0.0, 1.0)         # a quick pitter-patter under the stride
			elif mps < SNEAK_MPS:
				vol_db -= 7.0                             # sneaking: soft, on the toes
				pitch *= 1.1
				_fire("step_tiptoe", null, 0.0, 1.0)
			if _in_goo(me.position):
				_fire("step_goo", null, 0.0, 1.0)
	elif name == "huh" and pos != null and game != null and game.level != null:
		var gi := GuardVoice.guard_at(game.level, pos)    # a guard's "Hm?": in his own voice
		gap_key = "huh#%d" % gi
		if _t - float(_last.get(gap_key, -99.0)) < float(EVENTS["huh"][5]) or not audible("huh", pos):
			return
		_last[gap_key] = _t
		if gi >= 0:
			var r := voice.say(game.level, gi, "sus", _t)
			if not r.is_empty() and EVENTS.has(String(r[0])):
				name = r[0]
				pitch *= float(r[1])
				_caption_bark(r, pos)
			else:
				# no voice for it (or none it could use): the plain "Huh?" still warns you,
				# captioned in the species' own words
				var ty := GuardTypes.type_of(game.level.guards[gi])
				_caption_bark(["huh", 1.0, "huh", GuardVoice.words_for(ty, "sus")], pos)
	elif name == "land":
		name = {"casino": "land_soft", "docks": "land_metal"}.get(_theme, "land_hard")
	elif name == "win" and _hot:
		name = "triumph"    # the escape with the police on your tail
	elif name == "alarm":
		_delayed.append([_t + 0.2, "crew_gasp", null, 1.0])     # the crew gasps under the bell
	var bus_over := ""
	if pos != null and game != null and _ghostable(name) and (name == "step_echo" or _from_ghost(pos)):
		if not ghosts_on:
			if name == "step_echo":
				return
		else:
			bus_over = "Ghost"     # an echo did it: a faint ghost from the timeline
			vol_db -= 3.0 if name != "step_echo" else -4.0
			if name != "step_echo" and _rng.randf() < 0.5:
				_fire("ghost_swell", pos, 0.0, 1.0)
	if not EVENTS.has(name):
		_play_synth(name, vol_db, pitch)      # the intro's synthesised sounds
		return
	var e: Array = EVENTS[name]
	if gap_key == "" and _t - float(_last.get(name, -99.0)) < float(e[5]):
		return
	var range_t: float = e[8]
	if pos != null and range_t <= 0.0 and name.begins_with("crew_"):
		range_t = 24.0      # a teammate's voice: placed where they stand
	if pos != null and range_t > 0.0 and _lhas and (pos as Vector2).distance_to(_lpos) / 32.0 > range_t:
		return     # out of earshot
	var ss := streams_of(name)
	if ss.is_empty():
		return
	_last[name] = _t
	if gap_key != "":
		_last[gap_key] = _t
	fired[name] = int(fired.get(name, 0)) + 1
	var db: float = e[2] + vol_db + _rng.randf_range(-e[7], e[7])
	var pit: float = pitch * (1.0 + _rng.randf_range(-e[6], e[6]))
	var st: AudioStream = ss[_rng.randi() % ss.size()]
	if e[1] == "Sting":
		_play_sting(st, db, float(STING_DUCK.get(name, 10.0)))
	elif pos != null and range_t > 0.0:
		_voice(name, e, st, db, pit, pos, range_t, bus_over)
	else:
		_voice_flat(name, e, st, db, pit)
	if SOFT_DUCK.has(name):
		_duck(float(SOFT_DUCK[name][0]), float(SOFT_DUCK[name][1]))
	for l in LAYERS.get(name, []):
		if _rng.randf() < float(l[1]):
			if float(l[2]) <= 0.0:
				_fire(l[0], pos, 0.0, pitch if String(l[0]).begins_with("crew_") else 1.0)
			else:
				_delayed.append([_t + float(l[2]), l[0], pos, pitch if String(l[0]).begins_with("crew_") else 1.0])


## Distance roll-off: inverse distance from 1.5 tiles, then a soft fade to silence at the range.
static func _rolloff(d: float, range_t: float) -> float:
	var db := -20.0 * log(maxf(d, 1.5) / 1.5) / log(10.0) * 0.85
	var edge := clampf((range_t - d) / (range_t * 0.25), 0.0, 1.0)
	return db + linear_to_db(maxf(edge, 0.001))


func _steal(list: Array, ev: String, pr: int, cap: int):
	var same: Array = list.filter(func(v): return v["ev"] == ev and v["p"].playing)
	if same.size() >= cap:
		var oldest = same[0]
		for v in same:
			if v["t"] < oldest["t"]:
				oldest = v
		return oldest
	var best = null
	for v in list:
		if not v["p"].playing:
			return v
		if v["pr"] <= pr and (best == null or v["pr"] < best["pr"] or (v["pr"] == best["pr"] and v["t"] < best["t"])):
			best = v
	return best


func _voice(ev: String, e: Array, st: AudioStream, db: float, pitch: float, pos: Vector2, range_t := -1.0,
		bus := "") -> void:
	var v = _steal(_pool, ev, e[3], e[4])
	if v == null:
		return
	var p: AudioStreamPlayer2D = v["p"]
	p.stop()
	p.stream = st
	v["bus"] = bus if bus != "" else String(e[1])
	v["occ"] = _occlusion(pos) if v["bus"] in ["World", "Voice"] else 0
	p.bus = _occ_bus(v)
	p.pitch_scale = clampf(pitch, 0.25, 4.0)
	v["ev"] = ev
	v["pr"] = e[3]
	v["t"] = _t
	v["pos"] = pos
	v["db"] = db
	v["range"] = range_t if range_t > 0.0 else float(e[8])
	_place(v)
	p.play()
	if not _live.has(v):
		_live.append(v)


func _voice_flat(ev: String, e: Array, st: AudioStream, db: float, pitch: float) -> void:
	var v = _steal(_flat, ev, e[3], e[4])
	if v == null:
		return
	var p: AudioStreamPlayer = v["p"]
	p.stop()
	p.stream = st
	p.bus = e[1]
	p.volume_db = db
	p.pitch_scale = clampf(pitch, 0.25, 4.0)
	v["ev"] = ev
	v["pr"] = e[3]
	v["t"] = _t
	p.play()


## Places a positional voice in listener space: x = pan across the screen, volume by distance.
func _place(v: Dictionary) -> void:
	var p: AudioStreamPlayer2D = v["p"]
	var pos: Vector2 = v["pos"]
	var rel := pos - _lpos
	var d := rel.length()
	var pan := 0.0
	if d > 1.0 and _lhas:
		pan = clampf(rel.dot(_lright) / maxf(d, 40.0), -1.0, 1.0) * 0.8
	p.global_position = _listener.global_position + Vector2(pan * _vw * 0.5, 0.0)
	var g := float(_rolloff(d / 32.0, float(v.get("range", 16.0)))) if _lhas else 0.0
	p.volume_db = float(v["db"]) + g + 3.0 - 4.0 * float(v.get("occ", 0))     # +3: the 2D pan law; -4 dB a wall


func _play_sting(st: AudioStream, db: float, depth := 10.0) -> void:
	_sting.stop()
	_sting.stream = st
	_sting.volume_db = db
	_sting.play()
	_duck(depth, st.get_length() * 0.8 if st.get_length() > 0.0 else 2.0)


## Pulls the score down by `depth` dB for `sec` seconds (stingers, alarms).
func _duck(depth: float, sec: float) -> void:
	_duck_depth = maxf(_duck_depth if _t < _duck_until else 0.0, depth)
	_duck_until = maxf(_duck_until, _t + sec)


func _play_synth(name: String, vol_db: float, pitch: float) -> void:
	if not _streams.has(name):
		return
	var e := ["", "SFX", 0.0, 5, 3, 0.0, 0.0, 0.0, 0]
	_voice_flat(name, e, _oneshot(name), vol_db, pitch)


var _oneshots := {}


## A cue is a one-shot: a looping bed (the film's sirens, rain, drone) fired as a cue plays its
## loop once and ends, instead of wailing on through the rest of the film and the title after it.
func _oneshot(name: String) -> AudioStream:
	var st: AudioStream = _streams[name]
	if not (st is AudioStreamWAV and (st as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED):
		return st
	if not _oneshots.has(name) or _oneshots[name][0] != st:
		var w := (st as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_DISABLED
		_oneshots[name] = [st, w]
	return _oneshots[name][1]


## The film's own sounds (its synthesised foley and recorded hits) still ringing in the shared
## voices: stopped when the film ends, is skipped or is freed (scripts/cinematic.gd).
func stop_intro() -> void:
	for v in _flat:
		var p: AudioStreamPlayer = v["p"]
		if p.playing and (_intro_built.has(v["ev"]) or String(v["ev"]) in RECORDED_INTRO):
			p.stop()
			v["ev"] = ""


## The film's sounds still playing in the shared voices (tests/intro_test.gd).
func intro_voices() -> Array:
	var out: Array = []
	for v in _flat:
		if (v["p"] as AudioStreamPlayer).playing and (_intro_built.has(v["ev"]) or String(v["ev"]) in RECORDED_INTRO):
			out.append(v["ev"])
	return out


## Crew voice for a seat (A-D each have their own pitch).
func crew(kind: String, seat := "A") -> void:
	play("crew_" + kind, 0.0, SEAT_PITCH.get(seat, 1.0))


func music(on: bool) -> void:
	_music_on = on
	if not on:
		for s in _slots:
			s["p"].stop()
			_stop_stems(s)
			s["cue"] = ""
			s["db"] = -80.0
		_cue = ""
		_sting.stop()


func toggle_mute() -> void:
	muted = not muted
	for c in get_children():
		if (c is AudioStreamPlayer or c is AudioStreamPlayer2D) and muted:
			c.stop()
	if muted:
		for s in _slots:
			s["cue"] = ""
		_cue = ""
		for a in _amb:
			a["name"] = ""
		_amb_name = ""


# ---------------------------------------------------------------- every frame

var perf_us := 0          # time spent in _process (tests / --audio-log)
var perf_n := 0
var _perf_print := 0.0


func _process(delta: float) -> void:
	if not WebProf.on:
		_process_body(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_body(delta)
	WebProf.add("sfx", Time.get_ticks_usec() - t0)
	if split_stems:     # (not a time: the average number of extra stem players decoding, as "stems N.NN")
		WebProf.add("stems", stems_playing() * 1000)


func _process_body(delta: float) -> void:
	var t_us := Time.get_ticks_usec()
	_director_frame(delta)
	perf_us += Time.get_ticks_usec() - t_us
	perf_n += 1
	if log_transitions and _t - _perf_print >= 10.0:
		_perf_print = _t
		print("[audio] director: %.1f us / frame over %d frames, %d voices playing" % [float(perf_us) / maxf(1.0, perf_n),
			perf_n, _pool.filter(func(v): return v["p"].playing).size()])
		perf_us = 0
		perf_n = 0


func _director_frame(delta: float) -> void:
	WebProf.mark()
	_t += delta
	if not _preload_q.is_empty() and game.state != S_PLAYING and delta < 0.03:
		_preload_some()
	if not _delayed.is_empty():
		var due := _delayed.filter(func(d): return d[0] <= _t)
		if not due.is_empty():
			_delayed = _delayed.filter(func(d): return d[0] > _t)
			for d in due:
				_fire(d[1], d[2], 0.0, d[3])
	if is_inside_tree() and Engine.get_process_frames() % 30 == 0:
		_vw = get_viewport().get_visible_rect().size.x
	_update_listener()
	if not _live.is_empty():
		var keep: Array = []
		for v in _live:
			if v["p"].playing:
				_place(v)
				keep.append(v)
		_live = keep
	if game == null or muted:
		return
	var st: int = game.state
	if st != _prev_state:
		_on_state(_prev_state, st)
		_prev_state = st
		_state_at = _t
	if game.level != null and game.level != _world_lv:
		_world_lv = game.level
		world = AudioWorld.new(game.level)
		_lcell = Vector2i(-999, -999)
		_vault_door = null
		_preload_level()
	WebProf.lap("s_pre")
	_signals_tick(st)
	WebProf.lap("s_signals")
	_tension_tick(delta, st)
	WebProf.lap("s_tension")
	_update_music(delta, st)
	WebProf.lap("s_music")
	_update_beds(delta, st)
	WebProf.lap("s_beds")
	_update_filters(delta, st)
	WebProf.lap("s_filters")
	_update_occlusion()
	WebProf.lap("s_occl")
	if st == S_PLAYING:
		_update_steps()
		WebProf.lap("s_steps")
		_update_voices()
		WebProf.lap("s_voices")
		_update_interact(delta)
		WebProf.lap("s_interact")
	elif _hold.playing:
		_hold.stop()
		_hold_k = -1.0
	_guide_watch(st)


## The guide (tutorial.gd): a chime each time its tip moves on to something new (a step done).
## Read-only: beat() derives the tip from the game, 10 times a second.
var _guide_seen := {}
var _guide_last := ""
var _guide_t := 0.0
func _guide_watch(st: int) -> void:
	var g = game.get("guide")
	if g == null or not g.active:
		if not _guide_seen.is_empty():
			_guide_seen.clear()
			_guide_last = ""
		return
	if st != S_PLAYING or _t - _guide_t < 0.1:
		return
	_guide_t = _t
	var txt := String(g.beat().get("text", ""))
	if txt == "" or txt == _guide_last:
		return
	if _guide_last != "" and not _guide_seen.has(txt):
		play("guide_step")
	_guide_seen[txt] = true
	_guide_last = txt


func _update_listener() -> void:
	_lhas = false
	if game == null or not _full:
		return
	for v in game.views:
		if v.active and v.actor != null and is_instance_valid(v.actor):
			var b: Basis = v.cam_xform.basis
			var r := Vector2(b.x.x, b.x.z)
			_lright = r.normalized() if r.length() > 0.01 else Vector2.RIGHT
			_lpos = v.actor.position
			_lhas = true
			_in_vent = game.level != null and game.level.crawl.has(v.actor.cell())
			return


func _on_state(from: int, to: int) -> void:
	if game.level != null:
		_theme = String(game.level.def.get("theme", "bank"))
	if to == S_BRIEFING:
		streams_of("combo_sting")      # (synthesised once, here, never mid-heist)
	if to == S_PLAYING and from == S_BRIEFING and not game.ghosts.is_empty():
		play("echo_spawn")
	if to in [S_FAILED, S_OUT] and from == S_PLAYING:
		_delayed.append([_t + (1.2 if to == S_FAILED else 0.2), "fail", null, 1.0])     # after the spotted sting
	_gpos.clear()
	if to == S_PLAYING and _full and game.level != null:     # the echoes step back in: a soft whoosh where each stands
		var n := mini(3, game.ghosts.size())
		for i in n:
			_delayed.append([_t + 0.15 + 0.12 * i, "echo_whoosh", game.ghosts[i].position, 1.0 + 0.06 * i])
	if to == S_PLAYING or to == S_BRIEFING:      # a new loop: nothing heard yet
		voice.reset()
		_gseen = -1
		_wedged.clear()
		_climb_was.clear()
		_haul_was = -1
		_amb_next = _t + _rng.randf_range(4.0, AMB_EVERY.x)
		_hot = false
		_vault_done = false
		_cuffed_was.clear()
		_done_was.clear()
		_held_was.clear()
		_charges_was.clear()
		_sus_was.clear()
		_sus_peak.clear()
		_section_reset()
		sig = {"sus": 0.0, "alerted": 0, "near": 0.0, "carry": 0.0, "escape": 0.0, "left": 99.0, "police": 0.0, "section": 0,
			"spotted": false}
		_tension_until = 0.0
		tension = 0.0
	if to == S_PLAYING and from == S_BRIEFING and _gadgets_left() > 0:
		_delayed.append([_t + 0.9, "gadget_ready", null, 1.0])


# ---------------------------------------------------------------- score

func _want_cue(st: int) -> String:
	if not _music_on or game.intro != null:
		return ""
	var prog = game.prog if _full else null
	if prog != null and prog.hideout != null and (prog.hideout.visible or (game.get("hideout_world") != null and game.hideout_world.active)):
		return "lounge"
	match st:
		S_TITLE, S_LOBBY:
			return "title"
		S_BRIEFING:
			return "briefing"
		S_PLAYING:
			return "heist_" + (_theme if _theme in THEMES else "bank")
		S_REWIND:
			return ""
	# won / failed / out of loops: let the stinger ring, then the lounge under the receipt
	return "lounge" if _t - _state_at > 4.5 and not _sting.playing else ""


func _cue_stream(cue: String) -> AudioStream:
	if cue.begins_with("heist_"):
		var th := cue.substr(6)
		var got := stem_streams(th)
		if got.is_empty():
			return null
		if split_stems:
			return got[0]       # the calm stem; the others go on the slot's stem players
		var sync := AudioStreamSynchronized.new()
		sync.stream_count = got.size()
		for i in got.size():
			sync.set_sync_stream(i, got[i])
			sync.set_sync_stream_volume(i, 0.0 if i == 0 else -80.0)
		return sync
	var s := _load("music/" + cue)
	return s[0] if not s.is_empty() else null


## A new level was built (behind the load curtain): the briefing cue, this theme's stems and its
## ambience beds are read now, not on the frame each first plays (a stream's first load parses
## the whole file: ~30 ms on a laptop's browser for the heist stems, 70-190 ms for a bed or a
## cue, several times that on a phone). _load keeps them (_bank).
func _preload_level() -> void:
	if not _full or not _music_on or game.get("curtain") == null or not game.curtain.is_up():
		return     # (the title's map at start-up: no curtain, and its frames are the boot screen's)
	var th := String(game.level.def.get("theme", "bank"))
	th = th if th in THEMES else "bank"
	_load("music/briefing")
	stem_streams(th)
	_load("amb/amb_" + th)
	_load("amb/amb_vent")
	# the browser: the heist's effects too (a first footstep or door read mid-heist: 25-40 ms),
	# a few a frame through the briefing (_preload_some), each file once a session
	if OS.has_feature("web") and not _effects_queued:
		_effects_queued = true
		var stems: Array = [SURFACE.get(th, "step_wood")]
		for ev: String in EVENTS:
			if EVENTS[ev][1] != "UI" and not EVENTS[ev][0] in stems:
				stems.append(EVENTS[ev][0])
		for f: String in stems:
			if _bank.has(f):
				continue
			var base := DIR + (f if "/" in f else "sfx/" + f)
			if ResourceLoader.exists(base + ".ogg"):
				_preload_q.append(base + ".ogg")
			else:
				for i in range(1, 9):
					if not ResourceLoader.exists("%s_%d.ogg" % [base, i]):
						break
					_preload_q.append("%s_%d.ogg" % [base, i])


var _preload_q: Array = []     # file paths, read one a frame outside play (_preload_some)
var _preloaded: Array = []     # held, so _load's own load() of them is a cache hit
var _effects_queued := false


func _preload_some() -> void:
	_preloaded.append(load(_preload_q.pop_front()))


## A theme's stems in STEMS order (the first three are needed; the ornaments are optional).
func stem_streams(th: String) -> Array:
	var got: Array = []
	for i in STEMS.size():
		var s := _load("music/%s_%s" % [th, STEMS[i]])
		if s.is_empty():
			if i < 3:
				return []
			break
		got.append(s[0])
	return got


## Score level under the effects (the files are -16 LUFS); heist stems default to -5 dB.
const CUE_DB := {"title": -7.0, "lounge": -6.0, "briefing": -6.0}


func _update_music(delta: float, st: int) -> void:
	var want := _want_cue(st)
	if want != _cue:
		_cue = want
		for s in _slots:
			if s["cue"] != "":
				s["to"] = -80.0
				s["rate"] = 45.0 if st == S_REWIND else 40.0     # dB per second
		if want != "":
			var free = _slots[0] if _slots[0]["to"] <= -80.0 and (_slots[0]["cue"] == "" or _slots[0]["db"] < _slots[1]["db"]) else _slots[1]
			var stream := _cue_stream(want)
			if stream != null:
				_stop_stems(free)
				if split_stems and want.begins_with("heist_"):
					var got := stem_streams(want.substr(6))
					for k in free["stems"].size():
						free["stems"][k].stream = got[k + 1] if k + 1 < got.size() else null
				free["p"].stream = stream
				free["p"].volume_db = -40.0
				free["db"] = -40.0 if not want.begins_with("heist_") else -20.0
				free["to"] = CUE_DB.get(want, -5.0)
				free["rate"] = 30.0
				free["cue"] = want
				free["p"].pitch_scale = 1.0
				free["p"].play()
				_cue_t = _t
				_bpm_v = float(BPM.get(want.substr(6), 104.0)) if want.begins_with("heist_") else 104.0
				_section_reset()
	# ducking
	var duck_to := -_duck_depth if _t < _duck_until else 0.0
	if _siren_near.playing:
		duck_to = minf(duck_to, -3.0)
	_duck_db = move_toward(_duck_db, duck_to, delta * (40.0 if duck_to < _duck_db else 6.0))
	# the rewind: the tape slows under the music (pitch dips as it fades)
	var dip := 1.0
	if st == S_REWIND:
		var k := clampf((_t - _state_at) / 1.1, 0.0, 1.0)
		dip = lerpf(1.0, 0.42, k * k)
	for s in _slots:
		s["db"] = move_toward(s["db"], s["to"], delta * s["rate"])
		var p: AudioStreamPlayer = s["p"]
		var vol: float = s["db"] + _duck_db + _filter_db + (_tension_db if s["cue"].begins_with("heist_") else 0.0)
		var split: bool = split_stems and s["cue"].begins_with("heist_")
		if p.volume_db != vol and not split:
			p.volume_db = vol
		if p.playing and (st == S_REWIND or p.pitch_scale != 1.0) and s["to"] <= -80.0:
			p.pitch_scale = dip
		if s["to"] <= -80.0 and s["db"] <= -79.0 and p.playing:
			p.stop()
			_stop_stems(s)
			s["cue"] = ""
		if s["cue"].begins_with("heist_") and p.playing:
			_update_layers(delta, p)
			if split:
				_split_mix(s, vol, delta)


var _set_layers := [-1.0, -1.0, -1.0, -1.0, -1.0, -1.0]


func _section_reset() -> void:
	_tick_beat = -1
	_set_layers = [-1.0, -1.0, -1.0, -1.0, -1.0, -1.0]
	_layers = [1.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	_layer_to = [1.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	_intensity = 0
	_pending = -1
	_last_bar = -1
	_last_beat = -1


## Where the music is, in seconds into the cue: the mixer's position plus the time since its last
## mix, less the output latency (Godot's recipe for syncing to audio). Headless (the dummy driver
## barely advances) a free-running clock from the cue's start stands in.
func _music_pos(p: AudioStreamPlayer) -> float:
	if _headless:
		var ln := p.stream.get_length() if p.stream != null else 0.0
		return fmod(_t - _cue_t, ln) if ln > 0.0 else _t - _cue_t
	if _t - _lat_t > 2.0:
		_lat_t = _t
		_latency = AudioServer.get_output_latency()
	return maxf(0.0, p.get_playback_position() + AudioServer.get_time_since_last_mix() - _latency)




## (--audio-log) true once when an extra stem starts to rise on this beat.
func want_stem_up(i: int, _b: int) -> bool:
	var up: bool = float(_layer_to[i]) < 0.05 and _stem_target(i) > 0.05
	return up


func _stem_target(i: int) -> float:
	if not dynamic:
		return 0.0
	match i:
		3: return float(sig["near"]) if _intensity < 2 else 0.0
		4: return float(sig["carry"])
		5: return float(sig["escape"])
	return 0.0


func _bpm() -> float:
	return _bpm_v


## Horizontal moves (calm / tension / chase) wait for the next bar line (a chase can't wait: it
## goes on the next beat, under the spotted sting); the stems enter on the beat and follow the
## signals continuously. The last 10 s tick on the beat.
func _update_layers(delta: float, p: AudioStreamPlayer) -> void:
	var want: int = sig["section"] if dynamic else _heat()
	if want != _intensity and want != _pending:
		_pending = want
		_pending_at = _t
	var beat := 60.0 / _bpm()
	var pos := _music_pos(p)
	var b := int(pos / beat)
	var br := int(pos / (beat * 4.0))
	var on_beat := b != _last_beat
	var on_bar := br != _last_bar
	if _pending >= 0 and (on_bar or (_pending == 2 and on_beat) or _t - _pending_at > beat * 6.0):
		var bar_s := beat * 4.0
		var off := fmod(pos, bar_s)
		transitions.append([_t, pos, minf(off, bar_s - off), _intensity, _pending, fmod(pos, beat)])
		if transitions.size() > 64:
			transitions.pop_front()
		if log_transitions:
			print("[audio] section %d -> %d at %.3f s (music %.3f s, beat %d, bar %d, %.0f ms after the beat)" % [
				_intensity, _pending, _t, pos, b, br, fmod(pos, beat) * 1000.0])
		_intensity = _pending
		_pending = -1
	_last_bar = br
	if on_beat:
		if log_transitions:
			for i in range(3, 6):
				if want_stem_up(i, b):
					print("[audio] stem %s enters on beat %d (music %.3f s, %.0f ms after the beat)" % [STEMS[i], b, pos,
						fmod(pos, beat) * 1000.0])
		_last_beat = b
		_beat_n += 1
		if ring_s <= 0.0:
			_clock_tick(b, pos, beat)
	if ring_s > 0.0:
		# a phone: the grid above is the mixer's (where the stems' gains take effect), which runs
		# ring_s ahead of what is heard; the tick is a Web Audio sample, heard at once, so it
		# follows the heard beat
		var ln := p.stream.get_length() if p.stream != null else 0.0
		var heard := fposmod(pos - ring_s, ln) if ln > 0.0 else maxf(0.0, pos - ring_s)
		var hb := int(heard / beat)
		if hb != _tick_beat:
			_tick_beat = hb
			_clock_tick(hb, heard, beat)
	var base: Array = [[1.0, 0.0, 0.0], [1.0, 1.0, 0.0], [0.8, 1.0, 1.0]][_intensity]
	var want_l := [base[0], base[1], base[2], 0.0, 0.0, 0.0]
	if dynamic:
		var near: float = sig["near"] if _intensity < 2 else 0.0
		want_l[0] = base[0] * (1.0 - 0.6 * near) * (1.0 - 0.3 * tension if _intensity < 2 else 1.0)  # sneaking: the band drops to the drums
		want_l[1] = maxf(base[1], tension * 0.85)                     # the tension stem follows the eased level
		if float(sig["left"]) <= 10.0:
			want_l[1] = maxf(want_l[1], 0.6)
		want_l[2] = base[2] * (0.8 + 0.2 * float(sig["police"]))
		if _intensity < 2:      # spotted, before (or without) the chase section: the urgent layer creeps in
			want_l[2] = maxf(want_l[2], smoothstep(0.7, 1.0, tension) * 0.4)
		want_l[3] = near
		want_l[4] = float(sig["carry"]) * (0.75 if _intensity == 2 else 1.0)
		want_l[5] = float(sig["escape"])
	for i in 6:
		if on_beat or want_l[i] < _layer_to[i]:
			_layer_to[i] = want_l[i]
	var s := p.stream as AudioStreamSynchronized
	if s == null and not split_stems:
		return
	for i in (mini(6, s.stream_count) if s != null else STEMS.size()):
		if _layers[i] == _layer_to[i] and _set_layers[i] == _layers[i]:
			continue
		var up: bool = _layer_to[i] > _layers[i]
		var rate := 1.0 / (beat * (1.0 if up else (8.0 if i < 3 else 4.0)))   # in over a beat, out over 2 bars (stems 1)
		_layers[i] = move_toward(_layers[i], _layer_to[i], delta * rate)
		_set_layers[i] = _layers[i]
		if s != null:
			s.set_sync_stream_volume(i, linear_to_db(maxf(_layers[i], 0.0001)))


## split_stems: the stems' gains on their own players (the calm stem on the slot's player). A
## silent stem's player is stopped; it starts again at the calm player's position (the mixer's
## next block mixes both from there: they stay in step) as soon as its level heads up.
func _split_mix(s: Dictionary, vol: float, delta: float) -> void:
	var p: AudioStreamPlayer = s["p"]
	var v0: float = vol + linear_to_db(maxf(float(_layers[0]), 0.0001))
	if p.volume_db != v0:
		p.volume_db = v0
	var stems: Array = s["stems"]
	var quiet: Array = s["quiet"]
	var cap: Array = s["cap"]
	var allowed := _stem_allowed(stems)
	var fade := delta * _bpm() / 60.0     # the cap's fades: over a beat
	for k in stems.size():
		var sp: AudioStreamPlayer = stems[k]
		if sp.stream == null:
			continue
		var lv := float(_layers[k + 1])
		var on := (lv > STEM_QUIET or float(_layer_to[k + 1]) > STEM_QUIET) and (allowed & (1 << k)) != 0
		cap[k] = move_toward(float(cap[k]), 1.0 if (allowed & (1 << k)) != 0 else 0.0, fade)
		if not sp.playing:
			cap[k] = 1.0
		on = on or (sp.playing and float(cap[k]) > 0.0 and lv > STEM_QUIET)
		quiet[k] = 0.0 if on else float(quiet[k]) + delta
		if not sp.playing:
			if not on:
				continue
			sp.volume_db = -80.0
			sp.pitch_scale = p.pitch_scale
			sp.play(_stem_start(p))
			stems_started += 1
		elif float(quiet[k]) >= STEM_REST or float(cap[k]) <= 0.0:
			sp.stop()
			continue
		var v: float = vol + linear_to_db(maxf(lv * float(cap[k]), 0.0001))
		if sp.volume_db != v:
			sp.volume_db = v
		if sp.pitch_scale != p.pitch_scale:
			sp.pitch_scale = p.pitch_scale


var stems_started := 0     # (tests, the phone's [stats]) stem players started
## A phone: the browser's ring of mixed audio not yet played, in seconds (output_latency.phone
## rounded to a power-of-two number of frames, as the web audio driver sizes it). The engine's
## AudioServer.get_output_latency() leaves it out there (only the device's own latency).
var ring_s := 0.0
var _tick_beat := -1


static func web_ring_s() -> float:
	var rate := AudioServer.get_mix_rate()
	var ms := float(ProjectSettings.get_setting("audio/driver/output_latency", 50))
	return nearest_po2(int(ms * rate / 1000.0)) / rate if rate > 0.0 else 0.0


## Which extra stems may play (a bit per stem, STEMS[1..5]): the STEM_MAX - 1 loudest of those
## wanted, a playing one keeping its place against an equal newcomer.
func _stem_allowed(stems: Array) -> int:
	var want: Array = []
	for k in stems.size():
		var g := maxf(float(_layers[k + 1]), float(_layer_to[k + 1]))
		if g > STEM_QUIET:
			want.append([g + (0.05 if stems[k].playing else 0.0), k])
	if want.size() > STEM_MAX - 1:
		want.sort_custom(func(a, b): return a[0] > b[0])
		want.resize(STEM_MAX - 1)
	var bits := 0
	for w in want:
		bits |= 1 << int(w[1])
	return bits


## Where a stem joining the calm player starts: the calm player's playback position, wrapped into
## the loop. That position counts what its decoder has made, which runs 0-128 frames (0-2.9 ms at
## 44.1 kHz) ahead of what the mixer has used (the resampler's look-ahead block); a player that
## has just started is a whole block ahead. Half a block back puts the stem within 1.5 ms of the
## calm one (tests/audio_test.gd checks it), well under what a listener can hear between two parts.
const STEM_LEAD := 64.0 / 44100.0
static func _stem_start(p: AudioStreamPlayer) -> float:
	var pos := p.get_playback_position() - STEM_LEAD
	var ln := p.stream.get_length() if p.stream != null else 0.0
	return fmod(pos, ln) if ln > 0.0 else pos


func _stop_stems(s: Dictionary) -> void:
	for sp in s.get("stems", []):
		if sp.playing:
			sp.stop()
	var q: Array = s.get("quiet", [])
	for k in q.size():
		q[k] = 0.0


## Stem players playing now (split_stems; the phone's decoders beyond the calm one).
func stems_playing() -> int:
	var n := 0
	for s in _slots:
		for sp in s.get("stems", []):
			n += 1 if sp.playing else 0
	return n


## The last 10 s: a clock on the beat (tick on even beats, tock on odd).
func _clock_tick(b: int, pos: float, beat: float) -> void:
	if dynamic and game.state == S_PLAYING and float(sig["left"]) <= 10.0 and float(sig["left"]) > 0.0:
		var urgent := float(sig["left"]) <= 3.0
		play("clock_tick" if b % 2 == 0 else "clock_tock", 4.0 if urgent else 0.0, 1.0 if not urgent else 1.06)
		if log_transitions:
			print("[audio] clock at music %.3f s (beat %d, %.0f ms after the beat)" % [pos, b, fmod(pos, beat) * 1000.0])


## 0 calm, 1 tension (a guard is suspicious or a crewmate is cuffed), 2 chase (police coming).
func _heat() -> int:
	var lv = game.level
	if lv == null:
		return 0
	if lv.police_ticks >= 0 or lv.alarm:
		return 2
	for g in lv.guards:
		if int(g["state"]) in [1, 2, 6]:           # suspicious, investigating, tracking
			_tension_until = _t + 5.0
	for a in game.lives:
		if a.cuffed:
			_tension_until = _t + 5.0
	return 1 if _t < _tension_until else 0


## Where the tension wants to be: the alarm / police / a spot max it; otherwise the highest
## suspicion meter, a guard on alert holds it at least at 0.55, a guard close by adds a little.
static func tension_target(s: Dictionary) -> float:
	if bool(s.get("spotted", false)) or int(s.get("section", 0)) >= 2:
		return 1.0
	var t := float(s.get("sus", 0.0)) * 0.9
	if int(s.get("alerted", 0)) > 0:
		t = maxf(t, 0.55)
	t = maxf(t, float(s.get("near", 0.0)) * 0.25)
	return clampf(t, 0.0, 0.9)


## One step of the eased level: quick to rise (at once on a spot), slow and smooth to fall.
static func tension_ease(cur: float, target: float, dt: float) -> float:
	if target >= 1.0:
		return 1.0          # a spot or the alarm: straight to the top (the urgent layer)
	return move_toward(cur, target, dt * (TENSION_RISE if target > cur else TENSION_FALL))


## Every frame: the eased tension (0 outside a heist) and the small level lift it gives the score.
func _tension_tick(delta: float, st: int) -> void:
	var target := tension_target(sig) if st == S_PLAYING else 0.0
	tension = tension_ease(tension, target, delta)
	var want_db := 1.5 * tension if dynamic else 0.0
	_tension_db = move_toward(_tension_db, want_db, delta * 3.0)


## The game signals the score follows, read at 10 Hz (presentation only).
func _signals_tick(st: int) -> void:
	if _t - _sig_t < 0.1:
		return
	_sig_t = _t
	var gs = GameSettings._inst
	if gs != null and is_instance_valid(gs) and not gs.values.is_empty() and gs.values.has("dyn_music"):
		dynamic = gs.get_b("dyn_music")
		ghosts_on = gs.get_b("echo_ghosts")
	var lv = game.level
	if lv == null or st != S_PLAYING:
		return
	var a = _local_actor()
	var sus := 0.0
	var alerted := 0
	var near_d := 99.0
	for gi in lv.guards.size():
		var g: Dictionary = lv.guards[gi]
		var gs_v := float(g.get("sus", 0.0))
		sus = maxf(sus, gs_v)
		var stt := int(g["state"])
		if stt in [1, 2, 6]:
			alerted += 1
		if _lhas:
			var d: float = (g["pos"] as Vector2).distance_to(_lpos) / 32.0
			if d < near_d and d < 9.0 and (world == null or world.walls(Level.cell_of(g["pos"]), Level.cell_of(_lpos)) <= 1):
				near_d = d
		_near_miss_track("g%d" % gi, gs_v, stt in [1, 2, 6] or not _lhas or (g["pos"] as Vector2).distance_to(_lpos) > 12.0 * 32.0)
	var spotted := false
	for g in lv.guards:
		spotted = spotted or int(g.get("alert_t", 0)) > 0
	for ci in lv.cams.size():
		spotted = spotted or int(lv.cams[ci].get("alert_t", 0)) > 0
		var cs := float(lv.cams[ci].get("sus", 0.0))
		sus = maxf(sus, cs)
		_near_miss_track("c%d" % ci, cs, not _lhas or (lv.cams[ci]["pos"] as Vector2).distance_to(_lpos) > 12.0 * 32.0)
	if alerted > 0 or sus > 0.5:
		_tension_until = _t + 5.0
	for l in game.lives:
		if l.cuffed:
			_tension_until = _t + 5.0
	var police := 0.0
	if lv.police_ticks >= 0:
		police = clampf(1.0 - float(lv.police_ticks) / maxf(1.0, lv.police_seconds() * 60.0), 0.0, 1.0)
		_hot = true
	var carry := 0.0
	var escape := 0.0
	_heavy = false
	if a != null and a.held != null:
		var kind := String(a.held.get("kind", ""))
		var info: Dictionary = Level.ITEMS.get(kind, {})
		_heavy = float(info.get("weight", 1.0)) < 0.8
		if bool(info.get("valuable", false)):
			carry = 1.0
			var ex := 99.0
			for c in lv.exit_cells:
				ex = minf(ex, Level.center(c).distance_to(a.position) / 32.0)
			if lv.police_ticks >= 0 or ex < 10.0:
				escape = 1.0 if ex < 10.0 else 0.7
	sig["sus"] = sus
	sig["alerted"] = alerted
	sig["near"] = clampf((7.0 - near_d) / 4.0, 0.0, 1.0)
	sig["carry"] = carry
	sig["escape"] = escape
	sig["left"] = float(game.loop_ticks - game.tick) / 60.0 if _full else 99.0
	sig["police"] = police
	sig["section"] = 2 if (lv.police_ticks >= 0 or lv.alarm) else (1 if _t < _tension_until else 0)
	sig["spotted"] = spotted or lv.police_ticks >= 0 or lv.alarm
	_test_chase_tick()
	_vault_watch(lv)


## A pretend chase for the score only (the page's ?stats&chase, tools/web/phone_check.mjs; or
## --test-chase): from TEST_CHASE[0] s of play the signals say "police coming, the loot in hand",
## from [1] s "and by the exit", until [2] s, then back to whatever the heist says. The chase,
## groove and lift stems start (a phone's split stems, `stems N.NN` in ?stats) and stop again.
## Never the simulation: the heist itself goes on untouched.
const TEST_CHASE := [8.0, 18.0, 30.0]
var _test_chase := -1.0          # s since the first heist's play began, under the test chase (-1: off)
var _test_chase_t0 := -1.0


func _test_chase_tick() -> void:
	if _test_chase < 0.0:
		return
	if _test_chase_t0 < 0.0:
		_test_chase_t0 = _t
	var was := _test_chase
	_test_chase = _t - _test_chase_t0
	if was < TEST_CHASE[0] and _test_chase >= TEST_CHASE[0]:
		print("[audio] test chase: on")
	elif was < TEST_CHASE[2] and _test_chase >= TEST_CHASE[2]:
		print("[audio] test chase: off")
	if _test_chase < TEST_CHASE[0] or _test_chase >= TEST_CHASE[2]:
		return
	sig["section"] = 2
	sig["spotted"] = true
	sig["police"] = 0.6
	sig["carry"] = 1.0
	sig["escape"] = 1.0 if _test_chase >= TEST_CHASE[1] else 0.0


## A guard (or camera) half-saw you and it faded away: a held-breath sting.
func _near_miss_track(key: String, v: float, skip: bool) -> void:
	var was := float(_sus_was.get(key, 0.0))
	if v > 0.0:
		_sus_peak[key] = maxf(float(_sus_peak.get(key, 0.0)), v)
	elif was > 0.0 and was <= 0.15 and float(_sus_peak.get(key, 0.0)) >= 0.2 and not skip \
			and int(sig["section"]) < 2:
		play("near_miss")
		_sus_peak[key] = 0.0
	if v <= 0.0 and was <= 0.0:
		_sus_peak[key] = 0.0
	_sus_was[key] = v


## The vault gives: its door opens, its wheel turns home, or the money bag is lifted.
func _vault_watch(lv) -> void:
	if _vault_done:
		return
	if _vault_door == null:
		_vault_door = {}
		var gen: Dictionary = lv.def.get("gen", {})
		if gen.has("vault_door"):
			for dr in lv.doors:
				if dr["cell"] == gen["vault_door"]:
					_vault_door = dr
	var hit := false
	if not (_vault_door as Dictionary).is_empty() and bool(_vault_door.get("open", false)):
		hit = true
	for wh in lv.wheels:
		hit = hit or bool(wh["done"])
	for it in lv.items:
		if it["kind"] == "loot" and it["carrier"] != null:
			hit = true
	if hit:
		_vault_done = true
		if int(sig["section"]) < 2:
			play("vault")


func _local_actor():
	if game == null or not _full:
		return null
	for v in game.views:
		if v.active and v.actor != null and is_instance_valid(v.actor):
			return v.actor
	return null


func _local_view():
	for v in game.views:
		if v.active and v.actor != null and is_instance_valid(v.actor):
			return v
	return null


## Sounds the crew makes (not the guards, the alarm or a gadget's target) can be an echo's.
func _ghostable(name: String) -> bool:
	if name in ["ghost_swell", "step_guard", "alarm", "siren", "snore", "goo", "chirp", "power_on", "power_off",
			"echo_warn", "note_bounce", "step_paw", "echo_whoosh", "kaching", "loot_sparkle", "meow", "purr"]:
		return false
	if name.begins_with("gstep_") or name.begins_with("amb1_") or name.begins_with("cstep_"):
		return false
	return not EVENTS.has(name) or EVENTS[name][1] != "Voice" or name.begins_with("crew_")


## A sound from where an echo stands (and no live player): the echoes' timeline.
func _from_ghost(pos: Vector2) -> bool:
	if game == null or not _full or game.ghosts.is_empty():
		return false
	var dg := 1e12
	for a in game.ghosts:
		dg = minf(dg, a.position.distance_squared_to(pos))
	if dg > 40.0 * 40.0:
		return false
	for a in game.lives:
		if a.position.distance_squared_to(pos) <= dg + 1.0:
			return false
	return true


# ---------------------------------------------------------------- occlusion, filters

func _occlusion(pos: Vector2) -> int:
	if world == null or not _lhas:
		return 0
	return world.walls(Level.cell_of(pos), Level.cell_of(_lpos))     # (0 once the level is gone)


func _occ_bus(v: Dictionary) -> String:
	var occ := int(v.get("occ", 0))
	if occ <= 0 or not (v["bus"] in ["World", "Voice"]):
		return v["bus"]
	return "Occ2" if occ >= 2 else "Occ1"


## 10 Hz: walls between each playing positional voice and the listener (cached grid lines).
func _update_occlusion() -> void:
	if _t - _occ_t < 0.1:
		return
	_occ_t = _t
	for v in _pool:
		if v["p"].playing and v["pos"] != null and v.has("bus") and v["bus"] in ["World", "Voice"]:
			var o := _occlusion(v["pos"])
			if o != int(v.get("occ", 0)):
				v["occ"] = o
				v["p"].bus = _occ_bus(v)


## Low-pass sweeps: crawling in a vent, the tablet up, the pause menu over a heist.
func _update_filters(delta: float, st: int) -> void:
	var heist := game.level != null and st in [S_BRIEFING, S_PLAYING, S_REWIND, S_FAILED, S_WON, S_OUT]
	var menu: bool = game.pause_open or game.settings_open
	if not menu and not (st == S_PLAYING and (game.tablet_up or _in_vent)) and _filter_db == 0.0 \
			and _cuts["Music"] >= 20000.0 and _cuts["World"] >= 20000.0 and _cuts["Ambience"] >= 20000.0:
		return       # wide open: nothing to sweep
	var want := {"Music": 20000.0, "World": 20000.0, "Ambience": 20000.0}
	var db_to := 0.0
	if heist and menu:
		want = {"Music": 650.0, "World": 900.0, "Ambience": 900.0}
		db_to = -7.0
	elif st == S_PLAYING and game.tablet_up:
		want["Music"] = 1500.0
		want["Ambience"] = 2500.0
	elif st == S_PLAYING and _in_vent:
		want["Music"] = 2000.0
	for b in want:
		var cur := log(float(_cuts[b]))
		var to := log(float(want[b]))
		cur = move_toward(cur, to, delta * 5.0)        # about half a second for the full sweep
		_cuts[b] = exp(cur) if absf(cur - log(20000.0)) > 0.001 else 20000.0
		AudioBuses.set_cutoff(b, float(_cuts[b]) if float(_cuts[b]) < 19000.0 else 20000.0)
	_filter_db = move_toward(_filter_db, db_to, delta * 20.0)


# ---------------------------------------------------------------- interaction feedback

func _gadgets_left() -> int:
	var a = _local_actor()
	if a == null or game.level == null or game.level.gear == null:
		return 0
	var n := 0
	for k in 3:
		n += maxi(0, game.level.gear.left(a, k))
	return n


## Every frame while playing: the local player's hands and the crew around them.
func _update_interact(delta: float) -> void:
	var lv = game.level
	var a = _local_actor()
	if lv == null or a == null:
		return
	# hold-to-use: a tone that rises with the hold, resolves when done, lets go when cancelled
	var k := -1.0
	if lv.dev != null and a.use_held:
		k = lv.dev.hold_progress(a)
	if k < 0.0 and a.use_held:
		for wh in lv.wheels:
			if int(wh["holders"]) > 0 and not bool(wh["done"]) and a.position.distance_to(Level.center(wh["cell"])) < 48.0:
				k = float(wh["progress"]) / maxf(1.0, float(wh["total"]))
	if k >= 0.0 and _hold.stream != null:
		if not _hold.playing:
			_hold.play()
			_hold.volume_db = -30.0
		_hold.pitch_scale = 0.75 + 0.8 * k
		_hold.volume_db = move_toward(_hold.volume_db, -15.0 + 5.0 * k, delta * 60.0)
	elif _hold_k >= 0.0:
		_hold.stop()
		play("hold_done" if _hold_k >= 0.85 else "hold_cancel")
	_hold_k = k
	# lockpick: tension clicks, quicker near the sweet spot (unless cracking blind with no mic)
	var lp = game.lockpick
	if lp != null and not lp.done:
		var prox := clampf(1.0 - absf(lp.needle - lp.zone) / 0.5, 0.0, 1.0)
		var hear: bool = (not lp.blind) or lp.mic
		_sweet = prox if hear else 0.3
		if _t >= _pick_next:
			play("pick_tick", -2.0 + 4.0 * _sweet, 0.9 + 0.35 * _sweet)
			_pick_next = _t + lerpf(0.24, 0.05, _sweet * _sweet)
	# ping wheel: opens with a swish, ticks as the pick moves
	if game.ping_wheel and not _wheel_was:
		play("wheel_open")
		_wheel_pick = -2
	if game.ping_wheel:
		var pk: int = game.ping_choice()
		if pk != _wheel_pick and _wheel_pick != -2:
			play("wheel_tick", 0.0, [0.9, 1.0, 1.12, 1.25][clampi(pk + 1, 0, 3)])
		_wheel_pick = pk
	_wheel_was = game.ping_wheel
	# throw: wind-up and release from the local hands (the landing comes from the sim)
	var v = _local_view()
	if v != null and v.throw_at > _throw_at + 0.05:
		if _throw_at > -9.0 or Gfx.now() - v.throw_at < 0.3:
			play("windup")
			_delayed.append([_t + 0.09, "whoosh", null, 1.0])
		_throw_at = v.throw_at
	# shoved: a stumble on the local player
	var push := (a.push as Vector2).length()
	if push > 3.0 and _push_was <= 3.0:
		play("stumble", 0.0, 1.0)
	_push_was = push
	# the crew (20 Hz): freed from cuffs, "ready" (I'm done), the money bag lifted (high five)
	if _t - _crew_t < 0.05:
		return
	_crew_t = _t
	for i in game.lives.size():
		var l = game.lives[i]
		var seat := String(l.player)
		var pitch: float = SEAT_PITCH.get(seat, 1.0)
		var pos = null if l == a else l.position
		if bool(_cuffed_was.get(i, false)) and not l.cuffed:
			_fire_crew("crew_phew", pos, pitch)
		_cuffed_was[i] = l.cuffed
		var dn: bool = game.done[i] if i < game.done.size() else false
		if dn and not bool(_done_was.get(i, false)):
			_fire_crew("crew_ready", pos, pitch)
		_done_was[i] = dn
		var hk := String(l.held["kind"]) if l.held != null else ""
		if hk == "loot" and String(_held_was.get(i, "")) != "loot":
			_fire_crew("crew_high5", pos, pitch)
		if l == a and hk != "" and hk != String(_held_was.get(i, "")) and _held_was.has(i):
			var it: Dictionary = Level.ITEMS.get(hk, {})
			if bool(it.get("valuable", false)):       # a sparkle by its worth, the register as the "+$" lands
				var vp := value_pitch(int(it.get("value", 0)))
				play("loot_sparkle", 0.0, vp)
				_delayed.append([_t + (0.0 if Ui.calm_motion else HudFx.FLY), "kaching", null, 1.04])
		_held_was[i] = hk
		var cl: bool = l.climb > 0
		if bool(_climb_was.get(i, false)) and not cl:      # down from a climb: the landing, by the floor
			_fire(land_for(_floor_at(l.position)), pos, -3.0, 1.0)
		_climb_was[i] = cl
	# gadgets: a charge spent (another armed) or the last one gone
	if lv.gear != null:
		for s in 3:
			var n: int = lv.gear.left(a, s)
			var was := int(_charges_was.get(s, n))
			if n < was:
				if n > 0:
					play("gadget_charge")
					_delayed.append([_t + 0.6, "gadget_ready", null, 1.0])
				else:
					_delayed.append([_t + 0.35, "gadget_empty", null, 1.0])
			_charges_was[s] = n


func _fire_crew(ev: String, pos, pitch: float) -> void:
	if pos == null:
		play(ev, 0.0, pitch)
	else:
		play_at(ev, pos, 0.0, pitch)


# ---------------------------------------------------------------- beds, sirens, hums

func _update_beds(delta: float, st: int) -> void:
	var heist := game.level != null and st in [S_BRIEFING, S_PLAYING, S_REWIND, S_FAILED, S_WON, S_OUT]
	var want := ""
	var prog = game.prog if _full else null
	if prog != null and prog.hideout != null and (prog.hideout.visible or (game.get("hideout_world") != null and game.hideout_world.active)):
		want = "amb/amb_hideout"
	elif heist and game.intro == null:
		want = "amb/amb_vent" if _in_vent and st == S_PLAYING else "amb/amb_" + (_theme if _theme in THEMES else "bank")
	# the room around the listener (cached per cell): reverb size, room bed, the way out
	if heist and _lhas and world != null and st == S_PLAYING:
		var c := Level.cell_of(_lpos)
		if c != _lcell or _in_vent != _lvent:
			_lcell = c
			_lvent = _in_vent
			var best := 1e9
			for e in game.level.exit_cells:
				var d: float = Level.center(e).distance_squared_to(_lpos)
				if d < best:
					best = d
					_exit_pos = Level.center(e)
			var open := world.openness(c)
			_room_want = ""
			_room_db = 0.0
			if not _in_vent:
				AudioBuses.set_room(_theme, open)
				match world.room(c):
					"vault":
						_room_want = "amb/amb_room_vault"
					"office":
						_room_want = "amb/amb_room_office"
					"hall":     # (the bank's marble lobby has the gallery's hush too)
						_room_want = {"museum": "amb/amb_room_hush", "bank": "amb/amb_room_hush",
							"casino": "amb/amb_room_crowd"}.get(_theme, "")
				if _room_want.ends_with("crowd"):
					_room_db = lerpf(-9.0, 1.0, open)     # the gaming floor swells as you walk onto it
	elif st != S_PLAYING:
		_room_want = ""
		_lcell = Vector2i(-999, -999)
	_update_room_bed(delta, _room_want, _room_db)
	if want != _amb_name:
		_amb_name = want
		AudioBuses.set_room("vent" if want.ends_with("vent") else (_theme if heist else "menu"))
		for a in _amb:
			if a["name"] != "":
				a["to"] = -80.0
		if want != "":
			var free = _amb[0] if _amb[0]["to"] <= -80.0 else _amb[1]
			var s := _load(want)
			if not s.is_empty():
				free["p"].stream = s[0]
				free["p"].play()
				free["name"] = want
				free["db"] = -50.0
				free["to"] = 0.0
	for a in _amb:
		a["db"] = move_toward(a["db"], a["to"], delta * 30.0)
		a["p"].volume_db = a["db"]
		if a["to"] <= -80.0 and a["db"] <= -79.0 and a["p"].playing:
			a["p"].stop()
			a["name"] = ""
	# the police: a far wail that closes in as the countdown runs out
	var far_db := -80.0
	var near_db := -80.0
	var lv = game.level
	if lv != null and st == S_PLAYING and lv.police_ticks >= 0:
		var total := maxf(1.0, lv.police_seconds() * 60.0)
		var k := clampf(1.0 - float(lv.police_ticks) / total, 0.0, 1.0)
		far_db = lerpf(-26.0, -10.0, k)
		near_db = -80.0 if k < 0.6 else lerpf(-30.0, -6.0, (k - 0.6) / 0.4)
	elif st == S_FAILED and lv != null and lv.police_ticks == 0 and _t - _state_at < 4.0:
		near_db = -6.0
	if lv != null and not _lhas and _exit_pos == Vector2.ZERO and not lv.exit_cells.is_empty():
		_exit_pos = Level.center(lv.exit_cells[0])
	_set_loop2d(_siren_far, _exit_pos, far_db, delta)       # from outside, through the way out
	_set_loop2d(_siren_near, _exit_pos, near_db, delta)
	# laser hum and camera servos: the nearest of each, positional
	var laser_db := -80.0
	var servo_db := -80.0
	if lv != null and st == S_PLAYING and _lhas:
		if _t - _scan_t >= 0.1:       # the nearest laser and camera: 10 Hz
			_scan_t = _t
			_laser_d = 1e9
			for lz in lv.lasers:
				if lz["active"]:
					var c: Vector2 = Level.center(lz["cell"])
					var d := c.distance_to(_lpos)
					if d < _laser_d:
						_laser_d = d
						_laser_pos = c
			_servo_d = 1e9
			for cm in lv.cams:
				var d: float = (cm["pos"] as Vector2).distance_to(_lpos)
				if d < _servo_d:
					_servo_d = d
					_servo_pos = cm["pos"]
					_cam_period = float(cm.get("period", 240.0))
		if _laser_d < 5.0 * 32.0:
			laser_db = -12.0 + _rolloff(_laser_d / 32.0, 5.0)
		if _servo_d < 7.0 * 32.0:
			var sweep := absf(sin(TAU * float(game.tick) / maxf(_cam_period, 1.0)))     # slows at the ends
			servo_db = -16.0 + _rolloff(_servo_d / 32.0, 7.0) + linear_to_db(maxf(0.25 + 0.75 * sweep, 0.01))
	_set_loop2d(_laser, _laser_pos, laser_db, delta)
	_set_loop2d(_servo, _servo_pos, servo_db, delta)
	_update_outside(delta, st)


## The city outside (a bed placed at the way out, louder near it) and the far-off one-shots:
## a siren, a dog, a car, and each building's own (a clock, a phone, slots, a foghorn, gulls).
## The bed is in the browser's heist music pack: asked for again each second until it arrives.
func _update_outside(delta: float, st: int) -> void:
	var lv = game.level
	var on: bool = lv != null and st == S_PLAYING and _lhas and not _in_vent and game.intro == null
	var db := -80.0
	if on:
		if _city.stream == null and _t >= _city_try:
			_city_try = _t + 1.0
			var s := _load("amb/amb_city")
			if not s.is_empty():
				_city.stream = s[0]
		var d := _exit_pos.distance_to(_lpos) / 32.0
		db = lerpf(CITY_DB.x, CITY_DB.y, clampf(1.0 - d / CITY_NEAR, 0.0, 1.0))
	_set_loop2d(_city, _exit_pos, db, delta)
	if not on or _t < _amb_next:
		return
	_amb_next = _t + _rng.randf_range(AMB_EVERY.x, AMB_EVERY.y)
	var pool := amb_shots(_theme)
	var ev: String = pool[_rng.randi() % pool.size()]
	var dir := Vector2.from_angle(_rng.randf() * TAU)
	if ev in CITY_SHOTS and _exit_pos != Vector2.ZERO and _exit_pos.distance_to(_lpos) > 1.0:
		dir = (_exit_pos - _lpos).normalized().rotated(_rng.randf_range(-0.6, 0.6))     # from outside
	play_at(ev, _lpos + dir * AMB_FAR * 32.0)


## A second bed for the room you stand in (vault hum, office air, gallery hush, casino crowd).
func _update_room_bed(delta: float, want: String, db: float) -> void:
	if want != _room_name:
		_room_name = want
		for a in _room_amb:
			if a["name"] != "":
				a["to"] = -80.0
		if want != "":
			var free = _room_amb[0] if _room_amb[0]["to"] <= -80.0 else _room_amb[1]
			var s := _load(want)
			if not s.is_empty():
				if free["name"] != want:
					free["p"].stream = s[0]
					free["p"].play()
					free["db"] = -40.0
				free["name"] = want
	for a in _room_amb:
		if a["name"] == want and want != "":
			a["to"] = db - 2.0
		a["db"] = move_toward(a["db"], a["to"], delta * 15.0)
		a["p"].volume_db = a["db"]
		if a["to"] <= -80.0 and a["db"] <= -79.0 and a["p"].playing:
			a["p"].stop()
			a["name"] = ""


func _set_loop(p: AudioStreamPlayer, db: float, delta: float) -> void:
	if p.stream == null:
		return
	p.volume_db = move_toward(p.volume_db, db, delta * 24.0)
	if db > -79.0 and not p.playing:
		p.volume_db = -50.0
		p.play()
	elif db <= -79.0 and p.volume_db <= -60.0 and p.playing:
		p.stop()


func _set_loop2d(p: AudioStreamPlayer2D, pos: Vector2, db: float, delta: float) -> void:
	if p.stream == null or (db <= -79.0 and not p.playing):
		return
	var rel := pos - _lpos
	var pan := clampf(rel.dot(_lright) / maxf(rel.length(), 40.0), -1.0, 1.0) * 0.8
	p.global_position = _listener.global_position + Vector2(pan * _vw * 0.5, 0.0)
	p.volume_db = move_toward(p.volume_db, db, delta * 30.0)
	if db > -79.0 and not p.playing:
		p.volume_db = -50.0
		p.play()
	elif db <= -79.0 and p.volume_db <= -60.0 and p.playing:
		p.stop()


## Guards' boots and the echoes' footsteps near the listener (one step per ~0.45 tiles walked).
func _update_steps() -> void:
	if not _lhas:
		return
	var lv = game.level
	var guards: Array = [] if game.has_method("replay_on") and game.replay_on() else lv.guards     # (replay: posed guards walk silently)
	for gi in guards.size():
		var g: Dictionary = guards[gi]
		var gt := GuardTypes.type_of(g)
		var gp: Vector2 = g["pos"]
		if gp.distance_squared_to(_lpos) > 81.0 * 32.0 * 32.0:
			_gpos.erase("g%d" % gi)
			continue
		var paws := String(GuardVoice.event_for(gt, "steps"))
		if paws != "" and _stride("g%d" % gi, gp, 0.3 if paws == "step_paw" else 0.5):    # (a drone flies: no steps)
			play_at(GuardVoice.step_event(gt, _floor_at(gp)), gp)       # (the floor only when a foot lands)
	var me = _local_actor()
	for i in game.lives.size():     # teammates: their steps where they walk, on their floor
		var l = game.lives[i]
		if l != me and l.walking and l.climb == 0 and l.position.distance_squared_to(_lpos) < 64.0 * 32.0 * 32.0 \
				and _stride("c%d" % i, l.position, 0.45):
			play_at(crew_step(_floor_at(l.position)), l.position)
	for i in game.ghosts.size():
		var a = game.ghosts[i]
		if a.walking and _stride("e%d" % i, a.position, 0.4) and a.position.distance_to(_lpos) < float(EVENTS["step_echo"][8]) * 32.0:
			_echo_floor = _floor_at(a.position)
			play_at("step_echo", a.position)
			_echo_floor = ""


## What is underfoot at a sim position (StealthFx.floor_kind; the theme's floor without it).
func _floor_at(pos: Vector2) -> String:
	var h = game.get("heist") if game != null else null
	var fx = h.get("stealth_fx") if h != null else null
	if fx != null and fx.level != null:
		return fx.floor_kind(Level.cell_of(pos))
	if game != null and game.level != null and game.level.crawl.has(Level.cell_of(pos)):
		return "metal"
	return String(StealthFx.FLOOR_OF.get(_theme, "tile"))


## Standing in a splat of sticky goo (the gadget's puddle).
func _in_goo(pos: Vector2) -> bool:
	var lv = game.level if game != null else null
	if lv == null or lv.gear == null:
		return false
	for f in lv.gear.fx:
		if f.get("k", "") == "goo" and (f["pos"] as Vector2).distance_squared_to(pos) < 18.0 * 18.0:
			return true
	return false


## 10 Hz: the guards' barks (GuardVoice), the gadget watcher, the haul's ka-ching.
func _update_voices() -> void:
	if _t - _voice_t < 0.1 or not _lhas:
		return
	_voice_t = _t
	var lv = game.level
	if lv == null:
		return
	if game.has_method("replay_on") and game.replay_on():
		voice.reset()      # (the rewind replay poses the guards for show: they say nothing)
		return
	for r in voice.tick(lv, _t, _lpos, game.lives):
		var n0 := int(fired.get(r[0], 0))
		if String(r[5]) in GuardVoice.DANGER:
			_bark_gap = "%s#%d" % [r[0], int(r[6])]    # (a danger bark: per-guard gap, _fire)
		play_at(r[0], r[1], 0.0, r[2])
		_bark_gap = ""
		if int(fired.get(r[0], 0)) > n0:
			_caption_bark([r[0], r[2], r[3], r[4]], r[1], String(r[5]) != "idle" or (r[1] as Vector2).distance_to(_lpos) < 8.0 * 32.0)
	_gadget_watch(lv)
	var haul: int = lv.haul
	if _haul_was >= 0 and haul > _haul_was:
		play("kaching", 2.0, 0.94)         # loot out of the building: the register rings
	_haul_was = haul


## A bark's caption (Settings > Comfort > Sound captions), with its direction.
func _caption_bark(r: Array, pos: Vector2, show := true) -> void:
	if not show or String(r[2]) == "" or game == null or game.get("hud") == null or game.hud == null:
		return
	if game.hud.has_method("sound_caption"):
		game.hud.sound_caption(String(r[2]), pos, String(r[3]))


## New gadget effects in the sim (read only): a smoke cloud hisses where it lands, a decoy egg
## bonks down, a sticky cam thwops onto the wall, a door wedge squeaks in.
func _gadget_watch(lv) -> void:
	var g = lv.gear
	if g == null:
		return
	if int(lv.tick) < _gseen:
		_gseen = -1
		_wedged.clear()
	if _gseen >= 0:
		for c in g.clouds:
			if int(c.get("t0", -1)) > _gseen:
				_delayed.append([_t + 0.25, "smoke_hiss", c["pos"], 1.0])
		for f in g.fx:
			if int(f.get("t0", -1)) > _gseen:
				match String(f.get("k", "")):
					"decoy":
						_delayed.append([_t + 0.25, "decoy_land", f["pos"], 1.0])
					"cam":
						_delayed.append([_t + 0.1, "cam_stick", f["pos"], 1.0])
	for i in lv.doors.size():
		var w: bool = lv.doors[i].get("wedged", false)
		if w and not bool(_wedged.get(i, true)):
			play_at("wedge", Level.center(lv.doors[i]["cell"]))
		_wedged[i] = w
	_gseen = int(lv.tick)


## One more stride walked by `key` (a guard, a teammate, an echo) at `pos`: true when a foot lands.
func _stride(key: String, pos: Vector2, stride_tiles: float) -> bool:
	var rec: Array = _gpos.get(key, [pos, 0.0])
	var moved: float = (pos - (rec[0] as Vector2)).length() / 32.0
	rec[0] = pos
	var due := false
	if moved > 2.0:          # a teleport (loop reset, vent): no step
		rec[1] = 0.0
	else:
		rec[1] += moved
	if rec[1] >= stride_tiles:
		rec[1] = 0.0
		due = true
	_gpos[key] = rec
	return due


# ---------------------------------------------------------------- synthesised events

## The events made in code ("@name" in EVENTS): one variation each, never looping.
func _synth_event(name: String) -> Array:
	match name:
		"combo_sting":
			return [_combo_sting()]
	return []


## The echo-combo sting (about 0.85 s, D major like the newer UI sounds): a bright mallet
## arpeggio up D-F#-A-D with a high A on top, a sprinkle of tiny pentatonic pings, a soft
## rising "whoosh" of air, all fed through a short darkening echo (the echo is the point).
## Cheap enough to build on the main thread (sine recurrences, no sin() per sample: ~19k
## samples); built on the first briefing (_on_state), not mid-heist. RMS levelled to about
## -20 dBFS like the feature sounds (tools/audio/feature_sfx.py: -20 LUFS short-term).
func _combo_sting() -> AudioStreamWAV:
	var dur := 0.86
	var b := _buf(dur)
	# [start s, Hz, amp, decay time constant s]
	var notes := [[0.0, 587.33, 0.55, 0.16], [0.065, 739.99, 0.55, 0.16], [0.13, 880.0, 0.58, 0.17],
		[0.195, 1174.66, 0.62, 0.34], [0.26, 1760.0, 0.3, 0.3]]
	for nt in notes:
		_bell(b, nt[0], nt[1], nt[2], nt[3])
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	var sparkle := [2349.3, 2637.0, 2960.0, 3520.0, 3951.1, 4698.6]
	for i in 7:
		_bell(b, 0.22 + i * 0.045 + rng.randf_range(0.0, 0.02), sparkle[rng.randi() % sparkle.size()], 0.07, 0.05)
	# a breath of air rising under the top notes (filtered noise, soft in and out)
	var y := 0.0
	var s0 := int(0.08 * RATE)
	var sn := int(0.32 * RATE)
	for i in sn:
		var k := float(i) / sn
		y = lerpf(y, rng.randf_range(-1.0, 1.0), lerpf(0.05, 0.35, k))
		b[s0 + i] += y * 0.09 * sin(k * PI) * sin(k * PI)
	# the echo: a 125 ms feedback delay, each repeat darker and quieter
	var d := int(0.125 * RATE)
	var lp := 0.0
	for i in range(d, b.size()):
		lp = lerpf(lp, b[i - d], 0.45)
		b[i] += lp * 0.42
	# level: RMS of the sounding part to about -20 dBFS, the peak kept under 0.8, then a
	# short fade so it ends on silence (a one-shot: no click, never a loop seam)
	var sum := 0.0
	var peak := 0.0
	var m := int(0.5 * RATE)
	for i in m:
		sum += b[i] * b[i]
		peak = maxf(peak, absf(b[i]))
	for i in range(m, b.size()):
		peak = maxf(peak, absf(b[i]))
	var g := 0.1 / maxf(sqrt(sum / m), 1e-5)
	g = minf(g, 0.8 / maxf(peak, 1e-5))
	var fade := int(0.12 * RATE)
	for i in b.size():
		var f := 1.0
		if i > b.size() - fade:
			f = float(b.size() - i) / fade
		b[i] *= g * f * f
	return _wav(b)


## A small bell / mallet note: three partials (1, 2, 3x, the upper ones dying faster), a 3 ms
## attack and an exponential decay of time constant `tau`, mixed into buf. Each partial is a
## sine recurrence (y[n] = 2cos(w) y[n-1] - y[n-2]): two multiplies a sample, no sin().
func _bell(buf: PackedFloat32Array, start: float, hz: float, amp: float, tau: float) -> void:
	var s0 := int(start * RATE)
	var n0 := mini(int(tau * 5.0 * RATE), buf.size() - s0)
	if n0 <= 0:
		return
	var att := 0.003 * RATE
	for pk in [[1.0, 1.0, 1.0], [2.0, 0.32, 2.2], [3.0, 0.1, 3.5]]:
		var w: float = TAU * hz * float(pk[0]) / RATE
		if w >= PI:
			continue
		var c2 := 2.0 * cos(w)
		var y1 := 0.0
		var y2 := -sin(w)          # (y[-1] for y[n] = sin(n w))
		var a: float = amp * float(pk[1])
		var dk := exp(-float(pk[2]) / (tau * RATE))
		var e := 1.0
		for i in int(n0 / float(pk[2])):      # (each partial until it has died away: e^-5)
			var y0 := c2 * y1 - y2
			y2 = y1
			y1 = y0
			e *= dk
			buf[s0 + i] += y2 * a * e * minf(1.0, i / att)


# ---------------------------------------------------------------- synthesis (the story intro)

func _wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


static func _osc(wave: String, ph: float) -> float:
	match wave:
		"square": return 1.0 if fmod(ph, 1.0) < 0.5 else -1.0
		"tri": return 4.0 * absf(fmod(ph, 1.0) - 0.5) - 1.0
		"saw": return 2.0 * fmod(ph, 1.0) - 1.0
	return sin(ph * TAU)


## A note with a sliding pitch and a simple attack/decay envelope, mixed into buf.
func _note(buf: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, wave := "sine",
		vol := 0.5, attack := 0.005, decay_pow := 1.5) -> void:
	var n := int(dur * RATE)
	var s0 := int(start * RATE)
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		var env := minf(1.0, i / (attack * RATE + 1.0)) * pow(1.0 - k, decay_pow)
		ph += lerpf(f0, f1, k) / RATE
		var idx := s0 + i
		if idx < buf.size():
			buf[idx] += _osc(wave, ph) * env * vol


func _noise(buf: PackedFloat32Array, start: float, dur: float, vol := 0.4, smooth0 := 0.5, smooth1 := 0.5,
		decay_pow := 2.0) -> void:
	var n := int(dur * RATE)
	var s0 := int(start * RATE)
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start * 1000) + n
	for i in n:
		var k := float(i) / n
		var a := lerpf(smooth0, smooth1, k)
		y = lerpf(y, rng.randf_range(-1.0, 1.0), a)
		var idx := s0 + i
		if idx < buf.size():
			buf[idx] += y * vol * pow(1.0 - k, decay_pow) * minf(1.0, i / 40.0)


func _buf(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * RATE))
	return b


# ---------------------------------------------------------------- story intro (built on demand)

var _intro_task := -1
var _intro_built := {}


## Builds the intro's music and sound effects on a worker thread (the game never needs
## them, so they cost nothing at startup). `wait` blocks until they are ready.
func build_intro(wait := false) -> void:
	if _streams.has("intro_music"):
		return
	if _intro_task < 0:
		_intro_task = WorkerThreadPool.add_task(_build_intro)
	if wait:
		_finish_intro()


## Non-blocking: true once the intro's streams are built (merges them on first success).
func intro_ready() -> bool:
	if _streams.has("intro_music"):
		return true
	if _intro_task < 0 or not WorkerThreadPool.is_task_completed(_intro_task):
		return false
	_finish_intro()
	return true


## Joins the worker task exactly once (a task ID is invalid after its first wait, which
## used to log "Invalid Task ID") and publishes what it built.
func _finish_intro() -> void:
	if _intro_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_intro_task)
		_intro_task = -1
	_streams.merge(_intro_built)
	_streams.merge(_recorded_intro(), true)


## The intro's music and musical hits are recorded-instrument renders (tools/audio/cues.py intro,
## tools/audio/sfx_rec.py INTRO): loaded here, on the main thread, over the synthesised foley.
const RECORDED_INTRO := ["stinger", "shimmer", "boom", "clamp", "rewind_long"]


func _recorded_intro() -> Dictionary:
	var d := {}
	var m := load(DIR + "music/intro.ogg") as AudioStreamOggVorbis
	if m:
		m.loop = true
		d["intro_music"] = m
	else:                                            # never leave the intro waiting on a missing file
		d["intro_music"] = AudioStreamWAV.new()
	for n: String in RECORDED_INTRO:
		var p := DIR + "sfx/intro_" + n + ".ogg"
		if ResourceLoader.exists(p):
			d[n] = load(p)
	return d


func stream(name: String) -> AudioStream:
	return _streams.get(name)


func _build_intro() -> void:
	var d := {}
	var b: PackedFloat32Array
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# rain: soft hiss + scattered droplets (loop)
	b = _buf(3.0)
	_noise(b, 0, 3.0, 0.2, 0.45, 0.45, 0.0)
	_noise(b, 0, 3.0, 0.1, 0.06, 0.06, 0.0)
	for i in 70:
		_noise(b, rng.randf_range(0.0, 2.95), 0.03, rng.randf_range(0.05, 0.16), 0.85, 0.6, 3.0)
	d["rain"] = _wav(b, true)
	# police drone rotor buzz (loop)
	b = _buf(2.0)
	_note(b, 0, 2.0, 118, 118, "saw", 0.08, 0.01, 0.0)
	_note(b, 0, 2.0, 236.5, 236.5, "square", 0.025, 0.01, 0.0)
	_noise(b, 0, 2.0, 0.08, 0.3, 0.3, 0.0)
	d["drone"] = _wav(b, true)
	# far sirens, two-tone wail (loop)
	b = _buf(4.0)
	_note(b, 0, 2.0, 560, 840, "tri", 0.2, 0.25, 0.0)
	_note(b, 2.0, 2.0, 840, 560, "tri", 0.2, 0.25, 0.0)
	_note(b, 0.5, 2.0, 700, 1000, "tri", 0.08, 0.3, 0.0)
	_note(b, 2.5, 1.5, 1000, 760, "tri", 0.08, 0.3, 0.0)
	d["sirens"] = _wav(b, true)
	# skylight crash: glass burst + tinkles
	b = _buf(1.6)
	_noise(b, 0, 0.55, 0.55, 0.95, 0.6, 2.2)
	for i in 22:
		var f := rng.randf_range(2400.0, 6200.0)
		_note(b, rng.randf_range(0.0, 1.0), 0.3, f, f * 0.98, "sine", 0.07, 0.001, 3.0)
	d["glass"] = _wav(b)
	b = _buf(1.0); _note(b, 0, 0.9, 95, 30, "sine", 0.9, 0.002, 1.6); _noise(b, 0, 0.25, 0.55, 0.3, 0.05, 2.0)
	d["impact"] = _wav(b)
	# swell (reversed noise) into a hit
	b = _buf(1.2); _noise(b, 0, 1.2, 0.4, 0.04, 0.45, 1.4); b.reverse()
	d["whoosh"] = _wav(b)
	b = _buf(0.7); _noise(b, 0, 0.7, 0.22, 0.4, 0.12, 0.8); d["paper"] = _wav(b)
	b = _buf(0.6)
	_note(b, 0, 0.05, 2600, 2600, "square", 0.1, 0.001, 1.0)
	_noise(b, 0.02, 0.45, 0.2, 0.9, 0.7, 2.0)
	_note(b, 0.05, 0.5, 60, 60, "sine", 0.25, 0.01, 1.0)
	d["tv_on"] = _wav(b)
	b = _buf(0.5); _note(b, 0, 0.4, 2300, 2300, "sine", 0.25, 0.001, 3.0); _note(b, 0, 0.3, 3460, 3460, "sine", 0.12, 0.001, 3.0)
	d["clink"] = _wav(b)
	b = _buf(0.9)
	_noise(b, 0, 0.3, 0.45, 0.9, 0.5, 2.0)
	for i in 9:
		var f := rng.randf_range(1800.0, 4200.0)
		_note(b, rng.randf_range(0.0, 0.4), 0.25, f, f, "sine", 0.08, 0.001, 3.0)
	d["shatter"] = _wav(b)
	_intro_built = d
