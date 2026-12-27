extends Node
## Adds, switches and removes characters, and feeds in unusable files:
##   godot --path app res://test/characters_test.tscn -- /absolute/out.png a.vrm b.vrm ...
## Clears the desktop's saved settings and characters.

var failures := 0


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
	var glb := JSON.stringify({"asset": {"version": "2.0"}}).to_utf8_buffer()
	while glb.size() % 4:
		glb.append(32)
	var header := PackedByteArray()
	header.resize(20)
	for pair in [[0, 0x46546C67], [4, 2], [8, 20 + glb.size()], [12, glb.size()], [16, 0x4E4F534A]]:
		header.encode_u32(pair[0], pair[1])
	var hollow := JSON.stringify({"asset": {"version": "2.0"}, "nodes": [], "extensions": {"VRM": {"meta": {"title": "Hollow"}}}}).to_utf8_buffer()
	while hollow.size() % 4:
		hollow.append(32)
	var hollow_header := header.duplicate()
	hollow_header.encode_u32(8, 20 + hollow.size())
	hollow_header.encode_u32(12, hollow.size())
	var before: String = main._character()
	for bad in [["text", "hello".to_utf8_buffer()], ["empty", PackedByteArray()], ["cut short", good.slice(0, good.size() / 2)],
			["not a character", header + glb], ["no body", hollow_header + hollow]]:
		var file := FileAccess.open("user://bad.vrm", FileAccess.WRITE)
		file.store_buffer(bad[1])
		file.close()
		await main._add_character("user://bad.vrm")
		check("refuses %s: %s" % [bad[0], main.panel.message.text], main.panel.message.text != "" and main._character() == before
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
	main.settings.set_value("avatar", "loading", before)
	main._save()
	main.free()
	main = await _launch()
	check("skips a character that crashed the app", main._character() == CharacterStore.SAMPLE and main.avatar_view.model != null)
	await main._use_character(before)
	var line: Array = main.panel.rows.get_children().filter(func(row: Node) -> bool: return row.get_child(0).heading.text == CharacterStore.title(before))
	var delete: Button = line[0].get_child(1)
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
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


func _clear() -> void:
	DirAccess.remove_absolute("user://settings.cfg")
	for path in CharacterStore.list():
		CharacterStore.remove(path)


func check(what: String, ok: bool) -> void:
	print("ok   " if ok else "BAD  ", what)
	failures += int(not ok)


func _launch() -> Control:
	var main: Control = load("res://main.tscn").instantiate()
	add_child(main)
	await _frames(20)
	while main._loader or main.settings.get_value("avatar", "loading", "") != "":
		await _frames(1)
	return main


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
