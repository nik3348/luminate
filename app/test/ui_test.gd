extends Node
## What the tests of the app's screen share: two fake cameras, and simulated touches.

class FakeFeed extends CameraFeed:
	var delay_ms := 0 # Real cameras are slow to open and close.
	var opened := 0
	var broken := false
	func _activate_feed() -> bool:
		opened += 1
		OS.delay_msec(delay_ms)
		return not broken
	func _deactivate_feed() -> void:
		OS.delay_msec(delay_ms)
	var chosen := "" # The size asked for.
	func _get_formats() -> Array:
		return [[3280, 2464], [1920, 1080], [1440, 1080], [1280, 960], [1080, 1080], [1280, 720], [640, 480]].map(
				func(s: Array) -> Dictionary: return {"width": s[0], "height": s[1], "format": "YUV_420_888"})
	func _set_format(index: int, _parameters: Dictionary) -> bool:
		var format: Dictionary = _get_formats()[index]
		chosen = "%dx%d" % [format.width, format.height]
		if feed_is_active:
			chosen += " while open" # Real cameras refuse that.
		return true

var failures := 0


func _set_up() -> void:
	# Otherwise the real mouse, moving over the window, cancels simulated taps.
	get_window().mouse_passthrough = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
	CameraServer.monitoring_feeds = true
	for info in [["front", CameraFeed.FEED_FRONT], ["back", CameraFeed.FEED_BACK]]:
		var feed := FakeFeed.new()
		feed.set_name(info[0])
		feed.set_position(info[1])
		CameraServer.add_feed(feed)
		feed.feed_transform = Transform2D(deg_to_rad(270), Vector2.ZERO) # Upright, as on a phone.


## Waits for something to become true, for a few seconds at most: the computer may be busy.
func _until(is_true: Callable) -> void:
	var end := Time.get_ticks_msec() + 4000
	while not is_true.call() and Time.get_ticks_msec() < end:
		await _frames(1)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func check(what: String, ok: bool) -> void:
	print("ok   " if ok else "BAD  ", what)
	failures += int(not ok)


func _launch() -> Control:
	var main: Control = load("res://main.tscn").instantiate()
	add_child(main)
	await _frames(20)
	return main


## Waits for the camera to open, then sends an image from it.
func _show(main: Control, y: Image, cbcr: Image) -> void:
	while main.camera_view._worker:
		await _frames(1)
	main.camera_view._open.set_ycbcr_images(y, cbcr)
	await _frames(3)


func _eyes_on_screen(main: Control) -> Vector2:
	var view: AvatarView = main.avatar_view
	var eyes := view.skeleton.global_transform * (view.skeleton.get_bone_global_rest(view._head).origin + view._turn * view._eyes)
	var viewport: SubViewport = view._camera.get_viewport()
	return view._camera.unproject_position(eyes) * main.size / Vector2(viewport.size)


func _tap(at: Vector2) -> void:
	await _button(at, true)
	await _button(at, false)


func _drag(from: Vector2, to: Vector2) -> void:
	await _button(from, true)
	for i in 10:
		var motion := InputEventMouseMotion.new()
		motion.position = from.lerp(to, (i + 1) / 10.0)
		motion.relative = (to - from) / 10.0
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(motion, true)
		await _frames(1)
	await _button(to, false)


func _button(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	get_viewport().push_input(event, true)
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
