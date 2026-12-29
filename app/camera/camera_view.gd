class_name CameraView
extends Control
## Live camera preview through Godot's CameraServer. Handles permission, format
## choice, rotation and mirroring. All Android-specific camera code lives here.

signal status_changed(text: String)
## Emitted when the camera has sent a new image, for tracking.
signal frame_taken
## Emitted when a new image is on screen, HOLD_MS later.
signal frame_shown

## As many pixels as the video and the screen have across.
const TALL := Vector2i(1920, 1080)
## The shape of the whole sensor. Tall pictures are cut from it, at the sides.
const WIDE := Vector2i(1440, 1080)
## The same for phones that cannot keep up; see judge().
const LIGHT_TALL := Vector2i(1280, 720)
const LIGHT_WIDE := Vector2i(1280, 960)
## The app is too slow when it draws fewer pictures a second than this, for so many
## seconds in a row.
const SLOW := 38.0
const SLOW_SECONDS := 8
## Longest side of the images handed to face tracking.
const SMALL_SIDE := 640.0
## Pictures are shown this many milliseconds after they came, so that tracking has found the
## user on them by then, and the character moves together with them.
const HOLD_MS := 170
## Room for the pictures that wait, at 30 a second: the one on screen, up to six later ones,
## and the next.
const SLOTS := 8
## Seconds without a new picture after which the camera is opened again. Android can
## restart its camera service, and says nothing about it.
const STALL := 3.0
## Longest that leaving the app waits for a camera that is being opened.
const PATIENCE_MS := 1500
## Seconds after which a camera that is being opened is reported as stuck.
const STUCK := 10.0

## The camera whose image is on screen.
var feed: CameraFeed
var fps := 0.0
## Milliseconds between its pictures in the last second: the shortest, the usual and the
## longest. Long exposures make all of them long; lost pictures only some.
var gaps := Vector3i.ZERO
## Of the camera's image, as the camera sends it.
var image_size := Vector2i.ZERO
## Whether to show the whole sensor. Takes effect at the next start().
var wide := false
## Whether the camera is asked for smaller pictures. Lasts until the app is closed.
var light := false
## Keeps the size of the pictures as it is, during a recording.
var hold := false
## Height at the bottom to keep clear of the picture, if there is room.
var bottom_space := 0.0
var _wanted: CameraFeed
var _position := CameraFeed.FEED_FRONT # Of the camera asked for last.
var _open: CameraFeed # Open, or being opened by the worker.
var _open_wide := false
var _slow_seconds := 0
var _worker: Thread
static var _stuck: Array[Thread] = []
var _paused := false
var _silent := 0.0
var _reopen := false
var _failed := false
var _preview := TextureRect.new()
var _material := ShaderMaterial.new() # Turns the camera's image into a picture.
var _slots: Array[Slot] = [] # Used in turn.
var _shown := -1
var _newest := -1
var _small := SubViewport.new()
var _small_rect := ColorRect.new()
var _frames := 0
var _last_frame := 0
var _gaps: Array[int] = []
var _elapsed := 0.0


## A picture that waits to be shown.
class Slot:
	var viewport := SubViewport.new()
	var rect := ColorRect.new()
	var ms := 0 # When it came.
	var place := Rect2()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_material.shader = preload("res://camera/camera.gdshader")
	for i in SLOTS:
		var slot := Slot.new()
		slot.viewport.disable_3d = true
		slot.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		slot.rect.material = _material
		slot.viewport.add_child(slot.rect)
		add_child(slot.viewport)
		_slots.append(slot)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.mouse_filter = MOUSE_FILTER_IGNORE
	_preview.hide()
	add_child(_preview)
	# A small copy of the newest picture, drawn on request and read back for tracking.
	_small.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_small.disable_3d = true
	_small_rect.material = _material.duplicate()
	_small_rect.material.set_shader_parameter("shrink", true)
	_small.add_child(_small_rect)
	add_child(_small)


## Where the camera image is, in this control's coordinates.
func image_rect() -> Rect2:
	return _preview.get_rect()


func has_picture() -> bool:
	return _preview.visible and image_rect().has_area()


## When the picture on screen came, in the time of Time.get_ticks_msec().
func shown_ms() -> int:
	return _slots[_shown].ms if _shown >= 0 else 0


