extends "res://test/base_test.gd"
## Eyebrows, wide eyes and a frown:
##   godot --path app res://test/faces_test.tscn -- /absolute/out.png [a.vrm ...]

const STEP := 1.0 / 60.0
## browInnerUp, browOuterUp and browDown as MediaPipe gave them on photos of different
## people: at rest, and with their eyebrows moved up and down in the picture.
const PEOPLE := {
	"folded_18": [[0.12, 0.06, 0.02], [0.70, 0.52, 0.02], [0.00, 0.05, 0.25]],
	"back_08": [[0.01, 0.01, 0.28], [0.33, 0.06, 0.02], [0.01, 0.01, 0.78]],
	"back_10": [[0.01, 0.00, 0.30], [0.27, 0.00, 0.02], [0.01, 0.00, 0.78]],
	"folded_20": [[0.00, 0.01, 0.46], [0.00, 0.11, 0.05], [0.00, 0.01, 0.85]],
	"folded_22": [[0.00, 0.00, 0.55], [0.00, 0.00, 0.08], [0.00, 0.00, 0.85]],
	"portrait": [[0.00, 0.00, 0.78], [0.00, 0.00, 0.42], [0.00, 0.00, 0.90]],
}
const FACES := {
	"rest": {}, "rest 2": {}, "rest 3": {}, "rest 4": {}, "brows up": {"browInnerUp": 0.8, "browOuterUpLeft": 0.6, "browOuterUpRight": 0.6},
	"brows down": {"browDownLeft": 0.8, "browDownRight": 0.8}, "wide eyes": {"eyeWideLeft": 0.8, "eyeWideRight": 0.8},
	"frown": {"mouthFrownLeft": 0.4, "mouthFrownRight": 0.4}, "teeth": {"mouthLowerDownLeft": 0.8, "mouthLowerDownRight": 0.8},
	"surprise": {"browInnerUp": 0.9, "browOuterUpLeft": 0.7, "browOuterUpRight": 0.7, "eyeWideLeft": 0.6, "eyeWideRight": 0.6, "jawOpen": 0.4},
	"angry": {"browDownLeft": 0.8, "browDownRight": 0.8, "mouthFrownLeft": 0.4, "mouthFrownRight": 0.4},
}
## Which of them each character can show.
const CAN := {
	"godette.vrm": ["brows down", "teeth", "surprise", "angry"],
	"alicia.vrm": ["brows up", "brows down", "wide eyes", "frown", "teeth", "surprise", "angry"],
	"seed.vrm": ["brows up", "brows down", "wide eyes", "frown", "teeth", "surprise", "angry"],
}


func _ready() -> void:
	_people()
	_rest()
	_weights()
	_sides()
	await _characters()
	finish()


func _brows(up_inner: float, up_outer: float, down: float, smile := 0.0) -> Dictionary:
	return {"browInnerUp": up_inner, "browOuterUpLeft": up_outer, "browOuterUpRight": up_outer, "browDownLeft": down, "browDownRight": down,
			"mouthSmileLeft": smile, "mouthSmileRight": smile}


func _run(brows: Brows, scores: Dictionary, seconds: float, noise := 0.0) -> float:
	var furthest := 0.0
	for i in roundi(seconds / STEP):
		var now := scores.duplicate()
		for key: String in now:
			now[key] = maxf(now[key] + randf_range(-noise, noise), 0.0)
		brows.update(now, 1.0, STEP)
		if absf(brows.lift) > absf(furthest):
			furthest = brows.lift
	return furthest


func _people() -> void:
	for person: String in PEOPLE:
		var faces: Array = PEOPLE[person].map(func(face: Array) -> Dictionary: return _brows(face[0], face[1], face[2]))
		var brows := Brows.new()
		var still := _run(brows, faces[0], 3.0, 0.04)
		_run(brows, faces[1], 0.5)
		var up := brows.lift
		_run(brows, faces[0], 0.7)
		var between := brows.lift
		_run(brows, faces[2], 0.5)
		var down := brows.lift
		_run(brows, faces[0], 0.7)
		check("%s: at rest %.2f, up %.2f, rest %.2f, down %.2f, rest %.2f" % [person, still, up, between, down, brows.lift],
				absf(still) < 0.05 and up > 0.6 and absf(between) < 0.05 and down < -0.2 and absf(brows.lift) < 0.05)


func _rest() -> void:
	var brows := Brows.new()
	_run(brows, _brows(0, 0, 0.3), 3.0)
	_run(brows, _brows(0.5, 0.3, 0.0), 4.0)
	check("raised for 4 s they stay up, %.2f" % brows.lift, brows.lift > 0.8)
	_run(brows, _brows(0, 0, 0.3), 1.0)
	check("and come down to rest, not lower, %.2f" % brows.lift, absf(brows.lift) < 0.1)
	var most := _run(brows, _brows(0, 0, 0.42, 0.9), 3.0)
	check("a smile does not move them, %.2f" % most, absf(most) < 0.05)
	var closed := _brows(0, 0, 0.3)
	closed.merge({"eyeBlinkLeft": 0.9, "eyeBlinkRight": 0.9, "browDownLeft": 0.7, "browDownRight": 0.7}, true)
	check("nor does a blink, %.2f" % _run(brows, closed, 0.3), absf(brows.lift) < 0.1)
	for i in 180:
		brows.update({}, 1.0, STEP)
	most = _run(brows, _brows(0, 0, 0.75), 3.0)
	check("someone else has another rest, %.2f" % most, absf(most) < 0.05)
	for i in 60:
		brows.update(_brows(0.9, 0.9, 0.0), 0.0, STEP)
	check("far away they stay at rest, %.2f" % brows.lift, absf(brows.lift) < 0.01)


