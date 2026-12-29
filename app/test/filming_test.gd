extends "res://test/ui_test.gd"
## Films, takes photos and manages clips with a fake add-on:
##   godot --path app res://test/filming_test.tscn -- /absolute/out.png

var fake := FakeRecorder.new()
var main: Control
var y := Image.create(64, 36, false, Image.FORMAT_R8)
var cbcr := Image.create(32, 18, false, Image.FORMAT_RG8)


func _ready() -> void:
	Engine.register_singleton("LuminateRecorder", fake)
	_set_up()
	# Every corner of the picture has its own brightness, to notice a wrong way up.
	for x in 64:
		for line in 36:
			y.set_pixel(x, line, Color(0.2 + 0.6 * x / 63.0 + 0.15 * line / 35.0, 0, 0))
	cbcr.fill(Color(0.5, 0.5, 0))
	main = await _launch()
	await _show(main, y, cbcr)
	_keep_filming()
	await _options()
	await _recording()
	await _saving()
	await _photos()
	await _sign()
	await _clips()
	main.camera_view.feed.feed_is_active = false
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
	finish()


## A camera that stays silent is opened again, which would disturb the tests.
func _keep_filming() -> void:
	while true:
		await _wait(0.5)
		if is_instance_valid(main) and main.camera_view._open and not main.camera_view._worker:
			main.camera_view._open.set_ycbcr_images(y, cbcr)


func _options() -> void:
	for button: Button in [main.controls.character, main.controls.wide, main.controls.more, main.controls.photo, main.controls.record, main.controls.flip]:
		check("%s fits on the screen" % button.text, main.get_rect().encloses(button.get_global_rect()))
	check("the slider keeps some length, %.0f" % main.controls.slider.size.x, main.controls.slider.size.x > 200.0)
	check("the picture is clear of the controls", main.frame.area.end.y <= main.controls.position.y)
	_picture("")
	await _light()
	await _press(main.controls.more)
	check("More opens", main.more.visible)
	check("the hand sign is off by default", not main.more.hand_sign)
	check("so is the tracking view", not main.overlay.visible and not main.tracker.keep_points)
	await _press(main.more.buttons.countdown)
	await _press(main.more.buttons.limit)
	await _press(main.more.buttons.hand_sign)
	await _press(main.more.buttons.room_light)
	await _press(main.more.buttons.show_tracking)
	await _press(main.more.buttons.body_model)
	check("the body model changes: %s" % main.more.buttons.body_model.value.text, main.more.buttons.body_model.value.text == "Full" and main.body_tracker._model().contains("full"))
	check("the tracking view turns on", main.overlay.visible and main.tracker.keep_points and main.body_tracker.keep_points and main.hand_tracker.keep_points)
	check("options change: %s" % main.more.buttons.countdown.value.text, main.more.countdown == 3 and main.more.limit == 15 and main.more.hand_sign)
	await _frames(2)
	_picture("_more")
	main.camera_view.feed.feed_is_active = false
	main.free()
	main = await _launch()
	await _show(main, y, cbcr)
	check("options survive a restart", main.more.countdown == 3 and main.more.limit == 15 and main.more.hand_sign and not main.more.room_light and main.more.buttons.countdown.value.text == "3 s")
	check("so does the tracking view", main.overlay.visible and main.tracker.keep_points)
	check("and the body model", main.body_tracker.model == 1)
	await _press(main.controls.more)
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check("back closes More", not main.more.visible)
	main.more.hand_sign = false


## The camera's picture lights the character, unless that is switched off.
func _light() -> void:
	check("the room's light is matched by default", main.more.room_light)
	var bright: Image = y
	y = Image.create(64, 36, false, Image.FORMAT_R8)
	y.fill(Color(0.15, 0, 0))
	await _until(func() -> bool: return main.avatar_view.light.get_luminance() < 0.6 and main.avatar_view.modulate.get_luminance() < 0.7)
	check("a dark room darkens the character, %.2f" % main.avatar_view.modulate.get_luminance(), main.avatar_view.modulate.get_luminance() < 0.7)
	main.more.room_light = false
	await _until(func() -> bool: return main.avatar_view.modulate.get_luminance() > 0.95)
	check("not when it is switched off", main.avatar_view.light == Color.WHITE and main.avatar_view.modulate.get_luminance() > 0.95)
	main.more.room_light = true
	y = bright
	main.camera_view._open.set_ycbcr_images(y, cbcr)


