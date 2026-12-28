extends "res://test/ui_test.gd"
## Whether the character shrugs with the user. The photos are shrugged by moving everything
## below the chin up. Writes a picture of each character, relaxed and shrugging:
##   godot --path app res://test/shrug_test.tscn -- /absolute/out.png /absolute/photos [a.vrm ...]

const STEP := 1.0 / 60.0
const NECK := 0.62 # From the ears to the shoulders, in shoulder widths, as on a photo.
## Name, the heights of the chin and the shoulders, and a shrug, all in pixels. Then the least
## strength it must have at the last picture, a little below what was measured: up close, 0.35.
const PHOTOS := [["portrait.jpg", 365, 445, 60, 0.3], ["person.png", 350, 404, 28, 0.5]]
const RESULT_MS := 66 # Between two pictures. Real time would make the scores depend on the computer.


func _ready() -> void:
	_strength()
	await _characters()
	await _photos()
	finish()


func _run(shrug: Shrug, neck: float, seconds: float, noise := 0.0) -> float:
	var most := 0.0
	for i in int(seconds / STEP):
		if i % 4 == 0: # About 15 results a second.
			shrug.follow(neck + randf_range(-noise, noise) if neck else 0.0)
		shrug.update(STEP)
		most = maxf(most, shrug.lift)
	return most


func _strength() -> void:
	seed(1)
	var shrug := Shrug.new()
	var idle := _run(shrug, NECK, 5.0, 0.012)
	check("trembling is not a shrug, %.2f" % idle, idle < 0.05)
	_run(shrug, NECK - 0.09, 0.3)
	check("a shrug arrives within 0.3 s, %.2f" % shrug.lift, shrug.lift > 0.8)
	_run(shrug, NECK - 0.09, 2.0)
	check("and stays while it is held, %.2f" % shrug.lift, shrug.lift > 0.8)
	_run(shrug, NECK, 0.5)
	check("it ends with the user's, %.2f" % shrug.lift, shrug.lift < 0.05)
	_run(shrug, NECK - 0.03, 0.5)
	check("a small one is in between, %.2f" % shrug.lift, shrug.lift > 0.2 and shrug.lift < 0.7)
	_run(shrug, NECK - 0.03, 40.0)
	check("another way of sitting becomes the new normal, %.2f" % shrug.lift, shrug.lift < 0.05)
	_run(shrug, NECK, 5.0)
	_run(shrug, NECK - 0.09, 0.5)
	_run(shrug, 0.0, 1.0)
	check("without a body, the shoulders sink, %.2f" % shrug.lift, shrug.lift < 0.01)
	_run(shrug, 0.0, 3.0)
	var other := _run(shrug, NECK - 0.1, 2.0)
	check("someone else with a shorter neck is not shrugging, %.2f" % other, other < 0.05)


func _body(neck: float) -> BodyTracker.Body:
	var body := BodyTracker.Body.new()
	body.shoulders = Vector3(1, 0, 0)
	body.shoulders_seen = 1.0
	body.neck = neck
	for side: float in [1.0, -1.0]:
		var arm := BodyTracker.Arm.new()
		arm.upper = Vector3(0.3 * side, -0.95, 0).normalized()
		arm.lower = Vector3(0.6 * side, 0.5, 0.6).normalized()
		arm.upper_seen = 1.0
		arm.lower_seen = 1.0
		if side > 0.0:
			body.left = arm
		else:
			body.right = arm
	return body


