extends "res://test/base_test.gd"
## Hands behind the back, and poses that look a little like it:
##   godot --path app res://test/behind_test.tscn -- /absolute/out.png [a.vrm ...]

## Both arms as the body model saw them on photos: elbow and wrist from the shoulder, in
## shoulder widths, outwards and down, and how sure it was of the wrist.
const BEHIND := [
	[Vector2(0.29, 0.76), Vector2(-0.05, 0.97), 0.99, Vector2(0.26, 0.72), Vector2(0.02, 0.95), 0.97],
	[Vector2(0.11, 0.80), Vector2(0.01, 1.21), 0.84, Vector2(0.19, 0.79), Vector2(-0.11, 0.98), 0.76],
	[Vector2(0.11, 0.75), Vector2(-0.21, 0.81), 0.88, Vector2(0.11, 0.77), Vector2(-0.19, 0.94), 0.86],
	[Vector2(0.10, 0.74), Vector2(-0.02, 1.03), 0.93, Vector2(0.19, 0.77), Vector2(0.01, 0.76), 0.86],
	[Vector2(0.08, 0.71), Vector2(-0.02, 1.20), 0.37, Vector2(0.18, 0.66), Vector2(0.11, 0.94), 0.27],
	[Vector2(0.09, 0.76), Vector2(0.00, 1.28), 0.87, Vector2(0.02, 0.71), Vector2(-0.06, 0.36), 0.88],
	[Vector2(0.08, 0.69), Vector2(-0.04, 1.16), 0.97, Vector2(0.16, 0.71), Vector2(0.01, 1.17), 0.90],
]
## None of these is, even when the hand model finds no hands.
const NOT_BEHIND := {
	"folded": [Vector2(0.47, 0.92), Vector2(-0.23, 1.06), 0.76, Vector2(-0.23, 1.26), Vector2(-1.18, 1.20), 0.84],
	"folded high": [Vector2(-0.05, 0.78), Vector2(-0.84, 0.74), 0.68, Vector2(0.14, 0.77), Vector2(-0.66, 0.70), 0.86],
	"folded, one hidden": [Vector2(0.04, 0.85), Vector2(-0.98, 0.94), 0.94, Vector2(0.32, 0.74), Vector2(-0.22, 0.82), 0.95],
	"in pockets": [Vector2(0.13, 0.69), Vector2(0.11, 1.28), 0.90, Vector2(0.16, 0.67), Vector2(0.13, 1.25), 0.89],
	"hanging": [Vector2(0.12, 0.80), Vector2(0.17, 1.50), 0.9, Vector2(0.12, 0.80), Vector2(0.17, 1.50), 0.9],
	"raised": [Vector2(0.35, 0.60), Vector2(0.30, -0.20), 0.9, Vector2(0.35, 0.60), Vector2(0.30, -0.20), 0.9],
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var size := Vector2i(300, 420)
	var sheet := Image.create(size.x * 4, size.y * args.size(), false, Image.FORMAT_RGBA8)
	for row in args.size():
		var view := SubViewport.new()
		view.size = size
		view.own_world_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(view)
		var model: Node3D = load(CharacterStore.SAMPLE).instantiate() if row == 0 else VrmLoader.load_file(args[row])
		var name := "sample" if row == 0 else args[row].get_file()
		view.add_child(model)
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		if row == 0:
			_recognised(skeleton)
		var head := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin.y
		var camera := Camera3D.new()
		camera.fov = 25
		view.add_child(camera)
		view.add_child(DirectionalLight3D.new())
		var pose := BodyPose.new(skeleton)
		_moves(skeleton, pose, name)
		# From the front, the side, behind, and turned.
		for column in 4:
			var body := _body(BEHIND[0])
			if column == 3:
				body.shoulders = Vector3(0.85, 0, -0.5)
			for i in 90:
				_track(pose, body, [], i)
			camera.position = Vector3(0, head * 0.75, 0) + Vector3.BACK.rotated(Vector3.UP, [0.0, PI / 2, PI, 0.0][column]) * head * 2.6
			camera.look_at(Vector3(0, head * 0.75, 0))
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(column * size.x, row * size.y))
		view.free()
	sheet.save_png(args[0])
	finish()


