extends Node
## Desktop check. Feeds main.tscn a sideways YCbCr image, as a phone sensor
## does, and saves a screenshot. Usage:
##   godot --path app res://test/synthetic.tscn -- /absolute/out.png [photo] [score=value ...]
## With a photo, tracking runs on it. Scores such as jawOpen=1 pose the face.

class FakeFeed extends CameraFeed:
	func _get_formats() -> Array:
		return [{"width": 1280, "height": 720, "format": "YUV_420_888"}]
	func _set_format(_index: int, _parameters: Dictionary) -> bool:
		return true
	func _activate_feed() -> bool:
		return true
	func _deactivate_feed() -> void:
		pass


func _ready() -> void:
	var main: Control = load("res://main.tscn").instantiate()
	add_child(main)
	# Upright scene: red top-left, green top-right, blue bottom-left, white bottom-right.
	var upright := Image.create(480, 640, false, Image.FORMAT_RGB8)
	upright.fill_rect(Rect2i(0, 0, 240, 320), Color.RED)
	upright.fill_rect(Rect2i(240, 0, 240, 320), Color.GREEN)
	upright.fill_rect(Rect2i(0, 320, 240, 320), Color.BLUE)
	upright.fill_rect(Rect2i(240, 320, 240, 320), Color.WHITE)
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		var photo := Image.load_from_file(args[1])
		photo.convert(Image.FORMAT_RGB8)
		if photo.get_height() > photo.get_width() * 1.5: # As on the phone.
			upright = Image.create(360, 640, false, Image.FORMAT_RGB8)
		var area := Vector2(upright.get_size())
		var scale := maxf(area.x / photo.get_width(), area.y / photo.get_height())
		photo.resize(ceili(photo.get_width() * scale), ceili(photo.get_height() * scale))
		upright.blit_rect(photo, Rect2i(Vector2i((photo.get_width() - int(area.x)) / 2, 0), area), Vector2i.ZERO)
	# Rotating the sensor image 270° clockwise must restore it.
	upright.rotate_90(CLOCKWISE)
	var w := upright.get_width()
	var h := upright.get_height()
	var y := Image.create(w, h, false, Image.FORMAT_R8)
	var cbcr := Image.create(w / 2, h / 2, false, Image.FORMAT_RG8)
	for j in h:
		for i in w:
			var c := upright.get_pixel(i, j)
			y.set_pixel(i, j, Color(0.299 * c.r + 0.587 * c.g + 0.114 * c.b, 0, 0))
			if i % 2 == 0 and j % 2 == 0:
				cbcr.set_pixel(i / 2, j / 2, Color(
						0.5 - 0.168736 * c.r - 0.331264 * c.g + 0.5 * c.b,
						0.5 + 0.5 * c.r - 0.418688 * c.g - 0.081312 * c.b, 0))
	CameraServer.monitoring_feeds = true
	var fake := FakeFeed.new()
	fake.set_name("synthetic | FRONT")
	fake.set_position(CameraFeed.FEED_FRONT)
	CameraServer.add_feed(fake)
	fake.feed_transform = Transform2D(deg_to_rad(270), Vector2.ZERO)
	main.camera_view.start()
	var scores := {}
	for i in range(2, args.size()):
		scores[args[i].get_slice("=", 0)] = args[i].get_slice("=", 1).to_float()
	for n in 90:
		fake.set_ycbcr_images(y, cbcr)
		await get_tree().process_frame
		if scores:
			main.avatar_view._scores = scores
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
