class_name CharacterStore
## The characters the user has added. Each is a copy in the app's own storage,
## because Android only lends access to a picked file for a while.

const SAMPLE := "res://sample/godette.vrm"
const FOLDER := "user://characters"


## Paths of all characters, the bundled sample first.
static func list() -> PackedStringArray:
	var paths := PackedStringArray([SAMPLE])
	if DirAccess.dir_exists_absolute(FOLDER):
		for file in DirAccess.get_files_at(FOLDER):
			if file.get_extension() == "vrm":
				paths.append(FOLDER.path_join(file))
	return paths


static func title(path: String) -> String:
	return "Sample character" if path == SAMPLE else path.get_file().get_basename()


## Copies a file in. `source` can be a path or one of Android's content:// links.
## Returns {"path": String} or {"error": String}. Can run on any thread.
static func add(source: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(source)
	if bytes.is_empty():
		return {"error": "That file could not be read."}
	var info := VrmLoader.inspect(bytes)
	if info.has("error"):
		return info
	var name: String = info.title.validate_filename().left(60)
	if name.is_empty():
		name = "My character"
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var path := FOLDER.path_join(name + ".vrm")
	var number := 2
	while FileAccess.file_exists(path):
		if FileAccess.get_file_as_bytes(path) == bytes:
			return {"path": path} # Already added.
		path = FOLDER.path_join("%s %d.vrm" % [name, number])
		number += 1
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_buffer(bytes):
		file = null
		DirAccess.remove_absolute(path)
		return {"error": "There is not enough space to add that character."}
	return {"path": path}


## Deletes the app's copy. The user's original file is not touched.
static func remove(path: String) -> void:
	if path.begins_with(FOLDER):
		DirAccess.remove_absolute(path)
