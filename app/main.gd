extends Control
## Luminate: a VRM character that follows the user's face over the live camera.

const SETTINGS := "user://settings.cfg"

## Everything that belongs in the video. The controls are drawn outside it.
var stage := SubViewport.new()
var camera_view := CameraView.new()
var avatar_view := AvatarView.new()
var recorder := VideoRecorder.new()
var tracker := FaceTracker.new()
var body_tracker := BodyTracker.new()
var hand_tracker := HandTracker.new()
var arm_check := ArmCheck.new()
var frame := PictureFrame.new()
var overlay := TrackingOverlay.new()
var controls := Controls.new()
var panel := CharacterPanel.new()
var more := MorePanel.new()
var clips := ClipPanel.new()
var countdown := Countdown.new()
var hand_sign := HandSign.new()
var recenter := Button.new() # Over the picture, but not in the video.
var settings := ConfigFile.new()
var status := Note.new()
## Set when the app is about to close, and when it will once the video is saved.
var quitting := false
var quit_when_saved := false
var _loader: Thread
var _after_countdown: Callable
var _starting := false
var _flash := ColorRect.new()
var _gliding: Tween
var _light_ms := 0 # When the room's light was last measured.
var _sign_ms := 0 # When hands were last looked at.
var _back_frame := -1
var _notices := 0 # Messages so far. Each shows for a few seconds, over the lasting one below.
var _camera_message := ""
var _elapsed := 0.0
var _slowest := 0.0 # Longest wait between frames since the last statistics.
var _capturing := false
var _new_frame := false
var _results := 0
var _bodies := 0
var _hands := 0
var _face: FaceTracker.Face
var _peak_blink := 0.0


func _ready() -> void:
	stage.disable_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	stage.add_child(camera_view)
	stage.add_child(avatar_view)
	var picture := TextureRect.new()
	picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.texture = stage.get_texture()
	add_child(picture)
	add_child(frame)
	add_child(overlay)
	resized.connect(_fit_stage)
	controls.item_rect_changed.connect(_fit_stage)
	_flash.color = Color.TRANSPARENT
	_flash.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_flash)
	add_child(countdown)
	countdown.done.connect(func() -> void: _after_countdown.call())
	add_child(recorder)
	recorder.finished.connect(_on_recorded)
	add_child(tracker)
	add_child(body_tracker)
	body_tracker.tracked.connect(_on_body_tracked)
	add_child(hand_tracker)
	hand_tracker.tracked.connect(_on_hands_tracked)
	camera_view.frame_shown.connect(_on_shown)
	camera_view.frame_taken.connect(_on_taken)
	tracker.tracked.connect(_on_tracked)
	status.add_theme_font_size_override("font_size", 30)
	status.add_theme_stylebox_override("normal", Look.box(Color(Look.NIGHT, 0.85), 28, 24))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.mouse_filter = MOUSE_FILTER_IGNORE
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	status.offset_left = 32
	status.offset_right = -32
	status.offset_top = 80
	add_child(status)
	add_child(controls)
	Look.plain(recenter, "recenter", 40)
	recenter.text = "Recenter"
	recenter.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	recenter.add_theme_font_size_override("font_size", 28)
	recenter.add_theme_constant_override("h_separation", 12)
	for state in ["normal", "hover", "pressed"]:
		var pill := Look.box(Color(Look.NIGHT, 0.95 if state == "pressed" else 0.7), 42)
		pill.content_margin_left = 26
		pill.content_margin_right = 32
		recenter.add_theme_stylebox_override(state, pill)
	recenter.pressed.connect(_recenter)
	add_child(recenter)
	_fit_stage()
	for page: ScreenPanel in [panel, more, clips]:
		add_child(page)
	get_tree().quit_on_go_back = false # See _notification.
	panel.chosen.connect(_use_character)
	panel.removed.connect(_remove_character)
	panel.name_typed.connect(_rename_character)
	panel.add_pressed.connect(_pick_file)
	controls.character_pressed.connect(func() -> void:
		panel.message.text = ""
		panel.refresh(_character())
		panel.show())
	controls.size_changed.connect(func(value: float) -> void: avatar_view.size_factor = value)
	controls.size_settled.connect(_save)
	controls.more_pressed.connect(more.show)
	controls.slider.drag_started.connect(_stop_gliding)
	more.changed.connect(_save)
	more.changed.connect(_set_tracking)
	more.clips_pressed.connect(func() -> void:
		clips.refresh()
		clips.show())
	controls.flip_pressed.connect(_flip)
	controls.record_pressed.connect(_toggle_recording)
	controls.photo_pressed.connect(_take_photo)
	settings.load(SETTINGS) # Missing on the first run, which leaves the defaults.
	avatar_view.nudge = settings.get_value("avatar", "nudge", Vector2.ZERO)
	avatar_view.nudge_whole = settings.get_value("avatar", "nudge_whole", Vector2.ZERO)
	more.countdown = settings.get_value("filming", "countdown", 0)
	more.limit = settings.get_value("filming", "limit", 0)
	more.hand_sign = settings.get_value("filming", "hand_sign", false)
	more.room_light = settings.get_value("filming", "room_light", true)
	more.show_tracking = settings.get_value("debug", "show_tracking", false)
	more.body_model = clampi(settings.get_value("tracking", "body_model", 0), 0, BodyTracker.MODELS.size() - 1)
	more.show_values()
	_set_tracking()
	controls.slider.value = settings.get_value("avatar", "size", 1.0)
	avatar_view.size_factor = controls.slider.value # It sends no signal for the value it starts with.
	camera_view.status_changed.connect(func(text: String) -> void:
		_camera_message = text
		status.text = text
		if text:
			print(text))
	camera_view.wide = settings.get_value("camera", "wide", false)
	controls.wide.set_pressed_no_signal(camera_view.wide)
	controls.wide_toggled.connect(_set_wide)
	camera_view.start(settings.get_value("camera", "position", CameraFeed.FEED_FRONT))
	_load_saved_character()


