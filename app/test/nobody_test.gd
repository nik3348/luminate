extends "res://test/base_test.gd"
## The character leaves when nobody is in the picture, and comes back with someone:
##   godot --path app res://test/nobody_test.tscn -- /photos /absolute/picture_without_people.jpg

const STEP := 1.0 / 60.0
var view := AvatarView.new()
var area: Rect2


func _ready() -> void:
	add_child(view)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(300, 400)
	area = Rect2(Vector2.ZERO, view.size)
	view.show_model(load(CharacterStore.SAMPLE).instantiate())
	_leaves()
	_returns()
	_chosen()
	await _drawn()
	await _photos()
	finish()


func _face(x: float, ms := 0) -> FaceTracker.Face:
	var face := FaceTracker.Face.new()
	face.ms = ms
	face.eyes = Vector2(x, 0.4)
	face.distance = 50.0
	face.rotation = Quaternion.IDENTITY
	face.shapes = {"jawOpen": 0.0}
	return face


func _body(seen: float) -> BodyTracker.Body:
	var body := BodyTracker.Body.new()
	for side in ["left", "right"]:
		var arm := BodyTracker.Arm.new()
		arm.upper = Vector3.DOWN
		arm.lower = Vector3.DOWN
		arm.shoulder_seen = seen
		body.set(side, arm)
		var leg := BodyTracker.Leg.new()
		leg.directions.assign([Vector3.DOWN, Vector3.DOWN, Vector3.BACK])
		leg.seen.assign([0.0, 0.0, 0.0])
		body.set(side + "_leg", leg)
	body.shoulders = Vector3(0.3, 0, 0)
	body.hips = Vector3(0.2, 0, 0)
	body.spine = Vector3.UP * 0.5
	body.scale = 0.5
	body.metre = 0.5
	body.height = 1.5
	return body


func _run(face: FaceTracker.Face, body: BodyTracker.Body, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		view.follow(face, area)
		view.follow_body(body, area)
		view._process(STEP)


func _shown() -> bool:
	return view.visible and view.self_modulate.a > 0.99


func _leaves() -> void:
	for i in 300:
		view._process(STEP)
	check("stays while tracking has said nothing", _shown())
	_run(_face(0.3), null, 1.0)
	_run(null, _body(1.0), 5.0)
	check("stays with only a body, for a face that is turned away", _shown())
	_run(_face(0.3), null, 5.0)
	check("and with only a face", _shown())
	_run(null, null, 0.8)
	check("stays when both are lost for a moment", _shown())
	_run(null, null, 0.4)
	check("then fades, %.2f" % view.self_modulate.a, view.visible and view.self_modulate.a < 0.95)
	_run(null, null, 0.5)
	check("and is gone", not view.visible)
	_run(null, _body(0.2), 1.0)
	check("a body of which nothing is really seen does not count", not view.visible)


func _returns() -> void:
	view.follow(_face(0.8), area)
	view._process(STEP)
	check("comes back in the new place, %.2f" % view._screen.x, view.visible and absf(view._screen.x - 0.8) < 0.01)
	_run(_face(0.8), null, 0.25)
	check("quickly", _shown())
	_run(null, null, 2.0)
	view.shown_ms = 1000
	view.follow(_face(0.2, 1100), area)
	view._process(STEP)
	check("not before the picture with the user is on screen", not view.visible)
	view.shown_ms = 1100
	view._process(STEP)
	check("but with it, %.2f" % view._screen.x, view.visible and absf(view._screen.x - 0.2) < 0.01)
	view.shown_ms = 0


func _chosen() -> void:
	_run(null, null, 3.0)
	view.show_model(load(CharacterStore.SAMPLE).instantiate())
	_run(null, null, 1.0)
	check("a character that was just chosen shows itself", _shown())
	_run(null, null, 5.0)
	check("and then leaves", not view.visible)


## The light changes `modulate`, which must not bring the character back.
func _drawn() -> void:
	view.light = Color(0.5, 0.5, 0.5)
	_run(_face(0.5), null, 1.0)
	var there := await _pixels()
	_run(null, null, 1.15)
	var fading := await _pixels()
	_run(null, null, 2.0)
	var gone := await _pixels()
	check("drawn %.3f, fading %.3f, gone %.3f" % [there, fading, gone], there > 0.05 and fading < there * 0.9 and fading > there * 0.1 and gone == 0.0)


## How far the view's pixels are from the background on average, without moving on.
func _pixels() -> float:
	view.set_process(false)
	await _frames(3)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var clear := image.get_pixel(int(area.end.x) + 50, 50)
	var total := 0.0
	for y in range(0, int(area.end.y), 4):
		for x in range(0, int(area.end.x), 4):
			var color := image.get_pixel(x, y)
			total += absf(color.r - clear.r) + absf(color.g - clear.g) + absf(color.b - clear.b)
	view.set_process(true)
	return snappedf(total * 16.0 / area.get_area(), 0.001)


## With the real models.
func _photos() -> void:
	var args := OS.get_cmdline_user_args()
	var faces := FaceTracker.new()
	var bodies := BodyTracker.new()
	add_child(faces)
	add_child(bodies)
	view.set_process(false)
	for step in [[args[0].path_join("portrait.jpg"), true], [args[1], false], [args[0].path_join("person.png"), true], [args[1], false]]:
		var photo := Image.load_from_file(step[0])
		photo.convert(Image.FORMAT_RGB8)
		var scale := 640.0 / maxi(photo.get_width(), photo.get_height())
		photo.resize(roundi(photo.get_width() * scale), roundi(photo.get_height() * scale))
		var flips := 0
		for i in 40:
			var was := view.visible
			faces.submit(photo.duplicate(), Time.get_ticks_msec())
			var face: FaceTracker.Face = await faces.tracked
			bodies.submit(photo.duplicate(), Time.get_ticks_msec())
			var body: BodyTracker.Body = await bodies.tracked
			for j in 3:
				view.follow(face, area)
				view.follow_body(body, area)
				view._process(STEP)
			flips += int(view.visible != was)
		check("%s: %s, changed %d times" % [step[0].get_file(), "shown" if view.visible else "hidden", flips], view.visible == step[1] and flips <= 1)
