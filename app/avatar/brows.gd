class_name Brows
extends RefCounted
## How far the user raises or lowers both eyebrows, from -1 (lowered) to 1 (raised). People's
## eyebrows are at different heights at rest: MediaPipe calls some of them 0.78 lowered. So it
## is measured from the user's own rest, which is learned while they film. MediaPipe hardly
## tells the left one from the right one, so both move together.

## How far the score has to be from its rest before it counts, and for all of it.
const IGNORED := 0.09
const RAISED := 0.45
const LOWERED := 0.35
## The most of what is left of the score that lowering takes. Low eyebrows leave little.
const ROOM := 0.8
## A smile lowers the score by this much, without the eyebrows moving.
const SMILE := 0.15
const SPEED := 14.0
## Seconds of a new face from which its rest is taken, and in which the rest changes later:
## near it, and far from it. An expression passes, but another way of looking stays.
const FIRST := 1.0
const NEAR := 4.0
const FAR := 30.0
## Seconds after which someone who comes into view may be someone else.
const FORGET := 2.0

var lift := 0.0
var _rest := 0.0
var _seen := 0.0 # Seconds of this face so far, up to FIRST.
var _lost := INF


## Without scores, the eyebrows go back to rest. `sure` is how far to trust them, from 0 to 1.
func update(scores: Dictionary, sure: float, delta: float) -> void:
	if scores.is_empty() or sure <= 0.0:
		_lost += delta
		lift = lerpf(lift, 0.0, 1.0 - exp(-SPEED * delta))
		return
	if _lost > FORGET:
		_seen = 0.0
	_lost = 0.0
	if minf(_of(scores, "eyeBlinkLeft"), _of(scores, "eyeBlinkRight")) > 0.5:
		return # Closing the eyes moves the skin around them too.
	var height := maxf(_of(scores, "browInnerUp"), _both(scores, "browOuterUp")) - _both(scores, "browDown") \
			+ SMILE * _both(scores, "mouthSmile")
	if _seen < FIRST:
		_rest = lerpf(_rest, height, delta / (_seen + delta)) if _seen > 0.0 else height # The average.
		_seen += delta
		return
	var off := height - _rest
	_rest += off * (1.0 - exp(-delta / (NEAR if absf(off) < IGNORED else FAR)))
	var goal := 0.0
	if off > 0.0:
		goal = clampf(inverse_lerp(IGNORED, RAISED, off), 0.0, 1.0)
	else:
		var full := clampf((1.0 + _rest) * ROOM, IGNORED + 0.06, LOWERED)
		goal = -clampf(inverse_lerp(IGNORED, full, -off), 0.0, 1.0)
	lift = lerpf(lift, goal * sure, 1.0 - exp(-SPEED * delta))


static func _both(scores: Dictionary, name: String) -> float:
	return (_of(scores, name + "Left") + _of(scores, name + "Right")) / 2.0


static func _of(scores: Dictionary, name: String) -> float:
	return scores.get(name, 0.0)
