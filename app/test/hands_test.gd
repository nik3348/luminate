extends "res://test/base_test.gd"
## Copies hand signs from photos onto characters. The photos are MediaPipe's own
## samples, from https://storage.googleapis.com/mediapipe-assets/ :
##   godot --path app res://test/hands_test.tscn -- /absolute/out.png /folder/of/photos [a.vrm ...]

## Photo, then which fingers are straight, from index to little.
const SIGNS := [["fist", ""], ["thumb_up", ""], ["victory", "Index Middle"], ["pointing_up", "Index"]]


func _ready() -> void:
	_pace()
	var args := OS.get_cmdline_user_args()
	var tracker := HandTracker.new()
	add_child(tracker)
	var shots := [] # Name, straight fingers, hand
	for mirrored in [false, true]:
		for sign in SIGNS:
			var photo := Image.load_from_file(args[1].path_join(sign[0] + ".jpg"))
			photo.convert(Image.FORMAT_RGB8)
			if mirrored:
				photo.flip_x()
			var hands := []
			for i in 5: # Tracking settles over a few images.
				tracker.submit(photo.duplicate(), Time.get_ticks_msec())
				hands = await tracker.tracked
			check("%s is found once" % sign[0], hands.size() == 1)
			if hands.is_empty():
				continue
			check("%s is a %s hand" % [sign[0], "left" if mirrored else "right"], hands[0].is_left == mirrored)
			shots.append([sign[0], sign[1], hands[0]])
			var bends := HandPose.FINGERS.keys().map(func(finger: String) -> String: return "%s %.0f" % [finger, HandSign.bend(hands[0], finger)])
			print("%s bends: %s" % [sign[0], ", ".join(bends)])
			check("%s is%s a victory sign" % [sign[0], "" if sign[0] == "victory" else " not"], HandSign.is_victory(hands[0]) == (sign[0] == "victory"))
			for i in 20: # Forget it, or the next photo is taken for the same hand.
				tracker.submit(Image.create(photo.get_width(), photo.get_height(), false, Image.FORMAT_RGB8), Time.get_ticks_msec())
				if (await tracker.tracked).is_empty():
					break

	var size := Vector2i(240, 240)
	var characters := args.slice(2)
	characters.insert(0, CharacterStore.SAMPLE)
	var sheet := Image.create(size.x * shots.size(), size.y * characters.size(), false, Image.FORMAT_RGBA8)
	for row in characters.size():
		var view := SubViewport.new()
		view.size = size
		view.own_world_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(view)
		var model: Node3D = load(characters[row]).instantiate() if row == 0 else VrmLoader.load_file(characters[row])
		view.add_child(model)
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var pose := BodyPose.new(skeleton)
		_without_elbow(skeleton, shots)
		_wrong_wrist(skeleton, shots)
		var camera := Camera3D.new()
		camera.fov = 20
		view.add_child(camera)
		view.add_child(DirectionalLight3D.new())
		for column in shots.size():
			var hand: HandTracker.Hand = shots[column][2]
			var side := "Left" if hand.is_left else "Right"
			var outwards := 1.0 if hand.is_left else -1.0
			var body := BodyTracker.Body.new()
			body.left = BodyTracker.Arm.new()
			body.right = BodyTracker.Arm.new()
			var arm := body.left if hand.is_left else body.right
			arm.upper = Vector3(outwards * 0.8, -0.6, 0).normalized()
			# The thumb's photo has a forearm coming from the side.
			arm.lower = Vector3(outwards * 0.7, 0.7, 0).normalized() if shots[column][0] == "thumb_up" else Vector3(0, 1, 0)
			arm.upper_seen = 1.0
			arm.lower_seen = 1.0
			arm.wrist = hand.wrist
			for i in 90:
				pose.follow(body)
				pose.follow_hands([hand])
				pose.update(1.0 / 60.0)
			for limb in pose._limbs:
				if (limb.side > 0.0) != hand.is_left:
					check("the other hand stays relaxed", limb.hand.weight == 0.0)
					continue
				for finger in limb.hand.fingers:
					var bend: Vector4 = limb.hand.fingers[finger]
					var total := rad_to_deg(bend.y + bend.z + bend.w)
					var straight: bool = finger in shots[column][1]
					check("%s %s %s %s bends %.0f degrees" % [characters[row].get_file(), side, shots[column][0], finger, total], total < 60 if straight else total > 110)
			var wrist := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(side + "Hand")).origin
			var length := skeleton.get_bone_global_rest(skeleton.find_bone(side + "Hand")).origin.distance_to(skeleton.get_bone_global_rest(skeleton.find_bone(side + "LowerArm")).origin)
			camera.position = wrist + Vector3(0, length * 0.2, length * 7.0)
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(column * size.x, row * size.y))
		view.free()
	sheet.save_png(args[0])
	finish()


