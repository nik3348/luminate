extends Node
## Gives characters known arm poses and checks where their bones point:
##   godot --path app res://test/arms_test.tscn -- /absolute/out.png [a.vrm ...]

const OUT := 0.7071
## Name, then upper arm and forearm of the left arm; the right arm mirrors it.
const POSES := [
	["down", Vector3(0.2, -0.98, 0), Vector3(0.1, -0.99, 0.1)],
	["out", Vector3(1, 0, 0), Vector3(1, 0, 0)],
	["wave", Vector3(OUT, -OUT, 0), Vector3(0.2, 0.98, 0)],
	["up", Vector3(0.3, 0.95, 0), Vector3(0, 1, 0)],
	["forward", Vector3(0, -0.5, 0.87), Vector3(0, 0, 1)],
	["crossed", Vector3(0.2, -0.9, 0.35), Vector3(-0.9, 0.2, 0.35)],
]
var failures := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var size := Vector2i(220, 330)
	var sheet := Image.create(size.x * POSES.size(), size.y * args.size(), false, Image.FORMAT_RGBA8)
	for row in args.size():
		var view := SubViewport.new()
		view.size = size
		view.own_world_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(view)
		var path: String = CharacterStore.SAMPLE if row == 0 else args[row]
		var model: Node3D = load(path).instantiate() if row == 0 else VrmLoader.load_file(path)
		view.add_child(model)
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var pose := BodyPose.new(skeleton)
		var head := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin.y
		var camera := Camera3D.new()
		camera.fov = 30
		camera.position = Vector3(0, head * 0.85, head * 3.0)
		view.add_child(camera)
		view.add_child(DirectionalLight3D.new())
		for column in POSES.size():
			var body := BodyTracker.Body.new()
			body.shoulders = Vector3(1, 0, 0) if column % 2 == 0 else Vector3(0.94, 0.17, -0.3)
			body.shoulders_seen = 1.0
			body.left = _arm(POSES[column], 1.0)
			body.right = _arm(POSES[column], -1.0)
			_settle(pose, body)
			for side in ["Left", "Right"]:
				var arm := body.left if side == "Left" else body.right
				_check(skeleton, "%s %s upper" % [POSES[column][0], side], side + "UpperArm", side + "LowerArm", arm.upper)
				_check(skeleton, "%s %s lower" % [POSES[column][0], side], side + "LowerArm", side + "Hand", arm.lower)
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(column * size.x, row * size.y))
		_without_elbow(skeleton)
		_settle(pose, null)
		_check(skeleton, "relaxes when nobody is seen", "LeftUpperArm", "LeftLowerArm", Vector3(cos(BodyPose.HANG), -sin(BodyPose.HANG), 0))
		view.free()
	sheet.save_png(args[0])
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


