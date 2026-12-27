extends Node
## Gives characters known leg poses and checks where their bones point:
##   godot --path app res://test/legs_test.tscn -- /absolute/out.png [a.vrm ...]

## Name, then thigh and shin of the left leg, then of the right.
const POSES := [
	["stand", Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, -1, 0)],
	["wide", Vector3(0.5, -0.87, 0), Vector3(0.5, -0.87, 0), Vector3(-0.5, -0.87, 0), Vector3(-0.5, -0.87, 0)],
	["squat", Vector3(0.4, -0.2, 0.9), Vector3(0, -0.95, -0.3), Vector3(-0.4, -0.2, 0.9), Vector3(0, -0.95, -0.3)],
	["knee up", Vector3(0.1, 0.1, 1), Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, -1, 0)],
	["kick right", Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(-0.9, -0.4, 0.2), Vector3(-0.9, -0.4, 0.2)],
]
var failures := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var size := Vector2i(240, 360)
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
		camera.position = Vector3(0, head * 0.6, head * 3.4)
		view.add_child(camera)
		view.add_child(DirectionalLight3D.new())
		for column in POSES.size():
			var data: Array = POSES[column]
			var body := _body(data[1], data[2], data[3], data[4])
			if data[0] == "squat":
				body.spine = Vector3(0, 0.9, 0.5)
			_settle(pose, body)
			check(data[0] + " is seen whole", pose.legs.is_whole())
			for side in ["Left", "Right"]:
				var leg := body.left_leg if side == "Left" else body.right_leg
				_direction(skeleton, "%s %s thigh" % [data[0], side], side + "UpperLeg", side + "LowerLeg", leg.directions[0])
				_direction(skeleton, "%s %s shin" % [data[0], side], side + "LowerLeg", side + "Foot", leg.directions[1])
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(column * size.x, row * size.y))
		_settle(pose, null)
		var knee := skeleton.find_bone("LeftLowerLeg")
		check("stands when nobody is seen", skeleton.get_bone_global_pose(knee).origin.distance_to(skeleton.get_bone_global_rest(knee).origin) < 0.01)
		if row == 0:
			_steadiness(pose, skeleton)
		view.free()
		await _size(path)
	sheet.save_png(args[0])
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


## Up close, a character is as tall as a person, or smaller if its eyes are wide apart.
func _size(path: String) -> void:
	var view := AvatarView.new()
	add_child(view)
	await get_tree().process_frame
	view.show_model(load(path).instantiate() if path == CharacterStore.SAMPLE else VrmLoader.load_file(path))
	var face := FaceTracker.Face.new()
	face.eyes = Vector2(0.5, 0.3)
	face.distance = 100.0
	for i in 60:
		view.follow(face, Rect2(Vector2.ZERO, view.size))
		await get_tree().process_frame
	var bones := view.skeleton
	# At the distance of the eyes: feet are further away, and so look smaller.
	var foot := bones.get_bone_global_pose(bones.find_bone("LeftFoot")).origin
	foot.z = (bones.get_bone_global_pose(view._head).origin + view._turn * view._eyes).z
	var centimetre := view.size.y / (200.0 * tan(deg_to_rad(FaceTracker.FOV) / 2.0)) # In pixels.
	var tall: float = (view._camera.unproject_position(bones.global_transform * foot).y - view.size.y * 0.3) / centimetre
	var gap := view._eye_gap / view._height * tall
	print("%s is drawn %.0f cm from eyes to ankles, eyes %.1f cm apart" % [path.get_file(), tall, gap])
	check("%s is drawn at a person's size, %.0f cm, eyes %.1f cm" % [path.get_file(), tall, gap],
			tall < 156.0 and gap < 8.4 and (tall > 140.0 or gap > 7.5))
	view.free()


## Tracking results are never quite still. Legs should hide that, but not lag.
func _steadiness(pose: BodyPose, skeleton: Skeleton3D) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 1
	var down := Vector3(0, -1, 0)
	var body := _body(down, down, down, down)
	_settle(pose, body)
	var noise := 0.0
	var wobble := 0.0
	var goals := [0.0, 0.0]
	for frame in 300: # 5 seconds, with a new result every fourth frame.
		if frame % 4 == 0:
			for i in 2:
				goals[i] = deg_to_rad(random.randf_range(-2, 2))
			var left := down.rotated(Vector3.BACK, goals[0])
			var right := down.rotated(Vector3.BACK, goals[1])
			pose.follow(_body(left, left, right, right))
		pose.update(1.0 / 60.0)
		for i in 2:
			var thigh := _bone_direction(skeleton, ["LeftUpperLeg", "RightUpperLeg"][i], ["LeftLowerLeg", "RightLowerLeg"][i])
			noise += goals[i] * goals[i]
			wobble += pow(atan2(thigh.x, -thigh.y), 2)
	var ratio := sqrt(wobble / noise)
	print("a still leg shows %.2f of the noise" % ratio)
	check("a still leg shows %.2f of the noise" % ratio, ratio < 0.5)

	_settle(pose, body)
	var kick: Array = POSES[4]
	pose.follow(_body(kick[1], kick[2], kick[3], kick[4]))
	var frames := 0
	while frames < 120 and rad_to_deg(_bone_direction(skeleton, "RightUpperLeg", "RightLowerLeg").angle_to(kick[3])) > 5.0:
		pose.update(1.0 / 60.0)
		frames += 1
	print("a kick arrives in %.2f s" % (frames / 60.0))
	check("a kick arrives in %.2f s" % (frames / 60.0), frames < 24)


func _body(left_thigh: Vector3, left_shin: Vector3, right_thigh: Vector3, right_shin: Vector3) -> BodyTracker.Body:
	var body := BodyTracker.Body.new()
	body.left = BodyTracker.Arm.new()
	body.right = BodyTracker.Arm.new()
	body.shoulders = Vector3(1, 0, 0)
	body.shoulders_seen = 1.0
	body.spine = Vector3(0, 1, 0)
	body.hips = Vector3(1, 0, 0)
	body.left_leg = _leg(left_thigh, left_shin)
	body.right_leg = _leg(right_thigh, right_shin)
	return body


func _leg(thigh: Vector3, shin: Vector3) -> BodyTracker.Leg:
	var leg := BodyTracker.Leg.new()
	leg.directions = [thigh.normalized(), shin.normalized(), Vector3(0, 0, 1)]
	leg.seen = [1.0, 1.0, 1.0]
	return leg


func _settle(pose: BodyPose, body: BodyTracker.Body) -> void:
	pose.follow(body)
	for i in 150:
		pose.update(1.0 / 60.0)


func _direction(skeleton: Skeleton3D, what: String, from: String, to: String, wanted: Vector3) -> void:
	var off := rad_to_deg(_bone_direction(skeleton, from, to).angle_to(wanted))
	check("%s is %.0f degrees off" % [what, off], off < 2.0)


func _bone_direction(skeleton: Skeleton3D, from: String, to: String) -> Vector3:
	var a := skeleton.get_bone_global_pose(skeleton.find_bone(from)).origin
	var b := skeleton.get_bone_global_pose(skeleton.find_bone(to)).origin
	return (b - a).normalized()


func check(what: String, ok: bool) -> void:
	if not ok:
		print("BAD  ", what)
		failures += 1
