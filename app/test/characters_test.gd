extends "res://test/base_test.gd"
## Adds, switches, renames and removes characters, and feeds in unusable files:
##   godot --path app res://test/characters_test.tscn -- /absolute/out.png a.vrm b.vrm ...
## Clears the desktop's saved settings and characters.


func _ready() -> void:
	get_window().mouse_passthrough = true
	var args := OS.get_cmdline_user_args()
	_clear()
	var main := await _launch()
	check("starts with the sample", main._character() == CharacterStore.SAMPLE and main.avatar_view.model != null)

	for file in args.slice(1):
		await main._add_character(file)
		check("adds %s" % CharacterStore.title(main._character()), main._character().begins_with(CharacterStore.FOLDER) and main.panel.message.text == "")
		check("  finds its eyes, gap %.3f" % main.avatar_view._eye_gap, main.avatar_view._eye_gap != 0.06)
	var added := CharacterStore.list().size()
	check("lists all of them", added == args.size())
	await main._add_character(args[1])
	check("adding one again does not duplicate it", CharacterStore.list().size() == added)

	var good := FileAccess.get_file_as_bytes(args[1])
	var before: String = main._character()
	for bad in [["text", "hello".to_utf8_buffer()], ["empty", PackedByteArray()], ["cut short", good.slice(0, good.size() / 2)],
			["not a character", _glb({})],
			["no body", _glb({"VRM": {"meta": {"title": "Hollow"}}})], ["no description", _glb({"VRM": {"meta": null}})], ["a list of extensions", _glb([])]]:
		var file := FileAccess.open("user://bad.vrm", FileAccess.WRITE)
		file.store_buffer(bad[1])
		file.close()
		await main._add_character("user://bad.vrm")
		check("refuses %s: %s" % [bad[0], main.panel.message.text], main.panel.message.text != "" and not main.panel.add.disabled and main._character() == before
				and CharacterStore.list().size() == added and main.avatar_view.model != null)

	main.panel.show()
	await _frames(5)
	get_viewport().get_texture().get_image().save_png(args[0])
	for i in 2: # Android delivers one press twice.
		get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check("back closes the list, not the app", not main.panel.visible and not get_tree().quit_on_go_back)
	main.free()
	main = await _launch()
	check("remembers the character", main._character() == before)
	before = await _rename(main, before, args[0])
	main = await _nobody(main, before)
	main.settings.set_value("avatar", "loading", before)
	main._save()
	main.free()
	main = await _launch()
	check("skips a character that crashed the app", main._character() == CharacterStore.SAMPLE and main.avatar_view.model != null)
	await main._use_character(before)
	var line: Array = main.panel.rows.get_children().filter(func(row: Node) -> bool: return row.get_child(0).heading.text == CharacterStore.title(before))
	var delete: Button = line[0].get_child(2)
	delete.pressed.emit()
	await _frames(2)
	check("one tap does not remove a character", delete.text == "Sure?" and CharacterStore.list().size() == added)
	delete.pressed.emit()
	while main._character() == before or main._loader:
		await _frames(1)
	check("removing the current one shows the sample", main._character() == CharacterStore.SAMPLE and CharacterStore.list().size() == added - 1)
	main.free()
	_clear()
	DirAccess.remove_absolute("user://bad.vrm")
	finish()


## Types new names for the current character. Returns its path afterwards.
func _rename(main: Control, path: String, out: String) -> String:
	var panel: CharacterPanel = main.panel
	var count := CharacterStore.list().size()
	var other: String = Array(CharacterStore.list()).filter(func(p: String) -> bool: return p not in [path, CharacterStore.SAMPLE])[0]
	panel.refresh(path)
	panel.show()
	check("the sample and no character cannot be renamed", panel.rows.get_child(0).get_child_count() == 1 and panel.rows.get_child(1).get_child_count() == 1)
	var line: Array = panel.rows.get_children().filter(func(row: Node) -> bool: return row.get_child(0).heading.text == CharacterStore.title(path))
	line[0].get_child(1).pressed.emit()
	await _frames(3)
	check("the pencil opens a field with the name", panel.editor.visible and panel.field.text == CharacterStore.title(path) and panel.field.is_editing())
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_rename.png"))
	for bad: String in ["", "  ", "...", CharacterStore.title(other)]:
		panel.field.text = bad
		panel.save.pressed.emit()
		check("refuses the name \"%s\": %s" % [bad, panel.message.text], panel.message.text != "" and panel.editor.visible
				and FileAccess.file_exists(path) and main._character() == path)
	panel.field.text = " ../My: friend "
	panel.field.text_submitted.emit(panel.field.text)
	var now: String = main._character()
	check("renames it to %s" % now, now != path and now.get_base_dir() == CharacterStore.FOLDER and FileAccess.file_exists(now) and not FileAccess.file_exists(path))
	check("and lists it, with the field closed", now in CharacterStore.list() and CharacterStore.list().size() == count and not panel.editor.visible)
	panel.hide()
	return now


## Goes without a character, restarts, and takes `path` again. Returns the new app.
func _nobody(main: Control, path: String) -> Control:
	main.panel.refresh(path)
	main.panel.rows.get_child(0).get_child(0).pressed.emit()
	await _frames(3)
	check("no character can be chosen", main._character() == CharacterStore.NONE and main.avatar_view.model == null and main.avatar_view._viewport.find_children("*", "Skeleton3D", true, false).is_empty())
	main.free()
	main = await _launch()
	check("and is remembered", main._character() == CharacterStore.NONE and main.avatar_view.model == null)
	var face := FaceTracker.Face.new()
	for name in ["eyeBlinkLeft", "eyeBlinkRight", "jawOpen", "mouthSmileLeft"]:
		face.shapes[name] = 0.0
	face.distance = 50.0
	for i in 5:
		main._on_tracked(face)
		main._on_body_tracked(null)
		main._on_hands_tracked([])
		await _frames(1)
	main.avatar_view.drag(Vector2(50, 50))
	check("tracking and dragging do nothing then", main.avatar_view._heads.is_empty() and main.avatar_view.nudge == Vector2.ZERO and not main.controls.slider.editable)
	check("hands are not looked for", not main._wants_hands())
	main.more.hand_sign = true
	check("except for the hand sign", main._wants_hands())
	main.more.hand_sign = false
	check("a character can come back", await main._use_character(path) and main.avatar_view.model != null)
	await _frames(2)
	check("with its slider", main.controls.slider.editable)
	return main


## A model file without a model, with these extensions.
func _glb(extensions: Variant) -> PackedByteArray:
	var json := JSON.stringify({"asset": {"version": "2.0"}, "nodes": [], "extensions": extensions}).to_utf8_buffer()
	while json.size() % 4:
		json.append(32)
	var header := PackedByteArray()
	header.resize(20)
	for pair in [[0, 0x46546C67], [4, 2], [8, 20 + json.size()], [12, json.size()], [16, 0x4E4F534A]]:
		header.encode_u32(pair[0], pair[1])
	return header + json


func _clear() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	for path in CharacterStore.list():
		CharacterStore.remove(path)


func _launch() -> Control:
	var main: Control = load("res://main.tscn").instantiate()
	add_child(main)
	await _frames(20)
	while main._loader or main.settings.get_value("avatar", "loading", "") != "":
		await _frames(1)
	return main
