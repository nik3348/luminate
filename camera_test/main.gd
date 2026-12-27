extends Control
## Front camera check: asks for permission, opens the front camera, and shows a
## mirrored preview with the camera's name, resolution and measured frame rate.

const TARGET_PIXELS := 1280 * 720

var feed: CameraFeed
var preview := ColorRect.new()
var status := Label.new()
var frames := 0
var total_frames := 0
var fps := 0.0
var elapsed := 0.0
var chosen := ""


func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://camera.gdshader")
	preview.material = mat
	preview.hide()
	add_child(preview)
	status.add_theme_font_size_override("font_size", 32)
	status.add_theme_constant_override("outline_size", 10)
	status.add_theme_color_override("font_outline_color", Color.BLACK)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status.offset_left = 32
	status.offset_right = -32
	status.offset_bottom = -64
	add_child(status)

	if OS.get_name() != "Android":
		say("Not running on Android.")
		return
	get_tree().on_request_permissions_result.connect(_on_permission)
	# Returns true only if the permission was granted earlier.
	if OS.request_permission("CAMERA"):
		start_camera()
	else:
		say("Waiting for camera permission...")


func _on_permission(permission: String, granted: bool) -> void:
	if not permission.ends_with("CAMERA") or feed:
		return
	if granted:
		start_camera()
	else:
		say("FAIL: camera permission denied.\nAllow it in Settings > Apps > Lumi Camera Test.")


func start_camera() -> void:
	CameraServer.monitoring_feeds = true
	for f in CameraServer.feeds():
		print("camera: ", f.get_name(), " position=", f.get_position(), " formats=", f.formats.size())
		if feed == null and f.get_position() == CameraFeed.FEED_FRONT:
			feed = f
	if feed == null:
		say("FAIL: no front camera among %d camera(s)." % CameraServer.get_feed_count())
		return
	var index := pick_format(feed.formats)
	if index < 0:
		say("FAIL: front camera offers no YUV format.")
		return
	chosen = "%d x %d" % [feed.formats[index].width, feed.formats[index].height]
	feed.set_format(index, {})
	show_feed(feed)
	feed.feed_is_active = true
	if not feed.feed_is_active:
		say("FAIL: could not open %s at %s." % [feed.get_name(), chosen])
		return
	say("Camera opened, waiting for the first frame...")


func pick_format(formats: Array) -> int:
	var best := -1
	var best_diff := INF
	for i in formats.size():
		if formats[i].format != "YUV_420_888":
			continue
		var diff := absf(formats[i].width * formats[i].height - TARGET_PIXELS)
		if diff < best_diff:
			best = i
			best_diff = diff
	return best


func show_feed(f: CameraFeed) -> void:
	feed = f
	for plane in [["y_tex", CameraServer.FEED_Y_IMAGE], ["cbcr_tex", CameraServer.FEED_CBCR_IMAGE]]:
		var tex := CameraTexture.new()
		tex.camera_feed_id = f.get_id()
		tex.which_feed = plane[1]
		preview.material.set_shader_parameter(plane[0], tex)
	f.frame_changed.connect(_on_frame)


func _on_frame() -> void:
	frames += 1
	total_frames += 1
	layout()


func layout() -> void:
	var tex: CameraTexture = preview.material.get_shader_parameter("y_tex")
	var image := Vector2(tex.get_width(), tex.get_height())
	if image.x <= 0 or image.y <= 0:
		return
	var angle := feed.feed_transform.get_rotation()
	preview.material.set_shader_parameter("angle", angle)
	if absf(sin(angle)) > 0.5:
		image = Vector2(image.y, image.x)
	preview.size = image * minf(size.x / image.x, size.y / image.y)
	preview.position = (size - preview.size) / 2.0
	preview.show()


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < 1.0:
		return
	fps = frames / elapsed
	frames = 0
	elapsed = 0.0
	if total_frames > 0:
		var state := "OK" if fps > 0.0 else "STALLED"
		say("%s: %s\n%s, %.0f camera fps, rotation %d°" % [state, feed.get_name(), chosen, fps,
				roundi(rad_to_deg(feed.feed_transform.get_rotation()))])


func say(text: String) -> void:
	if text != status.text:
		print(text)
	status.text = text