func _exit_tree() -> void:
	if _loader:
		_loader.wait_to_finish()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		countdown.cancel()
	# Android's back button closes what is open first, then the app.
	# One press arrives twice in the same frame, so the repeat is ignored.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _back_frame != Engine.get_process_frames():
		_back_frame = Engine.get_process_frames()
		for page: ScreenPanel in [clips, more, panel]:
			if page.visible:
				page.hide()
				return
		if countdown.running:
			countdown.cancel()
		elif recorder.recording:
			recorder.stop()
		elif recorder.saving: # Closing the app now would lose the video.
			quit_when_saved = true
		else:
			_quit()


func _quit() -> void:
	quitting = true
	get_tree().quit()


func _character() -> String:
	return settings.get_value("avatar", "character", CharacterStore.SAMPLE)


func _load_saved_character() -> void:
	# Still set if the app died while loading this character. Trying it again
	# could stop the app from ever opening.
	var suspect: String = settings.get_value("avatar", "loading", "")
	if suspect:
		settings.set_value("avatar", "loading", "")
		settings.set_value("avatar", "character", CharacterStore.SAMPLE)
		_save()
		_notify("%s did not load last time, so the sample is shown." % CharacterStore.title(suspect))
	if not await _use_character(_character()):
		await _use_character(CharacterStore.SAMPLE)


## Loads a character and switches to it. Returns whether that worked.
func _use_character(path: String) -> bool:
	if _loader:
		return false
	if path == CharacterStore.NONE:
		avatar_view.clear()
		settings.set_value("avatar", "character", path)
		_save()
		_tell_panel("", false)
		return true
	settings.set_value("avatar", "loading", path)
	_save()
	_tell_panel("Loading %s..." % CharacterStore.title(path), true)
	var model: Node3D
	if path == CharacterStore.SAMPLE:
		model = load(path).instantiate()
	elif FileAccess.file_exists(path):
		model = await _in_background(VrmLoader.load_file.bind(path))
	var ok := model != null and avatar_view.show_model(model)
	if ok:
		settings.set_value("avatar", "character", path)
		# Let it be drawn before trusting it.
		for i in 10:
			await get_tree().process_frame
	elif model:
		model.free()
	settings.set_value("avatar", "loading", "")
	_save()
	_tell_panel("" if ok else "%s could not be loaded." % CharacterStore.title(path), false)
	return ok