func _recognised(skeleton: Skeleton3D) -> void:
	for i in BEHIND.size():
		var pose := BodyPose.new(skeleton)
		for frame in 90:
			_track(pose, _body(BEHIND[i]), [], frame)
		check("photo %d: both hands are behind the back" % i, pose._limbs[0].behind and pose._limbs[1].behind)
	for what: String in NOT_BEHIND:
		var pose := BodyPose.new(skeleton)
		for frame in 90:
			_track(pose, _body(NOT_BEHIND[what]), [], frame)
		check("not when they are %s" % what, not pose._limbs[0].behind and not pose._limbs[1].behind)
	# The same arms, but the hand model sees the hands, or one of them.
	var pose := BodyPose.new(skeleton)
	var body := _body(BEHIND[0])
	for frame in 90:
		_track(pose, body, [_hand(body.left, true), _hand(body.right, false)], frame)
	check("not when the hands are seen", not pose._limbs[0].behind and not pose._limbs[1].behind)
	for frame in 90:
		_track(pose, body, [_hand(body.right, false)], frame)
	check("one hand can be behind by itself", pose._limbs[0].behind and not pose._limbs[1].behind)
	# It stays there while the other one waves, also when the body model puts it on that one, or
	# when that one is found twice, or once taken for it.
	var steady := true
	var together := false
	for frame in 240:
		var wave := _body(BEHIND[0])
		wave.right.wrist = Vector2(0.5 + 0.15 * sin(frame / 15.0), 0.55)
		wave.ms = body.ms + frame * 16
		var seen := [_hand(wave.right, false)]
		if frame / 6 % 5 == 1:
			seen.append(_hand(wave.right, frame / 6 % 2 == 0))
			seen[1].wrist += Vector2(0.01, 0.005)
		elif frame / 6 % 9 == 2:
			seen[0].is_left = true
		if frame / 20 % 2:
			wave.left.wrist = wave.right.wrist
		if frame % 4 == 0:
			pose.follow(wave)
		if frame % 6 == 0:
			pose.follow_hands(seen)
		pose.update(1.0 / 60.0)
		steady = steady and pose._limbs[0].behind and not pose._limbs[1].behind
		together = together or pose._limbs[0].weight_behind < 1.0
	check("it stays there while the other one waves", steady and not together)
	for frame in 30: # Now both are in front.
		_track(pose, body, [_hand(body.left, true), _hand(body.right, false)], frame)
	check("and comes back when it is seen again", not pose._limbs[0].behind and pose._limbs[0].weight_behind == 0.0)
	# In front, a hand that is found twice is still one hand.
	pose = BodyPose.new(skeleton)
	var apart := _body([Vector2(0.3, 0.6), Vector2(0.2, 0.1), 0.9, Vector2(0.3, 0.6), Vector2(0.2, 0.1), 0.9])
	for frame in 60:
		_track(pose, apart, [_hand(apart.left, true), _hand(apart.right, false)], frame)
	var place := pose._limbs[1].goal_spot
	for frame in 12:
		_track(pose, apart, [_hand(apart.left, true), _hand(apart.left, true)], frame)
	check("a hand found twice does not get both arms", pose._limbs[1].goal_spot.distance_to(place) < 0.02 and pose._limbs[1].missed > 0)
	# Folded hands are two, close together.
	var folded := _body([Vector2(0.3, 0.7), Vector2(-0.45, 0.6), 0.9, Vector2(0.3, 0.7), Vector2(-0.45, 0.6), 0.9])
	for frame in 90:
		_track(pose, folded, [_hand(folded.left, true)], frame)
	check("folded hands stay folded when only one is found", pose._limbs[1].follow_lower and not pose._limbs[1].behind and pose._limbs[1].goal_spot.distance_to(folded.right.wrist) < 0.05)
	pose = BodyPose.new(skeleton)
	for frame in 90: # Found in two of three pictures.
		_track(pose, body, [] if frame / 6 % 3 == 0 else [_hand(body.left, true), _hand(body.right, false)], frame)
		if pose._limbs[0].behind:
			break
	check("a hand that is missed now and then stays in front", not pose._limbs[0].behind)