func _recording() -> void:
	await _press(main.controls.record)
	await _frames(2)
	check("nothing records during the countdown", "start" not in fake.calls and main.countdown.running)
	check("the button says Cancel", main.controls.record.text == "Cancel")
	check("the other buttons wait", main.controls.flip.disabled and main.controls.more.disabled and main.controls.photo.disabled and main.controls.wide.disabled and main.controls.character.disabled)
	_picture("_countdown")
	await _wait(3.3)
	check("then it records", fake.calls.count("start") == 1 and main.recorder.recording and not main.countdown.visible)
	_picture("_recording")
	check("flip works while recording, a photo does not", not main.controls.flip.disabled and main.controls.photo.disabled)
	check("the recorder knows how late the picture is", fake.late_ms == CameraView.HOLD_MS)
	main.more.limit = 1
	await _wait(1.3)
	var area: Rect2 = main.camera_view.image_rect()
	var wanted := Rect2(area.position / Vector2(main.stage.size), area.size / Vector2(main.stage.size))
	check("frames of the picture's area arrive, %d of %s" % [fake.frames, fake.crop], fake.frames > 5 and fake.crop.is_equal_approx(wanted)
			and fake.drawn == RenderingServer.texture_get_native_handle(RenderingServer.viewport_get_texture(main.stage.get_viewport_rid())))
	check("it stops by itself", fake.calls.count("stop") == 1 and not main.recorder.recording)
	await _wait(FakeRecorder.SAVING)
	check("it says where the video is: %s" % main.status.text, main.status.text.contains("Movies/Luminate"))
	main.more.limit = 0
	await _press(main.controls.record)
	await _wait(1.0)
	await _press(main.controls.record)
	await _wait(3.0)
	check("a second tap cancels", fake.calls.count("start") == 1 and not main.countdown.running and main.controls.record.text == "Record")
	await _press(main.controls.record)
	main.notification(NOTIFICATION_APPLICATION_PAUSED)
	await _wait(3.3)
	check("leaving the app cancels", fake.calls.count("start") == 1 and not main.countdown.running)
	main.more.countdown = 0
	await _press(main.controls.record)
	check("without a countdown it records at once", fake.calls.count("start") == 2 and main.recorder.recording)
	await _press(main.controls.record)
	check("and stops", fake.calls.count("stop") == 2 and not main.recorder.recording)
	await _wait(FakeRecorder.SAVING + 0.1)
	fake.error = "No space left"
	await _press(main.controls.record)
	check("a failure to start is explained", main.status.text == "No space left" and not main.recorder.recording)
	fake.error = ""


func _photos() -> void:
	await _press(main.controls.photo)
	await _until(func() -> bool: return main.status.text.begins_with("Photo") and main._flash.color.a == 0.0)
	var image := Image.new()
	image.load_jpg_from_buffer(fake.photo)
	check("the photo is the picture's area, %s" % image.get_size(), image.get_size() == Vector2i(main.camera_view.image_rect().size))
	_picture("_saved")
	check("it says where the photo is: %s" % main.status.text, main.status.text == "Photo saved in Pictures/Luminate")
	var shown := get_viewport().get_texture().get_image()
	var scale := Vector2(shown.get_size()) / main.size
	var place: Rect2 = main.frame.area
	for corner in [Vector2(0.03, 0.03), Vector2(0.97, 0.03), Vector2(0.03, 0.97), Vector2(0.97, 0.97)]:
		var there := image.get_pixelv(Vector2i(corner * Vector2(image.get_size())))
		var here := shown.get_pixelv(Vector2i((place.position + corner * place.size) * scale))
		check("the photo's corner %s is as on the screen, %.2f and %.2f" % [corner, there.r, here.r], absf(there.r - here.r) < 0.04)
	check("the flash is over", main._flash.color.a == 0.0)
	fake.error = "No space left"
	await _press(main.controls.photo)
	await _until(func() -> bool: return main.status.text.contains("No space left"))
	check("a failure is explained", main.status.text.contains("No space left"))
	fake.error = ""
	main.more.countdown = 3
	var saved := fake.calls.count("savePhoto")
	await _press(main.controls.photo)
	check("photos use the countdown", main.countdown.running and fake.calls.count("savePhoto") == saved)
	await _wait(3.5)
	main.more.hand_sign = true
	await _press(main.controls.photo)
	await _hold(2.0)
	check("posing with a V does not cancel a photo", main.countdown.running)
	await _hold(1.5)
	check("nor start a recording", not main.recorder.recording and not main.countdown.running)
	main.more.hand_sign = false
	saved += 1
	check("and are then taken", fake.calls.count("savePhoto") == saved + 1 and not main.recorder.recording)
	main.more.countdown = 0


## The file is written after a recording has stopped, which takes a moment.
func _saving() -> void:
	fake.saving = 2.0 # Longer than the taps take, also on a busy computer.
	var starts := fake.calls.count("start")
	await _press(main.controls.record)
	await _press(main.controls.record)
	await _press(main.controls.record)
	check("a new recording waits for the last file", not main.recorder.recording and fake.calls.count("start") == starts + 1)
	await _wait(fake.saving + 0.1)
	await _press(main.controls.record)
	await _wait(fake.saving + 0.1)
	check("and then goes on undisturbed", main.recorder.recording and fake.calls.count("start") == starts + 2)
	var stops := fake.calls.count("stop")
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check("back ends a recording, not the app", fake.calls.count("stop") == stops + 1 and not main.recorder.recording and not main.quitting)
	await _frames(1)
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check("back again waits for the file", main.recorder.saving and not main.quitting)
	main.quit_when_saved = false # Or the test would end here.
	await _wait(fake.saving + 0.1)
	check("the file is saved", not main.recorder.saving)
	fake.saving = FakeRecorder.SAVING


