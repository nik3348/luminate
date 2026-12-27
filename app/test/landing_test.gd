extends Node
## Checks that a character's hands are drawn over the user's hands, for a person
## of ordinary size in front of the camera:
##   godot --path app res://test/landing_test.tscn -- /absolute/out.png [a.vrm ...]

const PICTURE := Rect2(0, 100, 540, 720) # As in Wide.
## From the shoulder: the elbow, then the wrist, in metres. The left arm; the
## right one mirrors it. Then whether every character's arms are long enough.
const SPOTS := [
	["beside the face", Vector3(0.12, -0.24, 0.08), Vector3(0.14, 0.0, 0.15)],
	["in front of the chest", Vector3(0.05, -0.25, 0.11), Vector3(-0.08, -0.08, 0.25)],
	["low", Vector3(0.05, -0.27, 0.05), Vector3(0.02, -0.33, 0.28)],
	["out", Vector3(0.24, -0.1, 0.1), Vector3(0.36, 0.09, 0.18)],
	["above the head", Vector3(0.17, 0.2, 0.1), Vector3(0.1, 0.43, 0.13)],
]
var failures := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var sheet := Image.create(270 * SPOTS.size(), 603 * maxi(args.size(), 1), false, Image.FORMAT_RGBA8)
	for row in args.size():
		var view := AvatarView.new()
		add_child(view)
		view.picture = Rect2(PICTURE.position / view.size, PICTURE.size / view.size)
		view.show_model(load(CharacterStore.SAMPLE).instantiate() if row == 0 else VrmLoader.load_file(args[row]))
		var name := "sample" if row == 0 else args[row].get_file()
		for column in SPOTS.size():
			var spot: Array = SPOTS[column]
			var centimetres := _centimetre()
			var face := _face()
			var body := _body(spot, centimetres)
			var hands := [_hand(body.left, true, body.metre), _hand(body.right, false, body.metre)]
			for i in 60:
				view.follow(face, PICTURE)
				view.follow_body(body, PICTURE)
				view.follow_hands(hands)
				view._process(1.0 / 60.0)
			for i in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var shot := get_viewport().get_texture().get_image()
			for hand: HandTracker.Hand in hands:
				var side := "Left" if hand.is_left else "Right"
				var wanted := PICTURE.position + hand.knuckle * PICTURE.size.x
				var bone := view.skeleton.find_bone(side + "MiddleProximal")
				var got: Vector2 = view._camera.unproject_position(view.skeleton.global_transform * view.skeleton.get_bone_global_pose(bone).origin)
				var off := (got - wanted) / centimetres
				_expect("%s, %s, %s: %.1f cm to the side, %.1f cm %s" % [name, spot[0], side, off.x, absf(off.y), "too low" if off.y > 0.0 else "too high"] + (", arm at full stretch" if _is_straight(view.skeleton, side) else ""), off.length() < 2.0 or _is_straight(view.skeleton, side))
				if spot[0] == "in front of the chest" or spot[0] == "low":
					var arm := view.body_pose._limbs[0]
					var length := view.skeleton.get_bone_global_rest(arm.upper_bone).origin.distance_to(view.skeleton.get_bone_global_rest(arm.hand_bone).origin)
					var depth := _depth(view, side) / length
					_expect("%s, %s, %s: the hand is %.2f arm lengths in front" % [name, spot[0], side, depth], depth > 0.3)
				shot.convert(Image.FORMAT_RGBA8)
				shot.fill_rect(Rect2i(Vector2i(wanted * Vector2(shot.get_size()) / view.size) - Vector2i(7, 7), Vector2i(14, 14)), Color.RED)
			shot.resize(270, 603)
			sheet.blit_rect(shot, Rect2i(0, 0, 270, 603), Vector2i(column * 270, row * 603))
		await _nearer(view, name, args[0])
		_smoothness(view, name)
		_dragged(view, name)
		_past_shoulder(view, name)
		view.free()
	sheet.save_png(args[0])
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


## Some characters' arms are too short to get there.
func _is_straight(skeleton: Skeleton3D, side: String) -> bool:
	var joints := [side + "UpperArm", side + "LowerArm", side + "Hand"].map(
			func(bone: String) -> Vector3: return skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin)
	return joints[0].distance_to(joints[2]) > (joints[0].distance_to(joints[1]) + joints[1].distance_to(joints[2])) * 0.99


