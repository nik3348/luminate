extends "res://test/ui_test.gd"
## A camera that falls silent, does not open, is slow or gets stuck:
##   godot --path app res://test/camera_test.tscn


func _ready() -> void:
	_set_up()
	var y := Image.create(64, 36, false, Image.FORMAT_R8)
	var cbcr := Image.create(32, 18, false, Image.FORMAT_RG8)
	var main := await _launch()
	await _silence(main, y, cbcr)
	main.camera_view.feed.feed_is_active = false
	main.free()
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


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
