class_name CharacterPanel
extends ScreenPanel
## Full-screen list for choosing, adding and removing characters.

signal chosen(path: String)
signal removed(path: String)
signal add_pressed

var add := Button.new()


func _ready() -> void:
	title = "Characters"
	super()
	Look.primary(add, "Add a .vrm file")
	add.pressed.connect(add_pressed.emit)
	box.add_child(add)


## Lists the characters, with the current one marked.
func refresh(current: String) -> void:
	_clear()
	for path in CharacterStore.list():
		var line := HBoxContainer.new()
		rows.add_child(line)
		var pick := ListRow.new(CharacterStore.title(path), "", "check" if path == current else "")
		if path == current:
			pick.mark()
		pick.pressed.connect(func() -> void: chosen.emit(path))
		line.add_child(pick)
		if path != CharacterStore.SAMPLE:
			line.add_child(_delete_button(func() -> void: removed.emit(path)))


func set_busy(busy: bool) -> void:
	add.disabled = busy
	rows.modulate.a = 0.4 if busy else 1.0
	for button: Button in rows.find_children("*", "Button", true, false):
		button.disabled = busy
