class_name HandSign
extends RefCounted
## Recognises a victory sign that is held for a while.

const HOLD_MS := 1500
## Tracking misses a hand now and then. Up to this long does not matter.
const GAP_MS := 300
## How long the sign must be gone before it works again.
const REARM_MS := 500
## Total bend in degrees below which a finger is straight, and above which it is not.
const STRAIGHT := 60.0
const BENT := 110.0

## How much of the time it has been held, from 0 to 1.
var progress := 0.0
var _since := 0
var _last := -1_000_000
var _used := false


## Takes the hands found at a time. Returns true once each time the sign is held.
func update(hands: Array, now_ms: int) -> bool:
	var gone := now_ms - _last
	if _used and gone >= REARM_MS:
		_used = false
	if gone > GAP_MS:
		progress = 0.0
		_since = now_ms
	if not hands.any(is_victory):
		return false
	_last = now_ms
	if _used:
		return false
	progress = clampf(float(now_ms - _since) / HOLD_MS, 0.0, 1.0)
	if progress < 1.0:
		return false
	progress = 0.0
	_used = true
	return true


static func is_victory(hand: HandTracker.Hand) -> bool:
	return bend(hand, "Index") < STRAIGHT and bend(hand, "Middle") < STRAIGHT \
			and bend(hand, "Ring") > BENT and bend(hand, "Little") > BENT


## How far a finger is bent in total, in degrees.
static func bend(hand: HandTracker.Hand, finger: String) -> float:
	var chain: Array = [0] + HandPose.FINGERS[finger]
	var total := 0.0
	for i in range(1, chain.size() - 1):
		var before := hand.joints[chain[i]] - hand.joints[chain[i - 1]]
		total += before.angle_to(hand.joints[chain[i + 1]] - hand.joints[chain[i]])
	return rad_to_deg(total)
