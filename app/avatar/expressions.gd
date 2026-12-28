class_name Expressions
extends RefCounted
## Turns MediaPipe expression scores into a VRM model's face shapes, using the
## expression animations that godot-vrm creates on import.

const BLINK_SPEED := 40.0
const FACE_SPEED := 25.0
## VRM has no standard expressions for these, so they are looked for by name: words for the
## part of the face, then words for what it does, the best ones first.
const BROWS := ["brow", "brw", "mayu", "eyeblow"]
const PARTS := {
	"brows": [BROWS, ["up", "surprise", "raise"]],
	"browsDown": [BROWS, ["angry", "angled", "down", "lower", "serious"]],
	"wide": [["eye"], ["wide", "spread", "open", "surprise"]],
	"frown": [["mouth", "mth", "lip"], ["frown", "lambda", "cornerdown", "lip_down", "angry"]],
}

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
	for part: String in PARTS:
		_find(model, part)
	if not _targets.has("brows") and _targets.has("surprised"):
		_targets["brows"] = _targets["surprised"]
	print("character expressions: ", ", ".join(_targets.keys()))


## Shapes that a named expression moves, as [mesh, shape index, amount].
func shapes_of(expression: String) -> Array:
	return _targets.get(expression, [])


## Finds the shapes for one of PARTS.
func _find(model: Node3D, part: String) -> void:
	for word: String in PARTS[part][1]:
		var sides := []
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for shape in mesh.get_blend_shape_count():
				var name := str(mesh.mesh.get_blend_shape_name(shape))
				var small := name.to_lower()
				if not small.contains(word) or not _has_any(small, PARTS[part][0]) or (part == "wide" and _has_any(small, BROWS)):
					continue
				if _is_one_side(name):
					sides.append([mesh, shape])
				else:
					_add(part, mesh, shape, 1.0)
					return
		for side in sides: # Only one for the left and one for the right.
			_add(part, side[0], side[1], 1.0)
		if sides:
			return


## Whether a shape's name says that it is for the left or the right only.
static func _is_one_side(name: String) -> bool:
	var small := name.to_lower()
	return ["_l", "_r", ".l", ".r", "left", "right"].any(func(end: String) -> bool: return small.ends_with(end))


## `look` is where the eyes look, from Gaze, and `lift` how high the eyebrows are, from Brows.
## Both are smoothed already. `sure` is how far to trust the weaker scores, from 0 to 1.
func update(scores: Dictionary, delta: float, look := Vector2.ZERO, lift := 0.0, sure := 1.0) -> void:
	var goal := weights_for(scores, lift, sure)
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


## What MediaPipe says about a tense or a pressed mouth, the nose and the cheeks is not used:
## on photos those scores were as high for faces at rest, or always 0.
func weights_for(s: Dictionary, lift := 0.0, sure := 1.0) -> Dictionary:
	var jaw := _range(s, "jawOpen", 0.05, 0.5)
	var rounded := maxf(_range(s, "mouthPucker", 0.5, 0.95), _range(s, "mouthFunnel", 0.25, 0.7))
	var smile := (_range(s, "mouthSmileLeft", 0.3, 0.9) + _range(s, "mouthSmileRight", 0.3, 0.9)) / 2.0
	var stretch := (_range(s, "mouthStretchLeft", 0.3, 0.8) + _range(s, "mouthStretchRight", 0.3, 0.8)) / 2.0
	var teeth := (_range(s, "mouthLowerDownLeft", 0.25, 0.7) + _range(s, "mouthLowerDownRight", 0.25, 0.7)) / 2.0
	var frown := (_range(s, "mouthFrownLeft", 0.08, 0.35) + _range(s, "mouthFrownRight", 0.08, 0.35)) / 2.0
	var wide := (_range(s, "eyeWideLeft", 0.25, 0.7) + _range(s, "eyeWideRight", 0.25, 0.7)) / 2.0
	var left := _range(s, "eyeBlinkLeft", 0.3, 0.6)
	var right := _range(s, "eyeBlinkRight", 0.3, 0.6)
	# Smiling shapes often narrow the eyes already, so blink less on top of them.
	var eyes := 1.0 - 0.5 * smile
	var out := {
		"aa": jaw * (1.0 - rounded),
		"oh": jaw * rounded,
		"ou": rounded * (1.0 - jaw),
		"ih": 0.6 * maxf(stretch, teeth) * (1.0 - jaw) * (1.0 - rounded),
		"happy": smile * (1.0 - 0.5 * jaw),
		"brows": maxf(lift, 0.0),
		"browsDown": maxf(-lift, 0.0) * (1.0 - smile), # Together they would look evil.
		"wide": wide * sure * (1.0 - maxf(left, right)),
		"frown": frown * sure * (1.0 - smile) * (1.0 - jaw),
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
