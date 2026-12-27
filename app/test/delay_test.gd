extends Node
## How late the character's hand is when the user's moves fast, with the tracking's real
## rhythm: the hand model answers late and loses a fast hand, the body model does not.
##   godot --path app res://test/delay_test.tscn

const CAMERA := 1.0 / 30.0
const HAND_TIME := 0.040 # How long each model takes.
const BODY_TIME := 0.025
const BLUR := 0.9 # Picture widths a second at which the hand model loses a hand.
const OFFSET := Vector2(0.04, 0.05) # The two models never agree exactly.

var failures := 0


func check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok " if ok else "BAD", what])
	failures += int(not ok)


func _ready() -> void:
	var skeleton: Skeleton3D = load(CharacterStore.SAMPLE).instantiate().find_children("*", "Skeleton3D", true, false)[0]
	# Half a picture width to the side within the given time, and still before and after.
	var late := []
	for time: float in [0.15, 0.25, 0.4, 0.8]:
		var path := func(t: float) -> Vector2: return Vector2(0.45 + 0.4 * smoothstep(1.0, 1.0 + time, t), 0.7)
		var run := _follow(skeleton, path, 0.0, 2.6)
		var delay := _delay(run, path)
		late.append(delay)
		check("moving within %.2f s: %.0f ms late" % [time, delay * 1000], delay < 0.13)
		var over := 0.0
		for sample: Array in run:
			over = maxf(over, sample[1].x - 0.85)
		check("  does not shoot past the hand, %.3f" % over, over < 0.02)
		check("  ends on the hand", run[-1][1].distance_to(path.call(2.6)) < 0.005)
	var still := func(_t: float) -> Vector2: return Vector2(0.6, 0.7)
	var shaking := 0.0
	var off := 0.0
	for sample: Array in _follow(skeleton, still, 0.006, 4.0):
		if sample[0] > 1.0:
			off = maxf(off, sample[1].distance_to(still.call(0.0)))
	for sample: Array in _follow(skeleton, still, 0.0, 2.0):
		if sample[0] > 1.0:
			shaking = maxf(shaking, sample[1].distance_to(still.call(0.0)))
	check("a hand held still stays on the user's, %.4f off" % shaking, shaking < 0.001)
	check("also when the body model shakes, %.4f off" % off, off < 0.006)
	# The body model suddenly takes something else for the wrist, and is sure of it.
	var wild := 0.0
	for sample: Array in _follow(skeleton, still, 0.0, 2.5, true):
		if sample[0] > 1.0:
			wild = maxf(wild, sample[1].distance_to(still.call(0.0)))
	check("a wrist that jumps elsewhere is not believed, %.3f off" % wild, wild < 0.02)
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


## Average time by which the hand follows the path, as the area between the two.
func _delay(run: Array, path: Callable) -> float:
	var area := 0.0
	for sample: Array in run:
		if sample[0] > 0.9:
			area += (path.call(sample[0]).x - sample[1].x) / 60.0
	return area / 0.4


## Returns the time and the place of the character's hand on the picture, 60 times a second.
func _follow(skeleton: Skeleton3D, path: Callable, noise: float, length: float, jumps := false) -> Array:
	seed(1)
	var pose := BodyPose.new(skeleton)
	var waiting := [] # Results still being worked out: when they are ready, and what.
	var out := []
	var next := {picture = 0.0, body = 0.0, hand = 0.0}
	var t := 0.0
	while t < length:
		if t >= next.picture:
			next.picture += CAMERA
			var at: Vector2 = path.call(t)
			var ms := roundi(t * 1000) + 5000
			if t >= next.body - 0.001:
				next.body = t + BodyTracker.MIN_INTERVAL_MS / 1000.0
				var wrist := at + OFFSET + Vector2(randf_range(-noise, noise), randf_range(-noise, noise))
				if jumps and t > 1.5 and t < 1.8:
					wrist += Vector2(-0.2, 0.35)
				waiting.append([t + BODY_TIME, _body(wrist, ms)])
			if t >= next.hand - 0.001:
				next.hand = t + (pose.hand_interval_ms() if pose.has_method("hand_interval_ms") else HandTracker.MIN_INTERVAL_MS) / 1000.0
				var speed: float = path.call(t + 0.01).distance_to(path.call(t - 0.01)) / 0.02
				waiting.append([t + HAND_TIME, [_hand(at, ms)] if speed < BLUR else []])
		for result: Array in waiting.duplicate():
			if result[0] <= t:
				waiting.erase(result)
				if result[1] is Array:
					pose.follow_hands(result[1])
				else:
					pose.follow(result[1])
		pose.update(1.0 / 60.0)
		out.append([t, pose._limbs[0].spot])
		t += 1.0 / 60.0
	return out


func _body(wrist: Vector2, ms: int) -> BodyTracker.Body:
	var body := BodyTracker.Body.new()
	body.metre = 1.0
	if "ms" in body:
		body.set("ms", ms)
	body.left = BodyTracker.Arm.new()
	body.right = BodyTracker.Arm.new()
	var arm := body.left
	arm.shoulder = Vector2(0.6, 0.9)
	arm.wrist = wrist
	arm.shoulder_seen = 1.0
	arm.wrist_seen = 1.0
	arm.upper_seen = 1.0
	arm.lower_seen = 1.0
	arm.upper = Vector3(0.3, -0.9, 0.3).normalized()
	arm.lower = Vector3(0.1, 0.9, 0.3).normalized()
	return body


func _hand(wrist: Vector2, ms: int) -> HandTracker.Hand:
	var hand := HandTracker.Hand.new()
	if "ms" in hand:
		hand.set("ms", ms)
	hand.is_left = true
	hand.wrist = wrist
	hand.knuckle = wrist - Vector2(0, 0.1)
	# An open hand: the wrist, and five fingers of four joints.
	hand.joints.append(Vector3.ZERO)
	for finger in 5:
		for joint in 4:
			hand.joints.append(Vector3(0.04 - 0.02 * finger, 0.06 + 0.025 * joint, 0.002 * joint))
	return hand
