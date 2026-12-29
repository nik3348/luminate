extends "res://test/base_test.gd"
## Draws what tracking finds on photos of people, and checks when each result is shown:
##   ./test.sh overlay_test /absolute/out.png /absolute/photo.jpg [more photos]
## Each photo gives its own picture, out_0.png and so on.

var overlay := TrackingOverlay.new()
var picture := TextureRect.new()


func _ready() -> void:
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(picture)
	add_child(overlay)
	_timing()
	var args := OS.get_cmdline_user_args()
	for i in range(1, args.size()):
		await _photo(args[i], args[0].replace(".png", "_%d.png" % (i - 1)))
	finish()


func _timing() -> void:
	var older := FaceTracker.Face.new()
	var newer := FaceTracker.Face.new()
	overlay.add("face", 1000, older)
	overlay.add("face", 1100, newer)
	for step in [[900, null, "nothing before its picture is shown"], [1050, older, "then the result of that picture"],
			[1100, newer, "then the next"], [1101 + TrackingOverlay.STALE_MS, null, "and nothing once it is old"]]:
		overlay.shown_ms = step[0]
		check(step[2], overlay.current("face") == step[1])
	overlay.add("face", 2000, null)
	overlay.shown_ms = 2000
	check("a lost face goes at once", overlay.current("face") == null)
	overlay.hide()
	overlay.add("face", 2100, newer)
	overlay.show()
	overlay.shown_ms = 2100
	check("nothing is kept while it is off", overlay.current("face") == null)


func _photo(path: String, out: String) -> void:
	var image := Image.load_from_file(path)
	image.convert(Image.FORMAT_RGB8)
	var trackers := {"body": BodyTracker.new(), "face": FaceTracker.new(), "hands": HandTracker.new()}
	var found := {}
	for kind: String in trackers:
		var tracker: ImageWorker = trackers[kind]
		tracker.keep_points = true
		add_child(tracker)
		for i in 5: # Tracking settles over a few images.
			if kind == "face":
				tracker.aim(found.body)
			tracker.submit(image.duplicate(), Time.get_ticks_msec())
			found[kind] = await tracker.tracked
		overlay.add(kind, 3000, found[kind])
	check("%s has a face, a body and hands" % path.get_file(), found.face != null and found.body != null and not found.hands.is_empty())
	if found.face and found.body and found.hands:
		var aspect := float(image.get_height()) / image.get_width()
		var points: PackedVector2Array = found.face.points
		check("all landmarks arrive, %d %d %d" % [points.size(), found.body.points.size(), found.hands[0].points.size()],
				points.size() == 478 and found.body.points.size() == 33 and found.hands[0].points.size() == 21)
		check("the face is where the tracker says, searched in %s" % trackers.face._region,
				((points[33] + points[263]) / 2.0).distance_to(found.face.eyes) < 0.001)
		check("so is the hand", (found.hands[0].points[0] * Vector2(1, aspect)).distance_to(found.hands[0].wrist) < 0.001)
	var room := get_viewport().get_visible_rect().size
	overlay.area = Rect2(Vector2.ZERO, Vector2(image.get_size()) * minf(room.x / image.get_width(), room.y / image.get_height()))
	overlay.shown_ms = 3000
	picture.texture = ImageTexture.create_from_image(image)
	picture.size = overlay.area.size
	await _frames(2)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	for tracker: Node in trackers.values():
		tracker.queue_free() # One of them is still sending its signal.