## A hand close to the shoulder that moves from behind it to the front.
func _past_shoulder(view: AvatarView, name: String) -> void:
	var limb: BodyPose.Limb = view.body_pose._limbs[0]
	var shoulder := view.skeleton.get_bone_global_pose(limb.upper_bone).origin
	var length := view.skeleton.get_bone_global_rest(limb.upper_bone).origin.distance_to(view.skeleton.get_bone_global_rest(limb.hand_bone).origin)
	var real := view.body_pose.point_at
	var worst := 0.0
	for sideways: float in [0.05, 0.2, 0.3, 0.38]:
		view.body_pose.point_at = func(_spot: Vector2, depth: float) -> Vector3: return Vector3(shoulder.x + length * sideways, shoulder.y, depth)
		limb.hand.weight = 0.0
		limb.weight_lower = 1.0
		var before: Array[Vector3] = []
		for i in 201:
			var depth := lerpf(-0.6, 0.6, i / 200.0)
			limb.upper = Vector3(0.3, -0.4, depth).normalized()
			limb.lower = Vector3(0.3, 0.4, depth).normalized()
			var now := view.body_pose._land(limb)
			if before:
				worst = maxf(worst, maxf(now[0].angle_to(before[0]), now[1].angle_to(before[1])))
			before = now
	view.body_pose.point_at = real
	_expect("%s: no jump as a hand passes the shoulder, %.0f degrees" % [name, rad_to_deg(worst)], worst < deg_to_rad(12))


## Dragging fits the head and body. The hands stay on the user's, unless the
## character has been put somewhere else altogether.
func _dragged(view: AvatarView, name: String) -> void:
	var body := _body(SPOTS[1], _centimetre())
	var hands := [_hand(body.left, true, body.metre), _hand(body.right, false, body.metre)]
	var off := {}
	var straight := {}
	for distance: float in [0.0, -17.0, 60.0]:
		view.nudge = Vector2(0, distance)
		for i in 90:
			view.follow(_face(), PICTURE)
			view.follow_body(body, PICTURE)
			view.follow_hands(hands)
			view._process(1.0 / 60.0)
		var knuckle := view.skeleton.get_bone_global_pose(view.skeleton.find_bone("LeftMiddleProximal")).origin
		var got := view._camera.unproject_position(view.skeleton.global_transform * knuckle)
		straight[distance] = _is_straight(view.skeleton, "Left")
		off[distance] = (got.y - PICTURE.position.y - hands[0].knuckle.y * PICTURE.size.x) / _centimetre()
	view.nudge = Vector2.ZERO
	_expect("%s: dragged 17 cm up, the hand is %.1f cm lower than the user's" % [name, off[-17.0]] + (", arm at full stretch" if straight[-17.0] else ""), absf(off[-17.0]) < 2.0 or straight[-17.0])
	_expect("%s: dragged 60 cm down, the hand goes along, %.0f cm" % [name, off[60.0]], off[60.0] > 50.0)


## Moves the hands from spot to spot, one second each, with tracking's small errors.
func _smoothness(view: AvatarView, name: String) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 1
	var before := {}
	var fastest := 0.0
	var where := ""
	for frame in 60 * SPOTS.size():
		var from: Array = SPOTS[frame / 60]
		var to: Array = SPOTS[(frame / 60 + 1) % SPOTS.size()]
		var part := smoothstep(0.0, 1.0, frame % 60 / 60.0)
		if frame % 5 == 0: # Results come about 12 times a second.
			var elbow := (from[1] as Vector3).slerp(to[1], part)
			var wrist := elbow + (from[2] - from[1] as Vector3).slerp(to[2] - to[1], part)
			for i in 3:
				wrist[i] += random.randfn(0.0, 0.005)
			var body := _body(["", elbow, wrist], _centimetre())
			view.follow(_face(), PICTURE)
			view.follow_body(body, PICTURE)
			view.follow_hands([_hand(body.left, true, body.metre), _hand(body.right, false, body.metre)])
		view._process(1.0 / 60.0)
		for bone in ["LeftUpperArm", "LeftLowerArm", "RightUpperArm", "RightLowerArm"]:
			var next: String = bone.replace("Lower", "Hand").replace("Upper", "Lower").replace("HandArm", "Hand")
			var line := (view.skeleton.get_bone_global_pose(view.skeleton.find_bone(next)).origin - view.skeleton.get_bone_global_pose(view.skeleton.find_bone(bone)).origin).normalized()
			if frame > 60:
				if line.angle_to(before[bone]) > fastest:
					fastest = line.angle_to(before[bone])
					where = "%s, %s to %s" % [bone, from[0], to[0]]
			before[bone] = line
	_expect("%s: arms move without jumps, at most %.0f degrees in a frame (%s)" % [name, rad_to_deg(fastest), where], fastest < deg_to_rad(12))