## Up close, elbows are often outside the picture while the hands are in it.
func _without_elbow(skeleton: Skeleton3D) -> void:
	var pose := BodyPose.new(skeleton)
	# From the shoulder to the wrist in metres: outwards, then up.
	for spot in [["on the chest", Vector2(-0.2, -0.25)], ["by the face", Vector2(0.1, 0.15)], ["in front of the face", Vector2(-0.15, 0.2)],
			["low and out", Vector2(0.25, -0.25)], ["out", Vector2(0.5, 0)], ["up", Vector2(0.05, 0.5)], ["too far", Vector2(0.8, 0.3)]]:
		var body := _seen_without_elbow(spot[1])
		_settle(pose, body)
		for side in ["Left", "Right"]:
			var outwards := 1.0 if side == "Left" else -1.0
			var at := func(bone: String) -> Vector3: return skeleton.get_bone_global_pose(skeleton.find_bone(side + bone)).origin
			var shoulder: Vector3 = at.call("UpperArm")
			var elbow: Vector3 = at.call("LowerArm")
			var wrist: Vector3 = at.call("Hand")
			# As if the character had the user's size.
			var size := 0.53 / (shoulder.distance_to(elbow) + elbow.distance_to(wrist))
			var got := Vector2((wrist - shoulder).x * outwards, (wrist - shoulder).y) * size
			var wanted: Vector2 = spot[1].limit_length(0.53)
			var off := got.distance_to(wanted) / 0.36
			_expect("%s %s: the wrist is %.2f shoulder widths from the user's" % [side, spot[0], off], off < 0.25)
			if spot[1].x < 0.2:
				var along := (elbow - shoulder).dot((wrist - shoulder).normalized())
				_expect("%s %s: the elbow is not above the arm's line" % [side, spot[0]], elbow.y <= (shoulder + (wrist - shoulder).normalized() * along).y + 0.001)
			if spot[0] == "on the chest":
				_expect("%s: the hand is in front of the body, not in it, %.2f m" % [side, wrist.z * size], wrist.z * size > 0.1)
	# Moving slowly must not make the elbow jump.
	var before: Array[Vector3] = []
	var jump := 0.0
	for i in 361:
		var now := BodyPose.reach(Vector2.ZERO, Vector2.from_angle(deg_to_rad(i)) * 0.3, 1.0, 1.0)
		if before:
			jump = maxf(jump, maxf(now[0].angle_to(before[0]), now[1].angle_to(before[1])))
		before = now
	_expect("the elbow moves smoothly, at most %.0f degrees per degree" % rad_to_deg(jump), jump < deg_to_rad(6))
	# Tracking misses arms now and then.
	var body := _seen_without_elbow(Vector2(0.1, 0.15))
	_settle(pose, body)
	var bone := skeleton.find_bone("LeftLowerArm")
	var held := skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	pose.follow(null)
	for i in 24:
		pose.update(1.0 / 60.0)
	var drift := rad_to_deg(held.angle_to(skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()))
	_expect("a gap of 0.4 s does not drop the arm, %.0f degrees" % drift, drift < 5.0)
	for i in 66:
		pose.update(1.0 / 60.0)
	_check(skeleton, "hangs after 1.5 s", "LeftUpperArm", "LeftLowerArm", Vector3(cos(BodyPose.HANG), -sin(BodyPose.HANG), 0))


func _seen_without_elbow(wrist: Vector2) -> BodyTracker.Body:
	var body := BodyTracker.Body.new()
	body.shoulders = Vector3(1, 0, 0)
	body.shoulders_seen = 1.0
	body.metre = 1.2
	for side: float in [1.0, -1.0]:
		var arm := BodyTracker.Arm.new()
		arm.shoulder = Vector2(0.5 + side * 0.2, 0.6)
		arm.wrist = arm.shoulder + Vector2(wrist.x * side, -wrist.y) * body.metre
		arm.shoulder_seen = 1.0
		arm.wrist_seen = 1.0
		if side > 0.0:
			body.left = arm
		else:
			body.right = arm
	return body


func _expect(what: String, ok: bool) -> void:
	if not ok:
		print("BAD  ", what)
		failures += 1


func _arm(pose: Array, side: float) -> BodyTracker.Arm:
	var arm := BodyTracker.Arm.new()
	arm.upper = (pose[1] * Vector3(side, 1, 1)).normalized()
	arm.lower = (pose[2] * Vector3(side, 1, 1)).normalized()
	arm.upper_seen = 1.0
	arm.lower_seen = 1.0
	return arm


func _settle(pose: BodyPose, body: BodyTracker.Body) -> void:
	pose.follow(body)
	for i in 120:
		pose.update(1.0 / 60.0)


func _check(skeleton: Skeleton3D, what: String, from: String, to: String, wanted: Vector3) -> void:
	var a := skeleton.get_bone_global_pose(skeleton.find_bone(from)).origin
	var b := skeleton.get_bone_global_pose(skeleton.find_bone(to)).origin
	var off := rad_to_deg((b - a).angle_to(wanted))
	if off > 2.0:
		print("BAD  %s is %.0f degrees off" % [what, off])
		failures += 1
