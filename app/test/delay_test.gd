extends "res://test/base_test.gd"
## How far behind the shown picture the character's hand is when the user's moves fast, with
## the picture held back as in CameraView, and the tracking's real
## rhythm: the hand model answers late and loses a fast hand, the body model does not.
##   godot --path app res://test/delay_test.tscn

## As measured on the phone, roughly: how long each model takes, and the camera and copying before it.
const HAND_TIME := 0.056
const BODY_TIME := 0.035
const COPY_TIME := 0.035
const BLUR := 0.9 # Picture widths a second at which the hand model loses a hand.
const CAMERAS := [30.0, 20.0] # Pictures a second, in good and in bad conditions.
const OFFSET := Vector2(0.04, 0.05) # The two models never agree exactly.

## The most that is good enough, in seconds, for a move that takes so long. Early is as bad
## as late. Before the picture was held back, they were up to 0.13 late, and flicks 0.17.
const LATE := {0.15: 0.05, 0.25: 0.05, 0.4: 0.04, 0.8: 0.03}
## How rough the drawn movement may be: its acceleration beyond the user's, in picture widths/s².
## It was 16 before hands glided, and 56 when they followed every result at once.
const ROUGH := 10.0
var camera := 30.0
## Whether pictures and answers come at uneven times and both models tremble, as on the phone.
var uneven := false


func _ready() -> void:
	var skeleton: Skeleton3D = load(CharacterStore.SAMPLE).instantiate().find_children("*", "Skeleton3D", true, false)[0]
	var tries := 0
	# Half a picture width to the side within the given time, and still before and after.
	for time: float in LATE.keys() + LATE.keys():
		camera = CAMERAS[int(tries >= LATE.size())]
		tries += 1
		var path := func(t: float) -> Vector2: return Vector2(0.45 + 0.4 * smoothstep(1.0, 1.0 + time, t), 0.7)
		var run := _follow(skeleton, path, 0.0, 2.6)
		var delay := _delay(run)
		check("camera %d fps, moving within %.2f s: %.0f ms late" % [camera, time, delay * 1000], absf(delay) < LATE[time])
		var over := 0.0
		for sample: Array in run:
			over = maxf(over, sample[1].x - 0.85)
		check("  does not shoot past the hand, %.3f" % over, over < 0.02)
		check("  ends on the hand", run[-1][1].distance_to(path.call(2.6)) < 0.005)
	for fps: float in CAMERAS:
		camera = fps
		var wave := func(t: float) -> Vector2: return Vector2(0.6 + 0.12 * sin(t * TAU * 1.2), 0.7)
		var error := 0.0
		var widest := 0.0
		var samples := _follow(skeleton, wave, 0.0, 4.0).filter(func(sample: Array) -> bool: return sample[0] > 1.0)
		for sample: Array in samples:
			error += absf(sample[1].x - sample[2].x) / samples.size()
			widest = maxf(widest, absf(sample[1].x - 0.6))
		check("camera %d fps, waving: %.3f off on average, %.2f as wide" % [fps, error, widest / 0.12], error < 0.03 and widest < 0.14)
	uneven = true
	for fps: float in CAMERAS:
		camera = fps
		for speed: float in [0.4, 0.8, 1.2]:
			var wave := func(t: float) -> Vector2: return Vector2(0.6 + 0.12 * sin(t * TAU * speed), 0.7)
			var run := _follow(skeleton, wave, 0.008, 8.0)
			var rough := _roughness(run, wave)
			var error := 0.0
			for sample: Array in run:
				error += absf(sample[1].x - sample[2].x) / run.size()
			check("camera %d fps, waving %.1f times a second, uneven: %.1f rough, %.3f off" % [fps, speed, rough, error], rough < ROUGH and error < 0.04)
	uneven = false
	camera = CAMERAS[0]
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
	_head()
	finish()