## A hand that comes towards the camera grows, as the user's does. The face stays.
func _nearer(view: AvatarView, name: String, out: String) -> void:
	var spot: Array = SPOTS[0]
	var sizes := []
	var depths := []
	var eyes := []
	var last: Vector2 # Where the left hand should be in the end.
	var sheet := Image.create(270 * 4, 603, false, Image.FORMAT_RGBA8)
	for ahead: float in [0.05, 0.15, 0.25, 0.35]:
		var body := _body(spot, _centimetre())
		var hands := [_hand(body.left, true, body.metre), _hand(body.right, false, body.metre)]
		for hand: HandTracker.Hand in hands:
			hand.metre = body.metre * 69.0 / (74.0 - ahead * 100.0)
			hand.knuckle = hand.wrist + (hand.knuckle - hand.wrist) * hand.metre / body.metre
		last = PICTURE.position + hands[0].knuckle * PICTURE.size.x
		for i in 90:
			view.follow(_face(), PICTURE)
			view.follow_body(body, PICTURE)
			view.follow_hands(hands)
			view._process(1.0 / 60.0)
		var at := func(bone: String) -> Vector3: return view.skeleton.get_bone_global_pose(view.skeleton.find_bone(bone)).origin
		var on_screen := func(point: Vector3) -> Vector2: return view._camera.unproject_position(view.skeleton.global_transform * point)
		var hand: Vector3 = at.call("LeftHand")
		sizes.append(on_screen.call(hand + Vector3(0.05, 0, 0)).distance_to(on_screen.call(hand - Vector3(0.05, 0, 0))))
		depths.append(hand.z - at.call("LeftUpperArm").z)
		eyes.append(on_screen.call(at.call("Head") + view._turn * view._eyes))
		for i in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		shot.resize(270, 603)
		sheet.blit_rect(shot, Rect2i(0, 0, 270, 603), Vector2i(270 * (sizes.size() - 1), 0))
	sheet.save_png(out.replace(".png", "_nearer_%s.png" % name.get_basename()))
	var grown: float = sizes[3] / sizes[0]
	var straight := _is_straight(view.skeleton, "Left")
	var spot_off: float = view._camera.unproject_position(view.skeleton.global_transform * view.skeleton.get_bone_global_pose(view.skeleton.find_bone("LeftMiddleProximal")).origin).distance_to(last) / _centimetre()
	_expect("%s: and stays over the user's, %.1f cm off" % [name, spot_off], spot_off < 2.5)
	_expect("%s: 30 cm nearer, the user's hand grows 1.77 times and the character's %.2f" % [name, grown] + (", arm at full stretch" if straight else ""), (grown > 1.4 or straight) and grown < 2.1)
	_expect("%s: every step brings it closer, %s" % [name, depths.map(func(d: float) -> float: return snappedf(d, 0.01))], depths[0] < depths[1] and depths[1] < depths[2] and (depths[2] < depths[3] or straight))
	_expect("%s: the face stays where it is" % name, eyes[0].distance_to(eyes[3]) < 1.0)


## Pixels in a centimetre at the person.
func _centimetre() -> float:
	return PICTURE.size.y / (2.0 * 69.0 * tan(deg_to_rad(FaceTracker.FOV) / 2.0))


func _face() -> FaceTracker.Face:
	var face := FaceTracker.Face.new()
	face.eyes = Vector2(0.5, 0.35)
	face.distance = 69.0
	return face


func _body(spot: Array, centimetres: float) -> BodyTracker.Body:
	var body := BodyTracker.Body.new()
	body.shoulders = Vector3(1, 0, 0)
	body.shoulders_seen = 1.0
	body.scale = centimetres * 100.0 / PICTURE.size.y
	body.metre = centimetres * 100.0 / PICTURE.size.x
	body.eyes = Vector2(0.5, 0.35)
	body.left = _arm(spot, 1.0, body.metre)
	body.right = _arm(spot, -1.0, body.metre)
	return body


func _arm(spot: Array, side: float, metre: float) -> BodyTracker.Arm:
	var mirror := Vector3(side, 1, 1)
	var arm := BodyTracker.Arm.new()
	arm.upper = (spot[1] * mirror).normalized()
	arm.lower = ((spot[2] - spot[1]) * mirror).normalized()
	arm.shoulder = Vector2(0.5, 0.35 * PICTURE.size.y / PICTURE.size.x) + Vector2(0.18 * side, 0.22) * metre
	arm.wrist = arm.shoulder + Vector2(spot[2].x * side, -spot[2].y) * metre
	arm.upper_seen = 1.0
	arm.lower_seen = 1.0
	arm.shoulder_seen = 1.0
	arm.wrist_seen = 1.0
	return arm


## An open hand, held up with its palm to the camera.
func _hand(arm: BodyTracker.Arm, is_left: bool, metre: float) -> HandTracker.Hand:
	var hand := HandTracker.Hand.new()
	hand.is_left = is_left
	hand.wrist = arm.wrist
	var thumb := -1.0 if is_left else 1.0 # Towards the head.
	hand.joints.append(Vector3.ZERO)
	for i in 4:
		hand.joints.append(Vector3(thumb * (0.03 + 0.012 * i), 0.025 + 0.02 * i, 0.0))
	for finger in 4:
		for i in 4:
			hand.joints.append(Vector3(thumb * (0.025 - 0.018 * finger), 0.09 + 0.028 * i, 0.0))
	hand.knuckle = hand.wrist + Vector2(hand.joints[9].x, -hand.joints[9].y) * metre
	return hand


## Hands in front of the user must not end up inside the character.
func _depth(view: AvatarView, side: String) -> float:
	var at := func(bone: String) -> float: return view.skeleton.get_bone_global_pose(view.skeleton.find_bone(bone)).origin.z
	return at.call(side + "Hand") - at.call(side + "UpperArm")


func _expect(what: String, ok: bool) -> void:
	if not ok:
		print("BAD  ", what)
		failures += 1
	else:
		print("ok   ", what)
