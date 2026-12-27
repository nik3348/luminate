extends Node
## Whether the character takes on the room's light. Writes a picture of a photo in four
## kinds of light, with the character in front of it:
##   godot --path app res://test/light_test.tscn -- /absolute/out.png /absolute/photo.png

const LIGHTS := {"day": Color.WHITE, "dim": Color(0.35, 0.35, 0.35), "warm": Color(1.0, 0.78, 0.55), "cold": Color(0.6, 0.75, 1.0)}

var failures := 0


func check(what: String, ok: bool) -> void:
	print("ok   " if ok else "BAD  ", what)
	failures += int(not ok)


func _ready() -> void:
	_measures()
	await _character()
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


## A room with a wall of one colour, a dark floor, and a person in the middle.
func _room(wall: Color, person := Color(0.6, 0.45, 0.38)) -> Image:
	var image := Image.create(360, 640, false, Image.FORMAT_RGBA8)
	image.fill(wall)
	image.fill_rect(Rect2i(0, 520, 360, 120), wall.darkened(0.7))
	image.fill_rect(Rect2i(100, 200, 160, 440), person)
	return image


func _measures() -> void:
	var bright := RoomLight.measure(_room(Color(0.75, 0.75, 0.75)))
	check("a well-lit white room changes hardly anything, %s" % bright, minf(bright.r, minf(bright.g, bright.b)) > 0.93)
	var dim := RoomLight.measure(_room(Color(0.25, 0.25, 0.25), Color(0.2, 0.15, 0.13)))
	check("a dim room darkens, %s" % dim, dim.get_luminance() > 0.4 and dim.get_luminance() < 0.65)
	var warm := RoomLight.measure(_room(Color(0.75, 0.62, 0.45)))
	check("warm light warms, %s" % warm, warm.r > warm.b + 0.12)
	var cold := RoomLight.measure(_room(Color(0.5, 0.6, 0.75)))
	check("cold light cools, %s" % cold, cold.b > cold.r + 0.08)
	var red := RoomLight.measure(_room(Color(0.8, 0.1, 0.1)))
	check("a red wall does not dye the character, %s" % red, red.r - red.b < 0.25)
	var pale := RoomLight.measure(_room(Color(0.7, 0.7, 0.7), Color(0.9, 0.75, 0.68)))
	var dark := RoomLight.measure(_room(Color(0.7, 0.7, 0.7), Color(0.28, 0.18, 0.13)))
	check("skin hardly matters, %s and %s" % [pale, dark], absf(pale.get_luminance() - dark.get_luminance()) < 0.06)
	var night := _room(Color(0.08, 0.08, 0.08), Color(0.1, 0.07, 0.06))
	night.fill_rect(Rect2i(0, 0, 60, 60), Color.WHITE)
	var lamp := RoomLight.measure(night)
	check("a lamp does not light up a dark room, %s" % lamp, lamp.get_luminance() < 0.55)
	for plain in [Color.BLACK, Color.WHITE]:
		var image := Image.create(360, 640, false, Image.FORMAT_RGBA8)
		image.fill(plain)
		var got := RoomLight.measure(image)
		check("a plain picture is no problem, %s" % got, got.get_luminance() >= RoomLight.DARKEST * 0.8 and got.r <= 1.0)
	var began := Time.get_ticks_usec()
	for i in 20:
		RoomLight.measure(night)
	print("measuring takes %.2f ms" % ((Time.get_ticks_usec() - began) / 20000.0))


func _character() -> void:
	var args := OS.get_cmdline_user_args()
	var size := Vector2i(270, 480)
	var stage := SubViewport.new()
	stage.size = size
	stage.disable_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	var behind := TextureRect.new()
	stage.add_child(behind)
	var view := AvatarView.new()
	stage.add_child(view)
	view.show_model(load(CharacterStore.SAMPLE).instantiate())
	view._goal_span = 150.0
	var photo := Image.load_from_file(args[1])
	photo.convert(Image.FORMAT_RGB8)
	photo.resize(size.x, size.y)
	var sheet := Image.create(size.x * LIGHTS.size(), size.y, false, Image.FORMAT_RGBA8)
	var seen := {}
	for light: String in LIGHTS:
		var image: Image = photo.duplicate()
		for y in size.y:
			for x in size.x:
				image.set_pixel(x, y, image.get_pixel(x, y) * LIGHTS[light])
		behind.texture = ImageTexture.create_from_image(image)
		view.light = RoomLight.measure(image)
		var before := view.modulate
		await get_tree().process_frame
		await get_tree().process_frame
		if light == "dim":
			check("the light changes gradually", absf(view.modulate.r - before.r) < 0.1)
		for i in 200:
			view._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var shown := stage.get_texture().get_image()
		shown.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(shown, Rect2i(Vector2i.ZERO, size), Vector2i(size.x * seen.size(), 0))
		var alone := view._viewport.get_texture().get_image()
		var sum := Vector3.ZERO
		var count := 0
		for y in range(0, size.y, 3):
			for x in range(0, size.x, 3):
				if alone.get_pixel(x, y).a > 0.99:
					var pixel := shown.get_pixel(x, y)
					sum += Vector3(pixel.r, pixel.g, pixel.b)
					count += 1
		seen[light] = sum / maxf(count, 1.0)
		print("%s: light %s, character %.2v of %d pixels" % [light, view.light, seen[light], count])
	check("the character is darker in dim light", seen.dim.length() < seen.day.length() * 0.8)
	check("and redder in warm light than in cold", seen.warm.x / seen.warm.z > seen.cold.x / seen.cold.z * 1.15)
	view.light = Color.WHITE
	for i in 300:
		view._process(1.0 / 60.0)
	check("and as before without it", view.modulate.get_luminance() > 0.999)
	sheet.save_png(args[0])