## The head has to be on the shown picture too, which is older than the newest result.
func _head() -> void:
	var view := AvatarView.new()
	view.size = Vector2(540, 960)
	add_child(view)
	view.show_model(load(CharacterStore.SAMPLE).instantiate())
	view.set_process(false)
	var place := func(ms: int) -> float: return 0.5 + 0.2 * sin(ms / 1000.0 * TAU * 0.8)
	var error := 0.0
	var count := 0
	for i in 240:
		var now := 5000 + roundi(i * 1000 / 60.0)
		if i % 2 == 0: # Its result takes 80 ms.
			var face := FaceTracker.Face.new()
			face.ms = now - 80
			face.eyes = Vector2(place.call(now - 80), 0.4)
			face.distance = 50.0
			face.rotation = Quaternion.IDENTITY
			view.follow(face, Rect2(Vector2.ZERO, view.size))
		view.shown_ms = now - CameraView.HOLD_MS
		view._process(1.0 / 60.0)
		if i > 60:
			error += absf(view._screen.x - place.call(view.shown_ms))
			count += 1
	check("a moving head is %.4f off the shown picture" % (error / count), error / count < 0.012)
	view.free()


## Average time by which the hand follows the path, as the area between the two.
func _delay(run: Array) -> float:
	var area := 0.0
	for sample: Array in run:
		if sample[0] > 0.9:
			area += (sample[2].x - sample[1].x) / 60.0
	return area / 0.4


## How much the hand's speed jumps about, apart from what the path itself does.
func _roughness(run: Array, path: Callable) -> float:
	var sum := 0.0
	var count := 0
	for i in range(60, run.size() - 1):
		var drawn: Vector2 = run[i + 1][1] - 2.0 * run[i][1] + run[i - 1][1]
		var real: Vector2 = path.call(run[i + 1][0]) - 2.0 * path.call(run[i][0]) + path.call(run[i - 1][0])
		sum += ((drawn - real) * 3600.0).length_squared()
		count += 1
	return sqrt(sum / count)


## Returns the time that is shown, the place of the character's hand, and that of the user's
## on the shown picture, 60 times a second.
func _follow(skeleton: Skeleton3D, path: Callable, noise: float, length: float, jumps := false) -> Array:
	seed(1)
	var pose := BodyPose.new(skeleton)
	var waiting := [] # Results still being worked out: when they are ready, and what.
	var out := []
	var pictures := [] # When each came, and where the hand is on it.
	var next := {picture = 0.0, body = 0.0, hand = 0.0}
	var t := 0.0
	while t < length:
		if t >= next.picture:
			# The app only learns of a picture some time after it was taken.
			var at: Vector2 = path.call(next.picture - randf_range(0.0, 0.015) if uneven else t)
			next.picture += 1.0 / camera
			pictures.append([t, at])
			var slower := randf_range(0.6, 1.6) if uneven else 1.0
			var ms := roundi(t * 1000) + 5000
			if t >= next.body - 0.001:
				next.body = t + (BodyTracker.HURRY_MS if pose.hurries() else BodyTracker.MIN_INTERVAL_MS) / 1000.0
				var wrist := at + OFFSET + Vector2(randf_range(-noise, noise), randf_range(-noise, noise))
				if jumps and t > 1.5 and t < 1.8:
					wrist += Vector2(-0.2, 0.35)
				waiting.append([t + COPY_TIME + BODY_TIME * slower, _body(wrist, ms)])
			if t >= next.hand - 0.001:
				next.hand = t + (HandTracker.HURRY_MS if pose.hurries() else HandTracker.MIN_INTERVAL_MS) / 1000.0
				var speed: float = path.call(t + 0.01).distance_to(path.call(t - 0.01)) / 0.02
				var seen := at + (Vector2(randf_range(-noise, noise), randf_range(-noise, noise)) * 0.3 if uneven else Vector2.ZERO)
				waiting.append([t + COPY_TIME + HAND_TIME * slower, [_hand(seen, ms)] if speed < BLUR else []])
		for result: Array in waiting.duplicate():
			if result[0] <= t:
				waiting.erase(result)
				if result[1] is Array:
					pose.follow_hands(result[1])
				else:
					pose.follow(result[1])
		while pictures.size() > 1 and pictures[1][0] <= t - CameraView.HOLD_MS / 1000.0:
			pictures.pop_front()
		pose.shown_ms = roundi(pictures[0][0] * 1000) + 5000
		pose.update(1.0 / 60.0)
		out.append([t - CameraView.HOLD_MS / 1000.0, pose._limbs[0].spot, pictures[0][1]])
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