func _characters() -> void:
	var args := OS.get_cmdline_user_args()
	var size := Vector2i(400, 400)
	var paths := [CharacterStore.SAMPLE] + Array(args.slice(2))
	var sheet := Image.create(size.x * 2, size.y * paths.size(), false, Image.FORMAT_RGBA8)
	for row in paths.size():
		var name: String = paths[row].get_file()
		var view := SubViewport.new()
		view.size = size
		view.own_world_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(view)
		var model: Node3D = load(paths[row]).instantiate() if row == 0 else VrmLoader.load_file(paths[row])
		view.add_child(model)
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var at := func(bone: String) -> Vector3: return skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
		var pose := BodyPose.new(skeleton)
		var camera := Camera3D.new()
		camera.fov = 30
		camera.position = Vector3(0, at.call("Head").y * 0.95, at.call("Head").y * 1.4)
		view.add_child(camera)
		view.add_child(DirectionalLight3D.new())
		var before := {}
		for column in 2:
			for i in 120 if column == 0 else 40:
				pose.follow(_body(NECK if column == 0 else NECK - 0.09))
				pose.update(STEP)
			if column == 0:
				for bone in ["Head", "LeftUpperArm", "RightUpperArm"]:
					before[bone] = at.call(bone)
			else:
				var width: float = before.LeftUpperArm.distance_to(before.RightUpperArm)
				for side in ["Left", "Right"]:
					var up: float = (at.call(side + "UpperArm").y - before[side + "UpperArm"].y) / width
					check("%s: the %s shoulder rises %.2f shoulder widths" % [name, side.to_lower(), up], up > 0.06 and up < 0.2)
					var arm: Vector3 = at.call(side + "LowerArm") - at.call(side + "UpperArm")
					var wanted: Vector3 = _body(NECK).left.upper * Vector3(1.0 if side == "Left" else -1.0, 1, 1)
					check("%s: the %s arm keeps its direction" % [name, side.to_lower()], arm.angle_to(wanted) < deg_to_rad(2))
				check("%s: the head stays where it is" % name, at.call("Head").distance_to(before.Head) < 0.001)
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(column * size.x, row * size.y))
		view.free()
	sheet.save_png(args[0])


## A photo as the tracker gets it, with the shoulders raised by some of its pixels.
func _shrugged(photo: Image, chin: int, shoulders: int, up: int) -> Image:
	var image := Image.create(photo.get_width(), photo.get_height(), false, Image.FORMAT_RGB8)
	for y in photo.get_height():
		var from := y
		if y > chin:
			from = mini(y + up, photo.get_height() - 1) if y >= shoulders - up else int(remap(y, chin, shoulders - up, chin, shoulders))
		image.blit_rect(photo, Rect2i(0, from, photo.get_width(), 1), Vector2i(0, y))
	image.resize(360, 360 * photo.get_height() / photo.get_width(), Image.INTERPOLATE_LANCZOS)
	var frame := Image.create(360, 640, false, Image.FORMAT_RGB8)
	frame.fill(Color(0.6, 0.57, 0.53))
	frame.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(0, 640 - image.get_height()))
	return frame


func _photos() -> void:
	for data: Array in PHOTOS:
		var photo := Image.load_from_file(OS.get_cmdline_user_args()[1].path_join(data[0]))
		photo.convert(Image.FORMAT_RGB8)
		var tracker := BodyTracker.new()
		add_child(tracker)
		var shrug := Shrug.new()
		var lifts := []
		var clock := 0
		for up: int in [0, data[3], 0]:
			var frame := _shrugged(photo, data[1], data[2], up)
			var neck := 0.0
			var most := 0.0
			for i in 25:
				clock += RESULT_MS
				tracker.submit(frame.duplicate(), clock)
				var body: BodyTracker.Body = await tracker.tracked
				neck = body.neck if body else 0.0
				shrug.follow(neck)
				for j in 4:
					shrug.update(STEP)
				most = maxf(most, shrug.lift)
			lifts.append(shrug.lift)
			print("%s, up %d: neck %.3f, lift %.2f, at most %.2f" % [data[0], up, neck, shrug.lift, most])
		check("%s: relaxed, shrugging, relaxed: %.2v" % [data[0], Vector3(lifts[0], lifts[1], lifts[2])], lifts[0] < 0.1 and lifts[1] > data[4] and lifts[2] < 0.1)
		tracker.queue_free()
		await get_tree().process_frame
