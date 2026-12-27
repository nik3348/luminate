extends "res://test/ui_test.gd"
## Whether the character's eyes follow the user's. Writes a picture of each character
## looking in each direction, and of a photo through the front and the back camera:
##   godot --path app res://test/gaze_test.tscn -- /absolute/out.png /absolute/woman_hands.jpg [a.vrm ...]

const STEP := 1.0 / 60.0
const NEAR := 50.0
## Where the eyes look, by name. +X is the character's left, on the right of the picture.
const WAYS := {"ahead": Vector2.ZERO, "left": Vector2(1, 0), "right": Vector2(-1, 0), "up": Vector2(0, 1), "down": Vector2(0, -1)}


func _ready() -> void:
	_set_up()
	_directions()
	_steadiness()
	_limits()
	await _characters()
	await _cameras()
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


## Scores as MediaPipe gives them for eyes that look `way`.
func _scores(way: Vector2, blink := 0.05) -> Dictionary:
	return {
		"eyeLookOutLeft": maxf(way.x, 0), "eyeLookInRight": maxf(way.x, 0),
		"eyeLookInLeft": maxf(-way.x, 0), "eyeLookOutRight": maxf(-way.x, 0),
		"eyeLookUpLeft": maxf(way.y, 0), "eyeLookUpRight": maxf(way.y, 0),
		"eyeLookDownLeft": maxf(-way.y, 0), "eyeLookDownRight": maxf(-way.y, 0),
		"eyeBlinkLeft": blink, "eyeBlinkRight": blink,
	}


func _settled(scores: Dictionary, distance := NEAR) -> Vector2:
	var gaze := Gaze.new(null, {})
	for i in 60:
		gaze.update(scores, distance, STEP)
	return gaze.look


func _directions() -> void:
	for name: String in WAYS:
		var look := _settled(_scores(WAYS[name] * 0.8))
		check("eyes look %s, %.2v" % [name, look], look.distance_to(WAYS[name]) < 0.05)
	var half := _settled(_scores(Vector2(0.4, 0)))
	check("halfway is in between, %.2v" % half, half.x > 0.3 and half.x < 0.7)
	var ahead := _settled(_scores(Vector2(0.1, -0.1)))
	check("small scores are not a look, %.2v" % ahead, ahead.length() < 0.05)
	var crossed := _scores(Vector2.ZERO)
	crossed.eyeLookInLeft = 0.8
	crossed.eyeLookInRight = 0.8
	check("crossed eyes look ahead", _settled(crossed).length() < 0.05)
	var wink := _scores(Vector2(0.8, 0))
	wink.eyeBlinkRight = 0.9
	wink.eyeLookInRight = 0.0
	wink.eyeLookDownRight = 0.9
	var open := _settled(wink)
	check("in a wink the open eye decides, %.2v" % open, open.distance_to(Vector2(1, 0)) < 0.05)
	check("missing scores are no problem", _settled({}) == Vector2.ZERO)


func _steadiness() -> void:
	seed(1)
	var gaze := Gaze.new(null, {})
	var before := Vector2.ZERO
	var raw := 0.0
	var shown := 0.0
	var last := Vector2.ZERO
	for i in 600:
		if i % 2 == 0: # Tracking gives about 30 results a second.
			var now := Vector2(0.4, 0) + Vector2(randfn(0, 0.02), randfn(0, 0.02))
			raw += now.distance_to(before) if i > 60 else 0.0
			before = now
		gaze.update(_scores(before), NEAR, STEP)
		shown += gaze.look.distance_to(last) if i > 60 else 0.0
		last = gaze.look
	check("trembling is at most a third of the scores', %.2f of %.2f" % [shown, raw], shown < raw / 3.0 and last.x > 0.3)

	gaze = Gaze.new(null, {})
	var frames := 0
	while gaze.look.x < 0.8 and frames < 60:
		gaze.update(_scores(Vector2(0.8, 0)), NEAR, STEP)
		frames += 1
	check("a quick look arrives in %d ms" % (frames * 1000 / 60), frames <= 9)

	for i in 60:
		gaze.update(_scores(Vector2(0.8, 0)), NEAR, STEP)
	var from := gaze.look
	var off := 0.0
	for i in 18: # Eyelids close in 4 frames, and the scores then say "down".
		var closed := clampf(minf(i / 4.0, (17 - i) / 4.0), 0.0, 1.0)
		gaze.update(_scores(Vector2(0.8 * (1.0 - closed), -0.9 * closed), closed), NEAR, STEP)
		off = maxf(off, gaze.look.distance_to(from))
	check("a blink hardly moves the eyes, %.2f" % off, off < 0.25)

	for i in 60:
		gaze.update({}, NEAR, STEP)
	check("without a face they return to the middle", from.x > 0.9 and gaze.look.length() < 0.01)
	var far := []
	for distance in [50.0, 120.0, 180.0, 250.0, 500.0]:
		far.append(snappedf(_settled(_scores(Vector2(0.8, 0)), distance).x, 0.01))
	check("the effect fades with distance, %s" % [far], far[1] > 0.95 and far[2] < 0.8 and far[2] > 0.2 and far[3] < 0.01 and far[4] < 0.01)