## To the back and out again: the arms end up in the right place, and get there without
## jumping or passing through the body.
func _moves(skeleton: Skeleton3D, pose: BodyPose, name: String) -> void:
	var at := func(bone: String) -> Vector3: return skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
	var front := _body([Vector2(0.33, 0.81), Vector2(-0.19, 0.81), 1.0, Vector2(0.33, 0.81), Vector2(-0.19, 0.81), 1.0])
	for side in ["left", "right"]:
		var arm: BodyTracker.Arm = front.get(side)
		arm.lower = Vector3(-0.6 if side == "left" else 0.6, 0.0, 0.8)
	for i in 60:
		_track(pose, front, [_hand(front.left, true), _hand(front.right, false)], i)
	check("%s: in front at first" % name, at.call("LeftHand").z > at.call("LeftUpperArm").z)
	var behind := _body(BEHIND[0])
	var width: float = at.call("LeftUpperArm").distance_to(at.call("RightUpperArm"))
	var length: float = at.call("LeftUpperArm").distance_to(at.call("LeftLowerArm")) + at.call("LeftLowerArm").distance_to(at.call("LeftHand"))
	var fastest := 0.0
	var inside := 0.0
	var wait := -1
	var before := {}
	for i in 240:
		if i < 120:
			_track(pose, behind, [], i)
			if wait < 0 and pose._limbs[0].weight_behind == 1.0:
				wait = i
		else:
			_track(pose, front, [_hand(front.left, true), _hand(front.right, false)], i)
		var hips: Vector3 = at.call("Hips")
		for side in ["Left", "Right"]:
			var hand: Vector3 = at.call(side + "Hand")
			if i > 0:
				fastest = maxf(fastest, hand.distance_to(before[side]) / length)
			before[side] = hand
			if absf(hand.z - hips.z) < 0.1 * width: # As deep as the middle of the body.
				inside = maxf(inside, 0.45 * width - absf(hand.x - hips.x))
		if i == 119:
			for side in ["Left", "Right"]:
				var hand: Vector3 = at.call(side + "Hand")
				check("%s: the %s hand is %.2f shoulder widths behind the hips, %.2f from the middle" % [name, side.to_lower(), (hips.z - hand.z) / width, absf(hand.x) / width],
						hips.z - hand.z > 0.2 * width and absf(hand.x) < 0.35 * width)
	check("%s: they get there in %.1f s" % [name, wait / 60.0], wait > 0 and wait < 66)
	check("%s: without jumping, at most %.2f arm lengths in a frame" % [name, fastest], fastest < 0.2)
	check("%s: and round the body, %.2f in it" % [name, inside / width], inside <= 0.0)
	check("%s: and come back" % name, at.call("LeftHand").z > at.call("LeftUpperArm").z)


## One drawing, with results as often as on the phone.
func _track(pose: BodyPose, body: BodyTracker.Body, hands: Array, frame: int) -> void:
	if frame % 4 == 0:
		body.ms += 67
		pose.follow(body)
	if frame % 6 == 0:
		for hand: HandTracker.Hand in hands:
			hand.ms = body.ms
		pose.follow_hands(hands)
	pose.update(1.0 / 60.0)


func _body(arms: Array) -> BodyTracker.Body:
	var body := BodyTracker.Body.new()
	body.shoulders = Vector3(1, 0, 0)
	body.shoulders_seen = 1.0
	body.metre = 0.8
	body.left = _arm(arms.slice(0, 3), 1.0)
	body.right = _arm(arms.slice(3), -1.0)
	return body


func _arm(seen: Array, side: float) -> BodyTracker.Arm:
	const WIDTH := 0.28 # Of the shoulders, in widths of the picture.
	var arm := BodyTracker.Arm.new()
	arm.shoulder = Vector2(0.5 + side * WIDTH / 2.0, 0.6)
	arm.elbow = arm.shoulder + seen[0] * Vector2(side, 1) * WIDTH
	arm.wrist = arm.shoulder + seen[1] * Vector2(side, 1) * WIDTH
	arm.shoulder_seen = 1.0
	arm.upper_seen = 0.95
	arm.wrist_seen = seen[2]
	arm.lower_seen = seen[2]
	# The body model says that hidden hands are in front.
	arm.upper = Vector3(seen[0].x * side, -seen[0].y, 0.0).normalized()
	arm.lower = Vector3((seen[1].x - seen[0].x) * side, seen[0].y - seen[1].y, 0.4).normalized()
	return arm


func _hand(arm: BodyTracker.Arm, left: bool) -> HandTracker.Hand:
	var hand := HandTracker.Hand.new()
	hand.is_left = left
	hand.wrist = arm.wrist
	hand.knuckle = arm.wrist - Vector2(0, 0.05)
	hand.joints.append(Vector3.ZERO)
	for finger in 5:
		for joint in 4:
			hand.joints.append(Vector3(0.04 - 0.02 * finger, 0.06 + 0.025 * joint, 0.002 * joint))
	return hand
