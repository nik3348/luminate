extends "res://test/ui_test.gd"
## Drives the controls with synthetic touches and two fake cameras:
##   godot --path app res://test/controls_test.tscn -- /absolute/out.png

func _ready() -> void:
	_set_up()
	var y := Image.create(64, 36, false, Image.FORMAT_R8)
	y.fill(Color(0.5, 0, 0))
	var cbcr := Image.create(32, 18, false, Image.FORMAT_RG8)
	cbcr.fill(Color(0.5, 0.5, 0))
	var main := await _launch()
	await _show(main, y, cbcr)
	check("starts on the front camera", main.camera_view.feed.get_name() == "front")

	check("the picture is clear of the controls, %s" % main.frame.area, main.frame.area.end.y <= main.controls.position.y and main.frame.area.position.y >= 0.0)
	check("no text covers the picture", main.status.text == "")
	check("Recenter is hidden while the character is in place", not main.recenter.visible)

	var from := _eyes_on_screen(main)
	await _drag(Vector2(300, 500), Vector2(400, 560))
	var moved := _eyes_on_screen(main) - from
	check("drag moves the character with the finger, moved %s" % moved, moved.distance_to(Vector2(100, 60)) < 3.0)

	var slider: HSlider = main.controls.slider
	var middle := slider.get_global_rect().get_center()
	var before: float = main.avatar_view.size_factor
	var nudge: Vector2 = main.avatar_view.nudge
	await _drag(Vector2(slider.global_position.x + slider.size.x / 3.0, middle.y), Vector2(slider.global_position.x + slider.size.x * 0.8, middle.y))
	check("slider resizes, %.2f to %.2f" % [before, main.avatar_view.size_factor], main.avatar_view.size_factor > 1.5)
	check("slider does not move the character", main.avatar_view.nudge == nudge)

	for feed: FakeFeed in CameraServer.feeds().filter(func(f): return f is FakeFeed):
		feed.delay_ms = 700 # Far more than a frame takes on a busy computer.
	await _tap(main.controls.flip.get_global_rect().get_center())
	check("the old picture stays during a flip", main.camera_view._worker != null and main.camera_view._preview.visible)
	var slowest := 0
	while main.camera_view._worker:
		var began := Time.get_ticks_msec()
		await _frames(1)
		slowest = maxi(slowest, Time.get_ticks_msec() - began)
	check("a slow camera does not stall the app, longest frame %d ms" % slowest, slowest < 400)
	await _show(main, y, cbcr)
	check("flip opens the back camera", main.camera_view.feed.get_name() == "back" and main.camera_view.feed.feed_is_active)
	check("only one camera is active", CameraServer.feeds().filter(func(f): return f.feed_is_active).size() == 1)
	check("back camera is not mirrored", main.camera_view._preview.material.get_shader_parameter("mirror") == false)
	check("Recenter shows once it is moved, inside the picture", main.recenter.visible and main.frame.area.encloses(main.recenter.get_global_rect()))
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	print("flip ", main.controls.flip.get_global_rect(), " slider ", slider.get_global_rect(), " screen ", main.size)

	await _tap(main.controls.record.get_global_rect().get_center())
	check("record explains itself without the add-on: %s" % main.status.text, main.status.text.contains("Android"))

	for i in 2: # The second tap comes while the first is still being handled.
		await _tap(main.controls.flip.get_global_rect().get_center())
	await _show(main, y, cbcr)
	check("two quick flips end where they began", main.camera_view.feed.get_name() == "back"
			and CameraServer.feeds().filter(func(f): return f.feed_is_active).size() == 1)

	var size_factor: float = main.avatar_view.size_factor
	main.camera_view.feed.feed_is_active = false
	main.free()
	main = await _launch()
	await _show(main, y, cbcr)
	check("settings survive a restart", main.avatar_view.nudge.is_equal_approx(nudge)
			and is_equal_approx(main.avatar_view.size_factor, size_factor) and main.camera_view.feed.get_name() == "back")
	await _reset(main)
	check("recentering restores the defaults, nudge %s size %.9f" % [main.avatar_view.nudge, main.avatar_view.size_factor], main.avatar_view.nudge == Vector2.ZERO and main.avatar_view.size_factor == 1.0)
	await _tap(main.controls.flip.get_global_rect().get_center())
	await _show(main, y, cbcr)
	check("flip returns to the front camera", main.camera_view.feed.get_name() == "front")
	await _placement(main)
	await _wide(main, y, cbcr)
	main.camera_view.feed.feed_is_active = false
	main.free()

	# Before there were two places, one drag in a full-body shot was used up close too.
	var old := ConfigFile.new()
	old.set_value("avatar", "nudge", Vector2(4, 91))
	old.set_value("avatar", "size", 0.5)
	old.set_value("camera", "wide", true)
	old.save("user://settings.cfg")
	main = await _launch()
	check("an old full-body drag no longer applies up close", main.avatar_view.nudge == Vector2.ZERO and main.avatar_view.nudge_whole == Vector2(4, 91))
	await _show(main, y, cbcr)
	check("wide survives a restart, %s" % main.camera_view.feed.chosen, main.camera_view.feed.chosen == "1440x1080" and main.controls.wide.button_pressed)
	check("the smallest size survives a restart, %.2f" % main.avatar_view.size_factor, main.avatar_view.size_factor == 0.5)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