func _limits() -> void:
	var range0 := func(y: float) -> Dictionary: return {"xRange": 90, "yRange": y}
	var old := {"extensions": {"VRM": {"firstPerson": {"lookAtTypeName": "Bone", "lookAtHorizontalOuter": range0.call(8.0),
			"lookAtHorizontalInner": range0.call(12.0), "lookAtVerticalUp": range0.call(6.0), "lookAtVerticalDown": range0.call(90.0)}}}}
	check("limits of VRM 0.x, at most 25 degrees", VrmLoader.eye_limits(old) == {"outer": 8.0, "inner": 12.0, "up": 6.0, "down": 25.0})
	var range1 := func(y: float) -> Dictionary: return {"inputMaxValue": 90, "outputScale": y}
	var new := {"extensions": {"VRMC_vrm": {"lookAt": {"type": "bone", "rangeMapHorizontalOuter": range1.call(8.0),
			"rangeMapHorizontalInner": range1.call(12.0), "rangeMapVerticalUp": range1.call(6.0), "rangeMapVerticalDown": range1.call(-3.0)}}}}
	check("limits of VRM 1.0, never negative", VrmLoader.eye_limits(new) == {"outer": 8.0, "inner": 12.0, "up": 6.0, "down": 0.0})
	new.extensions.VRMC_vrm.lookAt.type = "expression"
	check("no bone limits for look expressions", VrmLoader.eye_limits(new).is_empty())
	new.extensions.VRMC_vrm.lookAt = {"type": "bone", "rangeMapVerticalUp": "broken"}
	var broken := VrmLoader.eye_limits(new)
	check("broken settings mean no movement, %s" % broken, broken.values().all(func(limit: float) -> bool: return limit == 0.0))
	check("no settings mean no limits", VrmLoader.eye_limits({}).is_empty() and VrmLoader.eye_limits({"extensions": {"VRM": {"firstPerson": null}}}).is_empty())


func _characters() -> void:
	var args := OS.get_cmdline_user_args()
	var size := Vector2i(300, 300)
	var paths := [CharacterStore.SAMPLE] + Array(args.slice(2))
	var sheet := Image.create(size.x * WAYS.size(), size.y * paths.size(), false, Image.FORMAT_RGBA8)
	for row in paths.size():
		var name: String = paths[row].get_file()
		var view := AvatarView.new()
		add_child(view)
		view.set_anchors_preset(Control.PRESET_TOP_LEFT)
		view.size = size
		view.show_model(load(paths[row]).instantiate() if row == 0 else VrmLoader.load_file(paths[row]))
		var turn := Quaternion.from_euler(Vector3(0.1, 0.3, 0.0))
		var bones := [view.skeleton.find_bone("LeftEye"), view.skeleton.find_bone("RightEye")]
		var plain: Image
		for column in WAYS.size():
			var way: String = WAYS.keys()[column]
			var face := FaceTracker.Face.new()
			face.eyes = Vector2(0.5, 0.5)
			face.distance = 25.0
			face.rotation = turn
			face.shapes = _scores(WAYS[way] * 0.8)
			for i in 90:
				view.follow(face, Rect2(Vector2.ZERO, size))
				view._process(STEP)
			if name == "alicia.vrm":
				for side in 2:
					var bone: int = bones[side]
					var eye := view.skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion() * view.skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion().inverse()
					var ahead := turn.inverse() * eye * Vector3.BACK
					var degrees := Vector2(rad_to_deg(atan2(ahead.x, ahead.z)), rad_to_deg(asin(ahead.y)))
					check("%s: %s eye turns %s in its head, %.1v degrees" % [name, ["left", "right"][side], way, degrees], degrees.distance_to(WAYS[way] * 5.0) < 0.3)
			else:
				for other: String in ["left", "right", "up", "down"]:
					var shapes := view.expressions.shapes_of("look" + other.capitalize())
					var weight: float = shapes[0][0].get_blend_shape_value(shapes[0][1]) if shapes else -1.0
					var wanted := float(other == way)
					if absf(weight - wanted) > 0.05:
						check("%s: looking %s, shape %s is %.2f" % [name, way, other, weight], false)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var image := view._viewport.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(column * size.x, row * size.y))
			if way == "ahead":
				plain = image
			else:
				var changed := _changed(plain, image)
				check("%s: looking %s shows, %d pixels" % [name, way, changed], changed > 1000)
		_harmless(view, name)
		view.free()
	sheet.save_png(args[0])


