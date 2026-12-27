class_name VrmLoader
## Loads .vrm files while the app runs, through the godot-vrm add-on.

# Meshes with face shapes need tangents, and godot-vrm needs named skin binds.
# These are EditorSceneFormatImporter flags, a class that apps do not have.
const GENERATE_TANGENT_ARRAYS := 8
const USE_NAMED_SKIN_BINDS := 16

## Degrees. Some files allow more, which would turn the iris out of sight.
const MOST_EYE_TURN := 25.0

static var _registered := false


## Reads a file's description without loading the model. Returns either
## {"title": String} or {"error": String}, with an error fit to show the user.
static func inspect(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 20 or bytes.slice(0, 4).get_string_from_ascii() != "glTF":
		return {"error": "That is not a .vrm file."}
	var length := bytes.decode_u32(12)
	if bytes.decode_u32(8) > bytes.size() or 20 + length > bytes.size():
		return {"error": "That file is incomplete. Try copying or downloading it again."}
	var json: Variant = JSON.parse_string(bytes.slice(20, 20 + length).get_string_from_utf8())
	if not json is Dictionary:
		return {"error": "That file is damaged."}
	var extensions: Dictionary = json.get("extensions", {})
	var vrm: Variant = extensions.get("VRMC_vrm", extensions.get("VRM"))
	if not vrm is Dictionary:
		return {"error": "That is a 3D model, but not a VRM character."}
	var meta: Dictionary = vrm.get("meta", {})
	return {"title": str(meta.get("name", meta.get("title", ""))).strip_edges()}


## Returns the character, not yet in the scene tree, or null.
static func load_file(path: String) -> Node3D:
	_register()
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image = GLTFState.HANDLE_BINARY_EMBED_AS_UNCOMPRESSED
	if document.append_from_file(path, state, GENERATE_TANGENT_ARRAYS | USE_NAMED_SKIN_BINDS) != OK:
		return null
	var model := document.generate_scene(state) as Node3D
	if model == null:
		return null
	for skeleton: Skeleton3D in model.find_children("*", "Skeleton3D", true, false):
		# Without this, runtime models are drawn distorted (godot-vrm issue 157).
		if skeleton.get_bone_count() > 0:
			skeleton.set_bone_parent(0, skeleton.get_bone_parent(0))
	model.set_meta("eye_limits", eye_limits(state.json))
	return model


## How many degrees a character's eye bones may turn: "outer" is away from the nose,
## "inner" towards it, then "up" and "down". Empty if it does not look with bones. Read from
## the file, because godot-vrm keeps other angles for VRM 1.0, and only the outer one.
static func eye_limits(json: Dictionary) -> Dictionary:
	var extensions := _part(json, "extensions")
	var settings := _part(_part(extensions, "VRMC_vrm"), "lookAt")
	var names := ["rangeMapHorizontalOuter", "rangeMapHorizontalInner", "rangeMapVerticalUp", "rangeMapVerticalDown"]
	var kind: Variant = settings.get("type")
	var angle := "outputScale"
	if not extensions.has("VRMC_vrm"):
		settings = _part(_part(extensions, "VRM"), "firstPerson")
		names = ["lookAtHorizontalOuter", "lookAtHorizontalInner", "lookAtVerticalUp", "lookAtVerticalDown"]
		kind = settings.get("lookAtTypeName")
		angle = "yRange"
	if str(kind).to_lower() != "bone":
		return {}
	var limits := {}
	for i in names.size():
		var degrees: Variant = _part(settings, names[i]).get(angle)
		limits[["outer", "inner", "up", "down"][i]] = clampf(degrees, 0.0, MOST_EYE_TURN) if degrees is float or degrees is int else 0.0
	return limits


static func _part(of: Dictionary, name: String) -> Dictionary:
	var part: Variant = of.get(name)
	return part if part is Dictionary else {}


## The add-on only registers itself in the editor. Each part goes to the front of
## the queue, so that all of them run before Godot's own mesh conversion, which
## deletes nodes they need. That makes this list the reverse of their order.
static func _register() -> void:
	if _registered:
		return
	_registered = true
	for script in [
		preload("res://addons/vrm/1.0/VRMC_materials_mtoon.gd"),
		preload("res://addons/vrm/1.0/VRMC_materials_hdr_emissiveMultiplier.gd"),
		preload("res://addons/vrm/1.0/VRMC_springBone.gd"),
		preload("res://addons/vrm/1.0/VRMC_node_constraint.gd"),
		preload("res://addons/vrm/1.0/VRMC_vrm.gd"),
		preload("res://addons/vrm/vrm_extension.gd"),
	]:
		GLTFDocument.register_gltf_document_extension(script.new(), true)