func _pick_file() -> void:
	# No filter: Android does not know the .vrm type and would grey the files out.
	var error := DisplayServer.file_dialog_show("Choose a .vrm file", "", "", false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(),
			func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
				if ok and not paths.is_empty():
					_add_character(paths[0]))
	if error:
		_tell_panel("The file picker could not be opened.", false)


func _add_character(source: String) -> void:
	if _loader:
		return
	_tell_panel("Reading the file...", true)
	var known := CharacterStore.list()
	var result: Dictionary = await _in_background(CharacterStore.add.bind(source))
	if result.has("error"):
		_tell_panel(result.error, false)
	elif not await _use_character(result.path) and result.path not in known:
		CharacterStore.remove(result.path)
		_tell_panel("That character could not be loaded, so it was not added.", false)


func _remove_character(path: String) -> void:
	CharacterStore.remove(path)
	if path == _character():
		await _use_character(CharacterStore.SAMPLE)
	else:
		_tell_panel("", false)


func _rename_character(path: String, wanted: String) -> void:
	if settings.get_value("avatar", "loading", ""): # It would be remembered by its old name.
		panel.message.text = "Wait until the character is loaded."
		return
	var result := CharacterStore.rename(path, wanted)
	if result.has("error"):
		panel.message.text = result.error # The field stays open, to try another name.
		return
	if path == _character():
		settings.set_value("avatar", "character", result.path)
		_save()
	_tell_panel("", false)


func _tell_panel(text: String, busy: bool) -> void:
	panel.refresh(_character())
	panel.set_busy(busy)
	panel.message.text = text
	if text:
		print(text)


## Runs slow work on a thread, so that the camera keeps moving.
func _in_background(work: Callable) -> Variant:
	_loader = Thread.new()
	_loader.start(func() -> Variant:
		Thread.set_thread_safety_checks_enabled(false) # The nodes made are not in the tree.
		return work.call())
	while _loader.is_alive():
		await get_tree().process_frame
	var result: Variant = _loader.wait_to_finish()
	_loader = null
	return result


## Draws the stage at the screen's real resolution, and keeps the picture clear
## of the controls where there is room.
func _fit_stage() -> void:
	var scale := get_viewport().get_screen_transform().get_scale()
	stage.size = Vector2i((size * scale).round())
	recenter.position = Vector2(size.x / 2.0, controls.position.y - 40.0) - Vector2(recenter.get_combined_minimum_size().x / 2.0, Look.TOUCH)
	camera_view.bottom_space = (size.y - controls.position.y + 16.0) * scale.y


## Starts or stops recording, or stops the countdown to it. `at_least` is the
## shortest countdown in seconds.
func _toggle_recording(at_least := 0) -> void:
	if recorder.recording:
		recorder.stop()
	elif countdown.running:
		countdown.cancel()
	elif recorder.saving:
		_notify("Still saving the last video.")
	elif not _starting and _camera_is_ready():
		_starting = true
		# Before the countdown, so that the question comes while the user is near.
		var error := await recorder.prepare()
		_starting = false
		if error:
			_notify(error)
		else:
			_count_down(_record, at_least)


func _record() -> void:
	if _camera_is_ready():
		var error := recorder.start(stage, camera_view.image_rect())
		if error:
			_notify(error)


func _take_photo() -> void:
	if not countdown.running and _camera_is_ready():
		_count_down(func() -> void:
			if not _camera_is_ready():
				return
			_flash.position = frame.area.position
			_flash.size = frame.area.size
			_flash.color = Color.WHITE
			create_tween().tween_property(_flash, "color", Color(1, 1, 1, 0), 0.15)
			var error := await PhotoSaver.save(stage, camera_view.image_rect())
			_notify(error if error else "Photo saved in Pictures/Luminate"))


func _camera_is_ready() -> bool:
	if camera_view.has_picture():
		return true
	_notify("The camera is not ready yet.")
	return false


## Does something after the countdown that the user chose.
func _count_down(then: Callable, at_least := 0) -> void:
	_after_countdown = then
	countdown.begin(maxi(more.countdown, at_least))


func _on_recorded(error: String) -> void:
	if quit_when_saved:
		_quit()
		return
	_notify(error if error else "Video saved in Movies/Luminate")