## `times` are in milliseconds, with the sign shown from each first to each second.
func _fired(shown: Array, until: int) -> Array[int]:
	var sign := HandSign.new()
	var out: Array[int] = []
	for now in range(0, until + 1, 100):
		var seen := shown.any(func(span: Array) -> bool: return now >= span[0] and now <= span[1])
		if sign.update([_hand(true)] if seen else [_hand(false)], 50_000 + now):
			out.append(now)
	return out


func _sign() -> void:
	check("the made hand is a victory sign, an open one is not", HandSign.is_victory(_hand(true)) and not HandSign.is_victory(_hand(false)))
	check("1.4 s is too short", _fired([[0, 1400]], 3000).is_empty())
	check("1.5 s works once, also when held on", _fired([[0, 5000]], 6000) == [1500])
	check("a 0.2 s miss is forgiven", _fired([[0, 700], [1000, 2000]], 3000) == [1500])
	check("a 0.5 s miss is not", _fired([[0, 700], [1300, 2700]], 3000).is_empty())
	check("it works again after a pause", _fired([[0, 2000], [2700, 5000]], 6000) == [1500, 4200])
	var starts := fake.calls.count("start")
	await _hold(1.8)
	check("the sign does nothing while the option is off", not main.countdown.running and not main.recorder.recording)
	main.more.hand_sign = true
	main.more.show()
	await _hold(1.8)
	check("nor while a page is open", not main.countdown.running)
	main.more.hide()
	await _hold(1.0)
	check("a bar shows the progress, %.0f" % (main.controls.record.held * 100.0), main.controls.record.held > 0.4)
	_picture("_sign")
	await _hold(0.8)
	check("the sign starts a countdown of at least 3 s", main.countdown.running and main.countdown.text == "3")
	await _hold(3.3)
	check("holding on does not cancel it, and it records", main.recorder.recording and fake.calls.count("start") == starts + 1)
	await _wait(0.7)
	await _hold(1.8)
	check("the sign stops the recording", not main.recorder.recording and not main.countdown.running)
	main.more.hand_sign = false


func _hold(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		main._on_hands_tracked([_hand(true)])
		await _wait(0.1)


## A hand with straight fingers; for a victory sign, the last two are bent.
func _hand(victory: bool) -> HandTracker.Hand:
	var hand := HandTracker.Hand.new()
	hand.joints.resize(21)
	for i in 4:
		hand.joints[1 + i] = Vector3(0.03 + 0.01 * i, 0.03 + 0.02 * i, 0)
		for finger in 4:
			var bent := victory and finger >= 2
			var x := 0.025 - 0.018 * finger
			hand.joints[5 + finger * 4 + i] = [Vector3(x, 0.09, 0), Vector3(x, 0.11, 0.03), Vector3(x, 0.09, 0.05), Vector3(x, 0.07, 0.03)][i] if bent else Vector3(x, 0.09 + 0.03 * i, 0)
	return hand


func _clips() -> void:
	check("titles show the length", ClipStore.length({"kind": "video", "taken": 0, "seconds": 80}).ends_with("1:20"))
	await _press(main.controls.more)
	await _press(main.more.buttons.clips)
	check("an empty list says so", main.clips.visible and main.clips.message.text == "Nothing recorded yet.")
	main.clips.hide()
	for i in 3:
		fake.clips.append({"uri": "clip%d" % i, "kind": "photo" if i == 1 else "video", "taken": 1798380000 - i * 100, "seconds": 0 if i == 1 else 20})
	await _press(main.more.buttons.clips)
	var rows: VBoxContainer = main.clips.rows
	check("three clips are listed", rows.get_child_count() == 3 and main.clips.message.text == "")
	_picture("_clips")
	await _press(rows.get_child(0).get_child(0))
	check("a title opens the clip", fake.calls.back() == "openClip clip0")
	await _press(rows.get_child(1).get_child(1))
	check("Share shares it", fake.calls.back() == "shareClip clip1")
	await _press(rows.get_child(0).get_child(2))
	check("one tap does not delete", fake.calls.back() == "shareClip clip1" and rows.get_child(0).get_child(2).text == "Sure?")
	await _wait(3.3)
	check("and is forgotten after a while", rows.get_child(0).get_child(2).text == "")
	for i in 2:
		await _press(rows.get_child(0).get_child(2))
	check("two taps delete", rows.get_child_count() == 2 and fake.calls.back() == "deleteClip clip0")
	fake.error = "This clip no longer exists."
	fake.clips.remove_at(0)
	await _press(rows.get_child(0).get_child(0))
	check("a missing clip is explained", main.clips.message.text == "This clip no longer exists.")
	check("and leaves the list", rows.get_child_count() == 1)
	fake.error = ""
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check("back closes the clips, then More", not main.clips.visible and main.more.visible)
	await _frames(1)
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check("in that order", not main.more.visible)


func _press(button: Button) -> void:
	await _tap(button.get_global_rect().get_center())


func _picture(name: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].replace(".png", name + ".png"))