## The character has one place up close and another in full-body shots.
func _placement(main: Control) -> void:
	var view: AvatarView = main.avatar_view
	var close := _eyes_on_screen(main)
	var body := BodyTracker.Body.new()
	body.left = BodyTracker.Arm.new()
	body.right = BodyTracker.Arm.new()
	body.hips = Vector3(1, 0, 0)
	body.spine = Vector3(0, 1, 0)
	body.scale = 0.4
	body.height = 1.5
	for side in ["left_leg", "right_leg"]:
		var leg := BodyTracker.Leg.new()
		leg.directions = [Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1)]
		leg.seen = [1.0, 1.0, 1.0]
		body.set(side, leg)
	view.follow_body(body, main.camera_view.image_rect())
	await _wait(1.5)
	var whole := _eyes_on_screen(main)
	await _drag(Vector2(300, 400), Vector2(300, 600))
	await _wait(0.3)
	var moved := _eyes_on_screen(main) - whole
	check("drag works in a full-body shot, moved %s" % moved, moved.distance_to(Vector2(0, 200)) < 3.0)
	view.follow_body(null, main.camera_view.image_rect())
	await _wait(1.5)
	check("that drag is not used up close, %s" % (_eyes_on_screen(main) - close), _eyes_on_screen(main).distance_to(close) < 3.0)
	for i in 4:
		await _drag(Vector2(300, 300), Vector2(300, 900))
	await _wait(0.3)
	check("the character cannot leave the picture, eyes at %s in %s" % [_eyes_on_screen(main), main.frame.area], main.frame.area.grow(1.0).has_point(_eyes_on_screen(main)))
	await _drag(Vector2(300, 600), Vector2(300, 500))
	check("and comes back at once", _eyes_on_screen(main).y < main.frame.area.end.y - 90.0)
	await _reset(main)
	check("recentering up close keeps the place in full-body shots", view.nudge == Vector2.ZERO and view.nudge_whole != Vector2.ZERO)
	view.follow_body(body, main.camera_view.image_rect())
	await _wait(0.2)
	await _reset(main)
	check("which has its own", view.nudge_whole == Vector2.ZERO)
	view.follow_body(null, main.camera_view.image_rect())
	await _wait(1.5)
	await _drag(Vector2(300, 300), Vector2(300, 400))
	await _tap(main.recenter.get_global_rect().get_center())
	await _drag(Vector2(300, 300), Vector2(300, 400))
	var kept := view.nudge
	await _wait(0.4)
	check("a drag stops the recentering", view.nudge == kept and kept != Vector2.ZERO)
	await _reset(main)


## Wide shows the whole 4:3 sensor. Tall is cut from it.
func _wide(main: Control, y: Image, cbcr: Image) -> void:
	var button: Button = main.controls.wide
	var tall: Rect2 = main.frame.area
	check("starts tall, %s" % main.camera_view.feed.chosen, main.camera_view.feed.chosen == "1920x1080" and not button.button_pressed)
	for other: Button in [main.controls.character, main.controls.record, main.controls.flip, button]:
		check("%s fits on the screen" % other.text, main.get_rect().encloses(other.get_global_rect()))
	await _tap(button.get_global_rect().get_center())
	var wide_y := Image.create(64, 48, false, Image.FORMAT_R8)
	var wide_cbcr := Image.create(32, 24, false, Image.FORMAT_RG8)
	await _show(main, wide_y, wide_cbcr)
	var feed: FakeFeed = main.camera_view.feed
	check("wide asks for the whole sensor, %s" % feed.chosen, feed.chosen == "1440x1080" and feed.feed_is_active and button.button_pressed)
	var area: Rect2 = main.frame.area
	check("the wide picture is 3:4 and as wide as the tall one, %s" % area, absf(area.size.x / area.size.y - 0.75) < 0.01 and absf(area.size.x - tall.size.x) < 1.0)
	check("and clear of the controls", area.end.y <= main.controls.position.y)
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].replace(".png", "_wide.png"))
	await _tap(main.controls.flip.get_global_rect().get_center())
	await _show(main, wide_y, wide_cbcr)
	check("the other camera is wide too, %s" % main.camera_view.feed.chosen, main.camera_view.feed != feed and main.camera_view.feed.chosen == "1440x1080")
	for i in 2: # The second tap comes while the first is still being handled.
		await _tap(button.get_global_rect().get_center())
	await _show(main, wide_y, wide_cbcr)
	check("two quick taps end where they began, %s" % main.camera_view.feed.chosen, main.camera_view.feed.chosen == "1440x1080" and main.camera_view.feed.feed_is_active)
	main.controls.show_recording(true, 0)
	check("the shape cannot change during a recording", button.disabled)
	main.controls.show_recording(false, 0)
	await _tap(button.get_global_rect().get_center())
	await _show(main, y, cbcr)
	check("tall is as it was, %s %s" % [main.camera_view.feed.chosen, main.frame.area], main.camera_view.feed.chosen == "1920x1080" and main.frame.area.is_equal_approx(tall))


func _reset(main: Control) -> void:
	await _tap(main.recenter.get_global_rect().get_center())
	await _wait(0.5)
	check("Recenter hides again", not main.recenter.visible)