## Shows a message for a few seconds.
func _notify(text: String) -> void:
	print(text)
	_notices += 1
	var mine := _notices
	status.text = text
	await get_tree().create_timer(4.0).timeout
	if mine == _notices: # Else a newer one is showing.
		status.text = _camera_message


## Dragging anywhere outside the buttons moves the character.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_stop_gliding()
		avatar_view.drag(event.relative * stage.size.y / size.y)
	elif event is InputEventMouseButton and not event.pressed:
		_save()


## Puts the character back on the user, at its normal size. It glides, because a jump
## would look bad in a video.
func _recenter() -> void:
	_stop_gliding()
	_gliding = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_gliding.tween_property(avatar_view, avatar_view.nudge_name(), Vector2.ZERO, 0.25)
	_gliding.tween_property(controls.slider, "value", 1.0, 0.25)
	_gliding.finished.connect(_save)


func _stop_gliding() -> void:
	if _gliding:
		_gliding.kill()


func _flip() -> void:
	var front: bool = settings.get_value("camera", "position", CameraFeed.FEED_FRONT) == CameraFeed.FEED_FRONT
	var wanted := CameraFeed.FEED_BACK if front else CameraFeed.FEED_FRONT
	settings.set_value("camera", "position", wanted)
	_save()
	camera_view.start(wanted)


func _set_wide(on: bool) -> void:
	settings.set_value("camera", "wide", on)
	_save()
	camera_view.wide = on
	camera_view.start(settings.get_value("camera", "position", CameraFeed.FEED_FRONT))


func _save() -> void:
	settings.set_value("avatar", "nudge", avatar_view.nudge)
	settings.set_value("avatar", "nudge_whole", avatar_view.nudge_whole)
	settings.set_value("avatar", "size", avatar_view.size_factor)
	settings.set_value("filming", "countdown", more.countdown)
	settings.set_value("filming", "limit", more.limit)
	settings.set_value("filming", "hand_sign", more.hand_sign)
	settings.set_value("filming", "room_light", more.room_light)
	settings.set_value("debug", "show_tracking", more.show_tracking)
	settings.set_value("tracking", "body_model", more.body_model)
	settings.save(SETTINGS)


func _set_tracking() -> void:
	overlay.visible = more.show_tracking
	body_tracker.model = more.body_model
	for worker: ImageWorker in [tracker, body_tracker, hand_tracker]:
		worker.keep_points = more.show_tracking


func _on_shown() -> void:
	var scale := size / Vector2(stage.size)
	var shown := camera_view.image_rect()
	frame.area = Rect2(shown.position * scale, shown.size * scale)
	avatar_view.picture = Rect2(shown.position / Vector2(stage.size), shown.size / Vector2(stage.size))
	avatar_view.shown_ms = camera_view.shown_ms()
	overlay.area = frame.area
	overlay.shown_ms = avatar_view.shown_ms


## Hands the new picture to tracking.
func _on_taken() -> void:
	_new_frame = true
	if _capturing:
		return
	_capturing = true
	while _new_frame: # Another one may arrive while this one is copied.
		_new_frame = false
		var image: Image = await camera_view.capture()
		if image:
			var ms: int = image.get_meta("ms")
			if not more.room_light:
				avatar_view.light = Color.WHITE
			elif Time.get_ticks_msec() - _light_ms >= RoomLight.INTERVAL_MS:
				_light_ms = Time.get_ticks_msec()
				avatar_view.light = RoomLight.measure(image)
			if body_tracker.is_due():
				body_tracker.submit(image.duplicate(), ms)
			if hand_tracker.is_due() and _wants_hands():
				hand_tracker.submit(image.duplicate(), ms)
			tracker.submit(image, ms)
	_capturing = false


## Without a character, hands only matter for the hand sign and the tracking view.
func _wants_hands() -> bool:
	return avatar_view.body_pose.wants_hands() if avatar_view.body_pose else more.hand_sign or more.show_tracking


func _on_tracked(face: FaceTracker.Face) -> void:
	_results += 1
	_face = face
	overlay.add("face", tracker.result_ms, face)
	if face:
		_peak_blink = maxf(_peak_blink, minf(face.shapes.eyeBlinkLeft, face.shapes.eyeBlinkRight))
	avatar_view.follow(face, camera_view.image_rect())