func _weights() -> void:
	var model: Node3D = load(CharacterStore.SAMPLE).instantiate()
	var expressions := Expressions.new(model)
	var neutral := expressions.weights_for({"mouthFrownLeft": 0.06, "mouthFrownRight": 0.06, "eyeWideLeft": 0.09, "eyeWideRight": 0.09, "mouthLowerDownLeft": 0.13, "mouthFunnel": 0.09, "mouthPressLeft": 0.46, "eyeSquintLeft": 0.73, "browDownLeft": 0.78})
	check("the most that faces at rest scored shows nothing, %s" % neutral, neutral.values().all(func(weight: float) -> bool: return weight < 0.01))
	var smiling := expressions.weights_for({"mouthSmileLeft": 0.9, "mouthSmileRight": 0.9, "mouthFrownLeft": 0.3, "mouthFrownRight": 0.3}, -1.0)
	check("a smile is not angry", smiling.browsDown < 0.01 and smiling.frown < 0.01 and smiling.happy > 0.9)
	var closed := expressions.weights_for({"eyeWideLeft": 0.8, "eyeWideRight": 0.8, "eyeBlinkLeft": 0.9, "eyeBlinkRight": 0.9})
	check("closed eyes are not wide", closed.wide < 0.01)
	model.free()


## Some characters have one shape for each eyebrow. Both are used, unless there is one for both.
func _sides() -> void:
	for names: Array in [["browDownLeft", "browDownRight", "eyeWideLeft", "eyeWideRight"], ["Brow_Angry_L", "Brow_Angry_R", "Brow_Angry"]]:
		var model := Node3D.new()
		var player := AnimationPlayer.new()
		model.add_child(player)
		var mesh := ArrayMesh.new()
		for name: String in names:
			mesh.add_blend_shape(name)
		var points := []
		points.resize(Mesh.ARRAY_MAX)
		points[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
		var moved := []
		for name: String in names:
			moved.append([PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP]), null, null])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, points, moved)
		var face := MeshInstance3D.new()
		face.mesh = mesh
		model.add_child(face)
		player.owner = model
		face.owner = model
		var found := Expressions.new(model).shapes_of("browsDown").map(func(target: Array) -> String: return names[target[1]])
		check("of %s, %s lower the eyebrows" % [names, found], found == (["Brow_Angry"] if names.has("Brow_Angry") else ["browDownLeft", "browDownRight"]))
		model.free()


func _characters() -> void:
	var args := OS.get_cmdline_user_args()
	var paths := [CharacterStore.SAMPLE] + Array(args.slice(1))
	var size := Vector2i(230, 230)
	var sheet := Image.create(size.x * FACES.size(), size.y * paths.size(), false, Image.FORMAT_RGBA8)
	for row in paths.size():
		var name: String = paths[row].get_file()
		var view := AvatarView.new()
		add_child(view)
		view.set_anchors_preset(Control.PRESET_TOP_LEFT)
		view.size = size
		view.show_model(load(paths[row]).instantiate() if row == 0 else VrmLoader.load_file(paths[row]))
		var plain: Image
		var swaying := {} # Pixels that change at rest too, as the hair settles.
		for column in FACES.size():
			var face := FaceTracker.Face.new()
			face.eyes = Vector2(0.5, 0.45)
			face.distance = 25.0
			face.rotation = Quaternion.IDENTITY
			for part in [{}, FACES[FACES.keys()[column]]]: # From rest, which is learned first.
				face.shapes = {"jawOpen": 0.0}.merged(part, true)
				for i in 90:
					view.follow(face, Rect2(Vector2.ZERO, size))
					view._process(STEP)
			for i in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var shot := get_viewport().get_texture().get_image().get_region(Rect2i(Vector2i.ZERO, size))
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, size), Vector2i(column * size.x, row * size.y))
			if column == 0:
				plain = shot
				continue
			var what: String = FACES.keys()[column]
			var changed := 0
			for y in size.y:
				for x in size.x:
					var a := shot.get_pixel(x, y)
					var b := plain.get_pixel(x, y)
					if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.15:
						continue
					if what.begins_with("rest"):
						swaying[Vector2i(x, y)] = true
					elif not swaying.has(Vector2i(x, y)):
						changed += 1
			if not what.begins_with("rest"):
				check("%s, %s: %d pixels change" % [name, what, changed], (changed > 12) == (what in CAN.get(name, [])))
		view.free()
	sheet.save_png(args[0])
