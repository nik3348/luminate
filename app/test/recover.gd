extends Node
## Checks that tracking survives losing the face and finds it again:
##   godot --headless --path app res://test/recover.tscn -- /absolute/photo.jpg

func _ready() -> void:
	var tracker := FaceTracker.new()
	add_child(tracker)
	var photo := Image.load_from_file(OS.get_cmdline_user_args()[0])
	photo.convert(Image.FORMAT_RGB8)
	photo.resize(512, 640)
	var blank := Image.create(512, 640, false, Image.FORMAT_RGB8)
	var ok := true
	for step in [[photo, true], [blank, false], [photo, true], [blank, false], [photo, true]]:
		var found := 0
		for i in 40:
			tracker.submit(step[0].duplicate(), Time.get_ticks_msec())
			var face: FaceTracker.Face = await tracker.tracked
			found += int(face != null)
		print("expected face: ", step[1], ", found in ", found, " of 40")
		ok = ok and (found >= 35 if step[1] else found <= 5)
	print("PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