func _on_hands_tracked(hands: Array) -> void:
	_hands += 1
	overlay.add("hands", hand_tracker.result_ms, hands)
	avatar_view.follow_hands(hands)
	_sign_ms = Time.get_ticks_msec()
	if more.hand_sign and not (panel.visible or more.visible or clips.visible) and hand_sign.update(hands, _sign_ms):
		if not countdown.running: # People pose with this sign for photos.
			_toggle_recording(3) # Time to put the hand down.


func _on_body_tracked(body: BodyTracker.Body) -> void:
	_bodies += 1
	overlay.add("body", body_tracker.result_ms, body)
	arm_check.check(body)
	tracker.aim(body)
	avatar_view.follow_body(body, camera_view.image_rect())
	if avatar_view.body_pose:
		var hurry := avatar_view.body_pose.hurries()
		hand_tracker.set_pace(hurry, body != null and body.has_wrist())
		body_tracker.interval_ms = BodyTracker.HURRY_MS if hurry else BodyTracker.MIN_INTERVAL_MS
	else:
		hand_tracker.set_pace(false, body != null and body.has_wrist())
		body_tracker.interval_ms = BodyTracker.MIN_INTERVAL_MS


func _process(delta: float) -> void:
	if recorder.recording and more.limit > 0 and recorder.seconds >= more.limit:
		recorder.stop()
	recenter.visible = avatar_view.is_moved()
	controls.show_slider(_character() != CharacterStore.NONE)
	camera_view.hold = recorder.recording or countdown.running
	controls.show_recording(recorder.recording, int(recorder.seconds), countdown.running)
	var signing := more.hand_sign and Time.get_ticks_msec() - _sign_ms < HandSign.GAP_MS
	controls.show_sign(hand_sign.progress if signing else 0.0)
	_slowest = maxf(_slowest, delta)
	_elapsed += delta
	if _elapsed < 1.0:
		return
	if OS.has_feature("mobile"): # Computers draw this in software, slowly.
		camera_view.judge(Engine.get_frames_per_second())
	print("%s: camera %s %.0f fps (gaps %s ms), app %d fps (slowest %.0f ms), tracking %.0f fps (%.0f ms, done after %d), body (%s) %.0f fps (%.0f ms, %d), hands %.0f fps (%.0f ms, %d), arms %s, legs %s | %s" % [
			camera_view.feed.get_name() if camera_view.feed else "none", camera_view.image_size, camera_view.fps, camera_view.gaps, Engine.get_frames_per_second(), _slowest * 1000.0, _results / _elapsed, tracker.detect_ms, tracker.age_ms,
			BodyTracker.MODELS[body_tracker.model], _bodies / _elapsed, body_tracker.detect_ms, body_tracker.age_ms, _hands / _elapsed, hand_tracker.detect_ms, hand_tracker.age_ms, avatar_view.body_pose.describe() if avatar_view.body_pose else "none",
			avatar_view.body_pose.legs.describe() if avatar_view.body_pose else "none", _describe()])
	overlay.speeds = {
		"face": "%.0f/s %.0f ms" % [_results / _elapsed, tracker.detect_ms],
		"body": "%s %.0f/s %.0f ms" % [BodyTracker.MODELS[body_tracker.model], _bodies / _elapsed, body_tracker.detect_ms],
		"hands": "%.0f/s %.0f ms" % [_hands / _elapsed, hand_tracker.detect_ms],
	}
	_results = 0
	_bodies = 0
	_hands = 0
	_peak_blink = 0.0
	_elapsed = 0.0
	_slowest = 0.0


func _describe() -> String:
	if _face == null:
		return "No face found"
	var turn := _face.rotation.get_euler() * 180.0 / PI
	return "Face at %.0f cm, up/down %.0f, turn %.0f, tilt %.0f, blink %.2f, jaw %.2f, smile %.2f, brows %.2f" % [
		_face.distance, turn.x, turn.y, turn.z, _peak_blink, _face.shapes.jawOpen,
		_face.shapes.mouthSmileLeft, avatar_view.brows.lift]
