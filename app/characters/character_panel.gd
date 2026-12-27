class_name CharacterPanel
extends ScreenPanel
## Full-screen list for choosing, adding and removing characters.

signal chosen(path: String)
signal removed(path: String)
signal add_pressed

var add := Button.new()


func _ready() -> void:
	title = "Choose a character"
	super()
	Controls.style(add, "Add from phone (.vrm file)", Color(0.2, 0.42, 0.85))
	add.pressed.connect(add_pressed.emit)
	box.add_child(add)
	box.move_child(add, close.get_index())


## Lists the characters, with the current one highlighted.
func refresh(current: String) -> void:
	_clear()
	for path in CharacterStore.list():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		rows.add_child(row)
		var pick := Button.new()
		Controls.style(pick, CharacterStore.title(path),
				Color(0.16, 0.5, 0.36) if path == current else Color(1, 1, 1, 0.14))
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		pick.mouse_filter = MOUSE_FILTER_PASS # Lets a drag on it scroll the list.
		pick.pressed.connect(func() -> void: chosen.emit(path))
		row.add_child(pick)
		if path != CharacterStore.SAMPLE:
			var delete := Button.new()
			Controls.style(delete, "Remove", Color(0.6, 0.08, 0.12, 0.8))
			delete.size_flags_horizontal = SIZE_SHRINK_END
			delete.mouse_filter = MOUSE_FILTER_PASS
			delete.pressed.connect(func() -> void: removed.emit(path))
			row.add_child(delete)


func set_busy(busy: bool) -> void:
	add.disabled = busy
	for button: Button in rows.find_children("*", "Button", true, false):
		button.disabled = busy
