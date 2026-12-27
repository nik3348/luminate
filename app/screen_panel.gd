class_name ScreenPanel
extends ColorRect
## A full-screen page: a title with a way back, a message, and rows that scroll.

## Seconds in which a second tap on a delete button counts.
const SURE := 3.0

var title := "" # Set it before the page is added.
var close := Button.new()
var message := Note.new()
var rows := VBoxContainer.new()
var box := VBoxContainer.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Look.NIGHT
	hide()
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = 90
	box.offset_bottom = -70
	box.add_theme_constant_override("separation", 24)
	add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)
	Look.plain(close, "back")
	close.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	close.custom_minimum_size.x = 60
	close.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	close.pressed.connect(hide)
	top.add_child(close)
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 44)
	heading.add_theme_color_override("font_color", Look.INK)
	top.add_child(heading)
	message.add_theme_font_size_override("font_size", 30)
	message.add_theme_color_override("font_color", Look.LAMP)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(message)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	scroll.add_child(rows)


func _clear() -> void:
	for row in rows.get_children():
		rows.remove_child(row)
		row.queue_free()


## A button with only a picture, for the end of a row.
func _small(picture: String, pressed: Callable) -> Button:
	var button := Button.new()
	Look.plain(button, picture, 44)
	Look.tint(button, Look.MUTED)
	button.custom_minimum_size.x = 96
	button.mouse_filter = MOUSE_FILTER_PASS # Lets a drag on it scroll the list.
	if pressed:
		button.pressed.connect(pressed)
	return button


## A delete button that acts on the second tap.
func _delete_button(delete: Callable) -> Button:
	var button := _small("delete", Callable())
	button.pressed.connect(func() -> void:
		if button.text:
			delete.call()
			return
		button.text = "Sure?"
		button.icon = null
		button.add_theme_font_size_override("font_size", 28)
		Look.tint(button, Look.RED)
		await get_tree().create_timer(SURE).timeout
		if is_instance_valid(button):
			button.text = ""
			button.icon = Look.icon("delete")
			Look.tint(button, Look.MUTED))
	return button