## Returns the newest image, which is not on screen yet: upright, and mirrored if the preview
## is. Its "ms" metadata tells when it came.
func capture() -> Image:
	var full := _slots[_newest].place.size
	_small.size = Vector2i(full * SMALL_SIDE / maxf(full.x, full.y))
	_small_rect.size = _small.size
	_small.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var ms := _last_frame
	var image: Image = await ImageReader.read(_small)
	if image:
		image.set_meta("ms", ms)
	return image


## Switches to a camera without blocking. `FEED_BACK` picks the rear camera.
func start(position_wanted := CameraFeed.FEED_FRONT) -> void:
	_position = position_wanted
	if not Permissions.has("CAMERA"):
		status_changed.emit("Waiting for camera permission...")
	if not await Permissions.ask(get_tree(), "CAMERA"):
		status_changed.emit("Camera permission denied. Allow it in Settings > Apps > Luminate.")
		return
	CameraServer.monitoring_feeds = true
	for f in CameraServer.feeds():
		if f.get_position() == position_wanted:
			if _pick_format(f.formats) < 0:
				status_changed.emit("Camera offers no YUV format.")
				return
			_wanted = f
			status_changed.emit("")
			_switch()
			return
	status_changed.emit("No matching camera found.")


## Moves from the open camera to the wanted one. Android takes about half a
## second for this, so it runs on a thread. The last picture stays until the new
## camera sends one.
func _switch() -> void:
	if _worker or _paused or (_wanted == _open and wide == _open_wide and not _reopen):
		return
	_reopen = false
	_silent = 0.0
	_slow_seconds = 0
	var old := _open
	_open = _wanted
	_open_wide = wide
	if old:
		old.frame_changed.disconnect(_on_frame)
	_open.frame_changed.connect(_on_frame)
	_worker = Thread.new()
	_worker.start(_swap.bind(old, _open, _pick_format(_open.formats)))


## Runs on the thread. Returns whether the new camera opened.
static func _swap(old: CameraFeed, new: CameraFeed, format: int) -> bool:
	if old:
		old.feed_is_active = false
	if not new.feed_is_active: # An open camera refuses a new format.
		new.set_format(format, {})
	new.feed_is_active = true
	return new.feed_is_active


## Waits for the switch, if one is running, and starts the next if needed.
func _finish_switch() -> void:
	if _worker == null:
		return
	var ok: bool = _worker.wait_to_finish()
	_worker = null
	_silent = 0.0 # Opening can be slow. Count from here to the first picture.
	if not ok:
		_open.frame_changed.disconnect(_on_frame)
		var gave_up := _wanted == _open
		_open = null
		feed = null
		_preview.hide()
		_shown = _newest # Those that wait are not shown any more.
		if gave_up: # _process tries again after a while.
			if not _failed:
				status_changed.emit("Could not open the camera. Trying again...")
			_failed = true
			return
	_switch()


func _notification(what: int) -> void:
	if not OS.has_feature("mobile"):
		return
	# Godot itself closes the camera when the app is left and reopens it on
	# return. These events come just before the one and just after the other, and
	# a switch must not run in between.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pause()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_resume()


func _pause() -> void:
	_paused = true
	if _worker_ends():
		_finish_switch() # If not, _process does that whenever it ends.


func _resume() -> void:
	_paused = false
	_silent = 0.0
	if _wanted:
		_switch()
	elif Permissions.has("CAMERA"): # It was refused before, and then allowed in Settings.
		start(_position)


func _exit_tree() -> void:
	if _worker and _worker_ends():
		_worker.wait_to_finish()
	elif _worker:
		_stuck.append(_worker) # A running thread must not be freed.
	_worker = null


## Waits a moment for the switch. Android can leave it waiting for ever, for example
## when its camera service has restarted, and the app must not freeze with it.
func _worker_ends() -> bool:
	var until := Time.get_ticks_msec() + PATIENCE_MS
	while _worker and _worker.is_alive():
		if Time.get_ticks_msec() > until:
			return false
		OS.delay_msec(5)
	return true


## Takes the pictures from a camera from now on.
func show_feed(f: CameraFeed) -> void:
	feed = f
	_set_parameter("mirror", f.get_position() == CameraFeed.FEED_FRONT)
	for plane in [["y_tex", CameraServer.FEED_Y_IMAGE], ["cbcr_tex", CameraServer.FEED_CBCR_IMAGE]]:
		var tex := CameraTexture.new()
		tex.camera_feed_id = f.get_id()
		tex.which_feed = plane[1]
		_set_parameter(plane[0], tex)