## The body model can be wrong about a wrist while it sounds certain.
func _wrong_wrist(skeleton: Skeleton3D, shots: Array) -> void:
	for shot in shots:
		var hand: HandTracker.Hand = shot[2]
		for off: float in [0.1, 0.26, 0.4]:
			for elbow in [true, false]:
				var pose := BodyPose.new(skeleton)
				var body := BodyTracker.Body.new()
				body.metre = 1.0
				body.left = BodyTracker.Arm.new()
				body.right = BodyTracker.Arm.new()
				for arm: BodyTracker.Arm in [body.left, body.right]:
					var side := 1.0 if arm == body.left else -1.0
					arm.shoulder = hand.wrist + Vector2(0.15 * side, -0.2)
					arm.shoulder_seen = 1.0
					arm.wrist_seen = 1.0
					arm.wrist = arm.shoulder + Vector2(0.1 * side, 0.45)
					arm.upper = Vector3(0.2 * side, -1, 0).normalized()
					arm.lower = arm.upper
					arm.upper_seen = 1.0 if elbow else 0.0
					arm.lower_seen = arm.upper_seen
				var own := body.left if hand.is_left else body.right
				own.wrist = hand.wrist + Vector2(0, off)
				# Twice, only the wrong arm is near the hand. It must not keep it.
				var other := body.right if hand.is_left else body.left
				var away := other.wrist
				for i in 60:
					other.wrist = hand.wrist if i < 4 else away
					own.shoulder_seen = 0.0 if i < 4 else 1.0
					pose.follow(body)
					pose.follow_hands([hand])
					pose.update(1.0 / 60.0)
				for limb in pose._limbs:
					var is_own: bool = (limb.side > 0.0) == hand.is_left
					check("%s, wrist %.2f off, elbow %s: %s" % [shot[0], off, elbow, "its own arm follows" if is_own else "the other arm lets go"],
							(limb.hand.weight == 1.0 and limb.goal_spot == hand.wrist) if is_own else limb.hand.weight == 0.0)


## Only the shoulders are certain. The hand model still finds a hand.
func _without_elbow(skeleton: Skeleton3D, shots: Array) -> void:
	for shot in shots:
		var hand: HandTracker.Hand = shot[2]
		var pose := BodyPose.new(skeleton)
		var body := BodyTracker.Body.new()
		body.metre = 1.0
		body.left = BodyTracker.Arm.new()
		body.right = BodyTracker.Arm.new()
		for arm: BodyTracker.Arm in [body.left, body.right]:
			arm.shoulder = hand.wrist + Vector2(0.15 if arm == body.left else -0.15, -0.2)
			arm.shoulder_seen = 1.0
		pose.follow(body)
		check("a visible shoulder is enough to look for hands", pose.wants_hands())
		for i in 60:
			pose.follow(body)
			pose.follow_hands([hand])
			pose.update(1.0 / 60.0)
		for limb in pose._limbs:
			if (limb.side > 0.0) == hand.is_left:
				check("%s is followed without an elbow or wrist" % shot[0], limb.hand.weight == 1.0 and limb.weight_lower == 1.0)
			else:
				check("%s is not given to the other arm" % shot[0], limb.hand.weight == 0.0 and limb.weight_upper == 0.0)


## How often hands are looked for.
func _pace() -> void:
	var tracker := HandTracker.new()
	var pace := func(hurry: bool, wrist: bool, now: int) -> int:
		tracker.set_pace(hurry, wrist, now)
		return tracker.interval_ms
	check("without a wrist or a hand, hands are looked for less often", pace.call(false, false, 5000) == HandTracker.REST_MS)
	check("at once as before with a wrist", pace.call(false, true, 5000) == HandTracker.MIN_INTERVAL_MS)
	check("more when it is fast", pace.call(true, true, 5000) == HandTracker.HURRY_MS)
	tracker._publish([HandTracker.Hand.new()])
	var now := Time.get_ticks_msec()
	check("a found hand counts without a wrist", pace.call(false, false, now + 900) == HandTracker.MIN_INTERVAL_MS)
	check("but not for long", pace.call(false, false, now + 1100) == HandTracker.REST_MS)
	tracker.free()
	var body := BodyTracker.Body.new()
	body.left = BodyTracker.Arm.new()
	body.right = BodyTracker.Arm.new()
	check("wrists outside the picture do not count", not body.has_wrist())
	body.right.wrist_seen = 0.15
	check("a hidden one in it does, for hands behind the back", body.has_wrist())
