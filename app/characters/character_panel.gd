class_name CharacterPanel
extends ScreenPanel
## Full-screen list for choosing, adding, renaming and removing characters.

signal chosen(path: String)
signal removed(path: String)
signal name_typed(path: String, name: String)
signal add_pressed

var add := Button.new()
## Where a new name is typed: at the top, because the keyboard covers the lower half.
var editor := HBoxContainer.new()
var field := LineEdit.new()
var save := _small("check", _submit)
var _editing := "" # The character that is being renamed.


func _ready() -> void:
	title = "Characters"
	super()
	Look.primary(add, "Add a .vrm file")
	add.pressed.connect(add_pressed.emit)
	box.add_child(add)
	field.max_length = 60
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.custom_minimum_size.y = Look.TOUCH
	field.select_all_on_focus = true
	field.add_theme_font_size_override("font_size", 34)
	field.add_theme_color_override("font_color", Look.INK)
	for state in ["normal", "focus"]:
		field.add_theme_stylebox_override(state, Look.box(Look.RAISED, 20, 20))
	field.text_submitted.connect(func(_text: String) -> void: _submit())
	Look.tint(save, Look.LAMP)
	editor.add_child(field)
	editor.add_child(save)
	editor.hide()
	box.add_child(editor)
	box.move_child(editor, message.get_index())


## Lists the characters, with the current one marked.
func refresh(current: String) -> void:
	_clear()
	editor.hide()
	for path in [CharacterStore.NONE] + Array(CharacterStore.list()):
		var line := HBoxContainer.new()
		rows.add_child(line)
		var pick := ListRow.new(CharacterStore.title(path), "", "check" if path == current else "")
		if path == current:
			pick.mark()
		pick.pressed.connect(func() -> void: chosen.emit(path))
		line.add_child(pick)
		if path.begins_with(CharacterStore.FOLDER):
			line.add_child(_small("rename", _edit.bind(path)))
			line.add_child(_delete_button(func() -> void: removed.emit(path)))


## Opens the field for a new name. The same pencil closes it again.
func _edit(path: String) -> void:
	message.text = ""
	editor.visible = not (editor.visible and _editing == path)
	_editing = path
	if editor.visible:
		field.text = CharacterStore.title(path)
		field.edit()


func _submit() -> void:
	name_typed.emit(_editing, field.text)


func set_busy(busy: bool) -> void:
	add.disabled = busy
	rows.modulate.a = 0.4 if busy else 1.0
	for button: Button in rows.find_children("*", "Button", true, false):
		button.disabled = busy
