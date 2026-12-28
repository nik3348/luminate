extends "res://test/ui_test.gd"
## A camera that falls silent, does not open, is slow or gets stuck:
##   godot --path app res://test/camera_test.tscn


func _ready() -> void:
	_set_up()
	var y := Image.create(64, 36, false, Image.FORMAT_R8)
	var cbcr := Image.create(32, 18, false, Image.FORMAT_RG8)
	var main := await _launch()
	await _sizes(main, y, cbcr)
	await _small_copy(main)
	await _held_back(main, cbcr)
	await _silence(main, y, cbcr)
	await _allowed_later(main, y, cbcr)
	main.camera_view.feed.feed_is_active = false
	main.free()
	finish()


## A phone that cannot keep up gets a smaller picture, but never during a recording.
func _sizes(main: Control, y: Image, cbcr: Image) -> void:
	await _show(main, y, cbcr)
	var view: CameraView = main.camera_view
	var feed: FakeFeed = view.feed
	check("films in the video's own size, %s" % feed.chosen, feed.chosen == "1920x1080")
	for i in 30:
		view.judge(55.0)
		view.judge(30.0 if i % 5 else 50.0)
	check("short hiccups change nothing", not view.light and view._worker == null)
	view.hold = true
	for i in 30:
		view.judge(25.0)
	check("nothing changes during a recording", not view.light and view._worker == null)
	view.hold = false
	view.judge(25.0)
	check("nor right after it", not view.light)
	for i in 10:
		view.judge(25.0)
	await _show(main, y, cbcr)
	check("a slow phone gets a smaller picture, %s" % feed.chosen, feed.chosen == "1280x720" and feed.feed_is_active)
	var opened := feed.opened
	for i in 30:
		view.judge(20.0)
	check("and only once", feed.opened == opened and view._worker == null)
	view.wide = true
	view.start()
	await _frames(3)
	await _show(main, y, cbcr)
	check("also in Wide, %s" % feed.chosen, feed.chosen == "1280x960")
	view.wide = false
	view.start()
	await _frames(3)
	await _show(main, y, cbcr)


## Tracking gets a third of the size. Skipping pixels for that would give it noise.
func _small_copy(main: Control) -> void:
	var y := Image.create(1920, 1080, false, Image.FORMAT_R8)
	for line in 1080:
		if line % 3 == 0:
			y.fill_rect(Rect2i(0, line, 1920, 1), Color(0.9, 0, 0))
	var cbcr := Image.create(960, 540, false, Image.FORMAT_RG8)
	cbcr.fill(Color(0.5, 0.5, 0))
	await _show(main, y, cbcr)
	var small: Image = await main.camera_view.capture()
	var darkest := 1.0
	var brightest := 0.0
	for i in range(20, small.get_width() - 20):
		var value := small.get_pixel(i, small.get_height() / 2).r
		darkest = minf(darkest, value)
		brightest = maxf(brightest, value)
	check("fine stripes become an even 0.3, %s from %.2f to %.2f" % [small.get_size(), darkest, brightest], darkest > 0.22 and brightest < 0.38)


## A picture goes to tracking at once, and on screen only later.
func _held_back(main: Control, cbcr: Image) -> void:
	var view: CameraView = main.camera_view
	var grey := func(value: float) -> Image:
		var image := Image.create(64, 36, false, Image.FORMAT_R8)
		image.fill(Color(value, 0, 0))
		return image
	cbcr = cbcr.duplicate()
	cbcr.fill(Color(0.5, 0.5, 0))
	view._open.set_ycbcr_images(grey.call(0.2), cbcr)
	await _wait(0.5)
	var taken := []
	var note := func() -> void: taken.append(Time.get_ticks_msec())
	view.frame_taken.connect(note)
	view._open.set_ycbcr_images(grey.call(0.8), cbcr)
	await _until(func() -> bool: return not taken.is_empty())
	view.frame_taken.disconnect(note)
	var small: Image = await view.capture()
	check("tracking gets the new picture, of the right time", small.get_pixel(5, 5).r > 0.7 and absi(small.get_meta("ms") - taken[0]) < 20)
	check("while the old one is on screen", view._preview.texture.get_image().get_pixel(5, 5).r < 0.3)
	var shown := [] # When, and how long the drawing before it took, which it may have to wait for.
	view.frame_shown.connect(func() -> void: shown.append([Time.get_ticks_msec(), get_process_delta_time() * 1000.0]), CONNECT_ONE_SHOT)
	await _until(func() -> bool: return not shown.is_empty())
	var waited: int = shown[0][0] - taken[0]
	check("the new one follows after %d ms, at %.0f ms a drawing" % [waited, shown[0][1]], view.shown_ms() == small.get_meta("ms")
			and waited >= CameraView.HOLD_MS and waited < CameraView.HOLD_MS + shown[0][1] + 30 and view._preview.texture.get_image().get_pixel(5, 5).r > 0.7)
	for i in 40: # More at once than there is room for.
		view._on_frame()
	await _wait(0.4)
	view._open.set_ycbcr_images(grey.call(0.5), cbcr)
	await _wait(0.4)
	check("too many pictures at once do no harm", absf(view._preview.texture.get_image().get_pixel(5, 5).r - 0.5) < 0.05)


## A camera can stop sending pictures, for example when Android restarts it.
func _silence(main: Control, y: Image, cbcr: Image) -> void:
	await _show(main, y, cbcr)
	var feed: FakeFeed = main.camera_view.feed
	var opened := feed.opened
	await _wait(2.5)
	check("a short silence is ignored", feed.opened == opened)
	await _wait(1.0)
	check("a silent camera is opened again, and its last picture stays", feed.opened == opened + 1 and main.camera_view._preview.visible)
	while main.camera_view._worker:
		await _frames(1)
	for i in 20:
		main.camera_view._open.set_ycbcr_images(y, cbcr)
		await _wait(0.2)
	check("a working camera is left alone", feed.opened == opened + 1 and feed.feed_is_active)
	feed.broken = true
	await _wait(3.6)
	main._notify("Something else")
	await _wait(4.2)
	check("a camera that does not open is explained: %s" % main.status.text, main.status.text.contains("Could not open"))
	feed.broken = false
	await _wait(3.6)
	await _show(main, y, cbcr)
	feed.delay_ms = 3300
	feed.feed_is_active = false
	opened = feed.opened
	await _wait(3.2)
	while main.camera_view._worker:
		await _frames(1)
	await _wait(0.5)
	check("a slow camera is given time for its first picture", main.camera_view._worker == null)
	main.camera_view._reopen = true
	main.camera_view._switch()
	var began := Time.get_ticks_msec()
	main.camera_view._pause()
	var took := Time.get_ticks_msec() - began
	check("a camera that is stuck does not freeze the app on leaving, %d ms" % took, took < 2500)
	main.camera_view._resume()
	while main.camera_view._worker:
		await _frames(1)
	feed.delay_ms = 0
	await _show(main, y, cbcr)
	check("and tried again until it works", main.camera_view.feed == feed and feed.feed_is_active and main.status.text == "" and main.camera_view._preview.visible)


## Refusing the camera leaves no wanted one. It may be allowed in Settings later.
func _allowed_later(main: Control, y: Image, cbcr: Image) -> void:
	var view: CameraView = main.camera_view
	view.start(CameraFeed.FEED_BACK)
	var back := view._wanted
	view._wanted = null
	view._resume()
	check("a camera that is allowed later opens, the chosen one", back.get_name() == "back" and view._wanted == back)
	await _show(main, y, cbcr)
