class_name ArmCheck
extends RefCounted
## Holds back arms that cannot be right. The body model is often sure of them all the same,
## mostly when arms cover the face or each other: wrists jump, and arms shrink to a few
## centimetres.

## Shorter than this in metres, no upper arm or forearm is believed. Those in plain view
## measured 15 cm or more, and the mistakes 3 to 11.
const SHORTEST := 0.1
## Further than a wrist moves in STEP_MS, in picture widths.
const JUMP := BodyPose.JUMP
const STEP_MS := 66.0
## A jump is believed once so many results in a row put the wrist there.
const AGREE := 4
## How long the last good arm stands in, in milliseconds.
const HOLD_MS := 400

class Kept:
	var good: BodyTracker.Arm # The last one that was believed, and when.
	var good_ms := 0
	var doubtful: Vector2 # Where the wrist last jumped to, and how many results in a row said so.
	var times := 0

var _last_ms := 0 # When the picture of the last result was taken.
var _sides := {"left": Kept.new(), "right": Kept.new()}


## Replaces doubtful arms of a new result.
func check(body: BodyTracker.Body) -> void:
	if body == null:
		return
	var reach := JUMP * maxf(1.0, (body.ms - _last_ms) / STEP_MS)
	_last_ms = body.ms
	for name: String in _sides:
		var side: Kept = _sides[name]
		var arm: BodyTracker.Arm = body.get(name)
		var recent := side.good != null and body.ms - side.good_ms <= HOLD_MS
		var short := _is_short(arm)
		if not short and not (recent and _jumps(side, arm, reach)):
			side.good = arm
			side.good_ms = body.ms
			side.times = 0
			continue
		side.times = 0 if short else side.times + 1
		side.doubtful = arm.wrist
		body.doubted.append(name)
		if recent:
			body.set(name, side.good)
		else: # The shoulder still counts, so that the arm can reach for a hand that is found.
			arm.upper_seen = 0.0
			arm.lower_seen = 0.0
			arm.wrist_seen = 0.0


static func _is_short(arm: BodyTracker.Arm) -> bool:
	return (arm.upper_seen > BodyPose.STOP and arm.upper_length > 0.0 and arm.upper_length < SHORTEST) \
			or (arm.lower_seen > BodyPose.STOP and arm.lower_length > 0.0 and arm.lower_length < SHORTEST)


## Whether the wrist went too far, unless enough results agree that it did.
static func _jumps(side: Kept, arm: BodyTracker.Arm, reach: float) -> bool:
	if minf(arm.wrist_seen, side.good.wrist_seen) < BodyPose.STOP: # Only guessed.
		return false
	if side.times > 0 and arm.wrist.distance_to(side.doubtful) > reach:
		side.times = 0 # Yet another place.
	return side.times < AGREE - 1 and arm.wrist.distance_to(side.good.wrist) > reach
