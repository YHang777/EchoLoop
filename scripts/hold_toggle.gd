class_name HoldToggle
extends RefCounted
## Settings > Comfort > Hold actions: "Hold" or "Tap to toggle", at the input layer only.
##
## The lockstep simulation reads two Use bits per frame: "pressed this frame" (Actor.INTERACT)
## and "held" (Actor.USE_HELD). Tap to toggle turns taps into the same stream a held key
## produces: the first tap is the press and starts the hold, the hold stays on with the key
## up, and the next tap only ends it (no second press, just as letting go of a key presses
## nothing). The frames that go out (and into the echoes' recordings) are therefore exactly
## the frames of holding the key, so nothing in the simulation changes (sim_hash_test).
##
## A tap only latches when Use is about to do a held action (`can_latch`: the prompt is a
## "(hold)" one), so a plain door or a grab never leaves an invisible hold switched on.

var toggle := false
var latched := false
var _was := false
var _swallow := false     # the tap that let go is still down: it presses and holds nothing


func reset() -> void:
	latched = false


## One input frame. down: the Use key (or on-screen button) is down now. Returns
## [pressed this frame, held this frame]. Unlatched, a key that is down still holds, as in
## Hold mode, so a tap that starts no held action gives the very frames it always did.
func step(down: bool, can_latch := true, cancel := false) -> Array:
	var edge := down and not _was
	_was = down
	if not toggle:
		latched = false
		_swallow = false
		return [edge, down]
	if cancel:
		latched = false          # cuffed / a loop ended: let go (the key itself still counts)
		_swallow = false
		return [edge, down]
	if edge and latched:
		latched = false          # the second tap lets go: no press, like releasing the key
		_swallow = true
		return [false, false]
	if not down:
		_swallow = false
	if _swallow:
		return [false, false]
	if edge:
		latched = can_latch      # the first tap: the press, and (for a held action) the hold starts
		return [true, true]
	return [false, latched or down]
