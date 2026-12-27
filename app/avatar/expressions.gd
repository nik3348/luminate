class_name Expressions
extends RefCounted
## Turns MediaPipe expression scores into a VRM model's face shapes, using the
## expression animations that godot-vrm creates on import.

const BLINK_SPEED := 40.0
const FACE_SPEED := 25.0
const BROW_WORDS := ["brow", "brw", "mayu"]
const RAISE_WORDS := ["up", "surprise", "raise"]

var _targets := {} # expression name -> Array of [mesh, shape index, amount]
var _used := {} # [mesh, shape index] -> true
var _weights := {} # expression name -> current smoothed weight


func _init(model: Node3D) -> void:
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return # A character without expressions still follows the head.
	var player: AnimationPlayer = players[0]
	var root := player.get_node(player.root_node)
	for expression in ["blinkLeft", "blinkRight", "blink", "aa", "ih", "ou", "oh", "happy", "surprised",
			"lookLeft", "lookRight", "lookUp", "lookDown"]:
		if not player.has_animation(expression):
			continue
		var animation := player.get_animation(expression)
		for track in animation.get_track_count():
			if animation.track_get_type(track) != Animation.TYPE_BLEND_SHAPE:
				continue
			var path := animation.track_get_path(track)
			var mesh := root.get_node_or_null(NodePath(path.get_concatenated_names())) as MeshInstance3D
			var shape := mesh.find_blend_shape_by_name(path.get_concatenated_subnames()) if mesh else -1
			if shape >= 0:
				_add(expression, mesh, shape, animation.track_get_key_value(track, 0))
	# VRM has no standard "raise eyebrows", so look for a shape named like one.
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for shape in mesh.get_blend_shape_count():
			var name := str(mesh.mesh.get_blend_shape_name(shape)).to_lower()
			if not _targets.has("brows") and _has_any(name, BROW_WORDS) and _has_any(name, RAISE_WORDS):
				_add("brows", mesh, shape, 1.0)
	if not _targets.has("brows") and _targets.has("surprised"):
		_targets["brows"] = _targets["surprised"]
	print("character expressions: ", ", ".join(_targets.keys()))


## Shapes that a named expression moves, as [mesh, shape index, amount].
func shapes_of(expression: String) -> Array:
	return _targets.get(expression, [])


## `look` is where the eyes look, from Gaze, which has smoothed it already.
func update(scores: Dictionary, delta: float, look := Vector2.ZERO) -> void:
	var goal := weights_for(scores)
	var totals := {}
	for key in _used:
		totals[key] = 0.0
	for expression in goal:
		var speed := BLINK_SPEED if expression.begins_with("blink") else FACE_SPEED
		_weights[expression] = lerpf(_weights.get(expression, 0.0), goal[expression], 1.0 - exp(-speed * delta))
		for target in _targets.get(expression, []):
			totals[[target[0], target[1]]] += target[2] * _weights[expression]
	var looks := {"lookLeft": look.x, "lookRight": -look.x, "lookUp": look.y, "lookDown": -look.y}
	for expression in looks:
		for target in _targets.get(expression, []):
			totals[[target[0], target[1]]] += target[2] * maxf(looks[expression], 0.0)
	for key in totals:
		key[0].set_blend_shape_value(key[1], clampf(totals[key], 0.0, 1.0))


func weights_for(s: Dictionary) -> Dictionary:
	var jaw := _range(s, "jawOpen", 0.05, 0.5)
	var rounded := _range(s, "mouthPucker", 0.5, 0.95)
	var smile := (_range(s, "mouthSmileLeft", 0.3, 0.9) + _range(s, "mouthSmileRight", 0.3, 0.9)) / 2.0
	var stretch := (_range(s, "mouthStretchLeft", 0.3, 0.8) + _range(s, "mouthStretchRight", 0.3, 0.8)) / 2.0
	var left := _range(s, "eyeBlinkLeft", 0.3, 0.6)
	var right := _range(s, "eyeBlinkRight", 0.3, 0.6)
	# Smiling shapes often narrow the eyes already, so blink less on top of them.
	var eyes := 1.0 - 0.5 * smile
	var out := {
		"aa": jaw * (1.0 - rounded),
		"oh": jaw * rounded,
		"ou": rounded * (1.0 - jaw),
		"ih": 0.6 * stretch * (1.0 - jaw),
		"happy": smile * (1.0 - 0.5 * jaw),
		"brows": _range(s, "browInnerUp", 0.3, 0.8),
	}
	if _targets.has("blinkLeft") and _targets.has("blinkRight"):
		out["blinkLeft"] = left * eyes
		out["blinkRight"] = right * eyes
	else:
		out["blink"] = minf(left, right) * eyes
	return out


func _add(expression: String, mesh: MeshInstance3D, shape: int, amount: float) -> void:
	if not _targets.has(expression):
		_targets[expression] = []
	_targets[expression].append([mesh, shape, amount])
	_used[[mesh, shape]] = true


static func _range(scores: Dictionary, key: String, from: float, to: float) -> float:
	return clampf(inverse_lerp(from, to, scores.get(key, 0.0)), 0.0, 1.0)


static func _has_any(text: String, words: Array) -> bool:
	return words.any(func(word: String) -> bool: return text.contains(word))
