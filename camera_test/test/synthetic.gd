extends Node
## Desktop check. Feeds main.tscn a sideways YCbCr image, as a phone sensor
## does, and saves a screenshot. Usage:
##   godot --path camera_test res://test/synthetic.tscn -- /absolute/out.png

class FakeFeed extends CameraFeed:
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
	main.chosen = "%d x %d" % [w, h]
	main.show_feed(fake)
	fake.feed_is_active = true
	for n in 90:
		fake.set_ycbcr_images(y, cbcr)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