## A character without bones for its eyes or shapes for looking stays as it is.
func _harmless(view: AvatarView, name: String) -> void:
	var bones := view.skeleton.get_bone_count()
	var before := range(bones).map(func(i: int) -> Quaternion: return view.skeleton.get_bone_pose_rotation(i))
	var gaze := Gaze.new(view.skeleton, {})
	for i in 30:
		gaze.update(_scores(Vector2(0.8, 0.8)), NEAR, STEP)
	check("%s: no limits, no movement of bones" % name, before == range(bones).map(func(i: int) -> Quaternion: return view.skeleton.get_bone_pose_rotation(i)))
	var began := Time.get_ticks_usec()
	for i in 1000:
		view.gaze.update(_scores(Vector2(0.8, 0.8)), NEAR, STEP)
	print("%s: %.1f microseconds a frame, making the scores included" % [name, (Time.get_ticks_usec() - began) / 1000.0])


## Pixels that differ around the eyes. Elsewhere, the hair is still settling.
func _changed(a: Image, b: Image) -> int:
	var count := 0
	for y in range(90, 180):
		for x in range(60, 230):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			count += int(absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15)
	return count


## The person in the photo looks to their own left, the right of the photo. The front
## camera's picture is mirrored, so there both must look to the left of the screen.
func _cameras() -> void:
	var args := OS.get_cmdline_user_args()
	var photo := Image.load_from_file(args[1])
	photo.convert(Image.FORMAT_RGB8)
	photo.resize(427, 640)
	photo = photo.get_region(Rect2i(33, 0, 360, 640))
	photo.rotate_90(CLOCKWISE) # As the phone's sensor sees it.
	var y := Image.create(640, 360, false, Image.FORMAT_R8)
	var cbcr := Image.create(320, 180, false, Image.FORMAT_RG8)
	for j in 360:
		for i in 640:
			var c := photo.get_pixel(i, j)
			y.set_pixel(i, j, Color(0.299 * c.r + 0.587 * c.g + 0.114 * c.b, 0, 0))
			if i % 2 == 0 and j % 2 == 0:
				cbcr.set_pixel(i / 2, j / 2, Color(0.5 - 0.168736 * c.r - 0.331264 * c.g + 0.5 * c.b, 0.5 + 0.5 * c.r - 0.418688 * c.g - 0.081312 * c.b, 0))
	var main := await _launch()
	for camera: String in ["front", "back"]:
		if camera == "back":
			await _tap(main.controls.flip.get_global_rect().get_center())
		for i in 3:
			await _show(main, y, cbcr)
		var until := Time.get_ticks_msec() + 15000
		var seen := 0
		while seen < 20 and Time.get_ticks_msec() < until:
			main.camera_view.feed.set_ycbcr_images(y, cbcr)
			await get_tree().process_frame
			seen += int(main._face != null)
		var look: Vector2 = main.avatar_view.gaze.look
		check("the %s camera finds the face" % camera, seen >= 20)
		check("%s camera: the eyes go to the same side as the user's, %.2v" % [camera, look], look.x < -0.4 if camera == "front" else look.x > 0.4)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0].get_basename() + "_%s.png" % camera)
	main.free()