## For the pictures and for the small copy.
func _set_parameter(parameter: String, value: Variant) -> void:
	for material: ShaderMaterial in [_material, _small_rect.material]:
		material.set_shader_parameter(parameter, value)


## Takes the app's speed, once a second, and asks for smaller pictures if it stays low.
func judge(app_fps: float) -> void:
	if light or hold or _paused or _worker or not has_picture() or app_fps >= SLOW:
		_slow_seconds = 0
		return
	_slow_seconds += 1
	if _slow_seconds >= SLOW_SECONDS:
		print("The app is slow, so the camera gets a smaller picture.")
		light = true
		_reopen = true
		_switch()


## The format closest to the wanted size, of the wanted shape if there is one.
func _pick_format(formats: Array) -> int:
	var target := (LIGHT_WIDE if wide else LIGHT_TALL) if light else (WIDE if wide else TALL)
	var best := -1
	var best_diff := INF
	for i in formats.size():
		if formats[i].format != "YUV_420_888":
			continue
		var diff := absf(formats[i].width * formats[i].height - target.x * target.y)
		if absf(float(formats[i].width) / formats[i].height - float(target.x) / target.y) > 0.02:
			diff += 1e9
		if diff < best_diff:
			best = i
			best_diff = diff
	return best


func _on_frame() -> void:
	_silent = 0.0
	if _failed:
		_failed = false
		status_changed.emit("")
	if feed != _open:
		show_feed(_open)
	_frames += 1
	_gaps.append(Time.get_ticks_msec() - _last_frame)
	_last_frame = Time.get_ticks_msec()
	var tex: CameraTexture = _material.get_shader_parameter("y_tex")
	var image := Vector2(tex.get_width(), tex.get_height())
	if image.x <= 0 or image.y <= 0:
		return
	image_size = image
	var angle := feed.feed_transform.get_rotation()
	_set_parameter("angle", angle)
	if absf(sin(angle)) > 0.5:
		image = Vector2(image.y, image.x)
	image *= minf(size.x / image.x, size.y / image.y)
	var free := size - image
	_keep(Rect2(Vector2(free.x / 2.0, clampf(free.y - bottom_space, 0.0, free.y / 2.0)).round(), image))
	frame_taken.emit()


## Draws the camera's image into the next slot, where it waits until it is shown.
func _keep(place: Rect2) -> void:
	var next := (_newest + 1) % SLOTS
	if next == _shown: # Far more pictures than usual came at once.
		return
	var slot := _slots[next]
	slot.ms = _last_frame
	slot.place = place
	slot.viewport.size = Vector2i(place.size.ceil())
	slot.rect.size = slot.viewport.size
	slot.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_newest = next
	if not _preview.visible: # The first does not wait.
		_show(next)


## Shows the newest picture that has waited long enough.
func _show_due() -> void:
	var due := _shown
	while due != _newest and _slots[(due + 1) % SLOTS].ms <= Time.get_ticks_msec() - HOLD_MS:
		due = (due + 1) % SLOTS
	if due != _shown:
		_show(due)


func _show(index: int) -> void:
	_shown = index
	_preview.texture = _slots[index].viewport.get_texture()
	_preview.position = _slots[index].place.position
	_preview.size = _slots[index].place.size
	_preview.show()
	frame_shown.emit()


func _process(delta: float) -> void:
	if _worker and not _worker.is_alive():
		_finish_switch()
	_show_due()
	_silent += minf(delta, 0.25) # The first frame after a pause can be very long.
	if _worker and _silent > STUCK and not _failed and not _paused:
		_failed = true
		status_changed.emit("The camera does not answer. If this stays, close Luminate and open it again.")
	if _silent > STALL and _wanted and _worker == null and not _paused:
		_reopen = true
		_switch()
	_elapsed += delta
	if _elapsed >= 1.0:
		fps = _frames / _elapsed
		_gaps.sort()
		gaps = Vector3i(_gaps[0], _gaps[_gaps.size() / 2], _gaps[-1]) if _gaps else Vector3i.ZERO
		_gaps.clear()
		_frames = 0
		_elapsed = 0.0
