class_name ScreenPanel
extends ColorRect
## A full-screen page with a title, a message, rows that scroll, and a Close button.

var title := "" # Set it before the page is added.
var close := Button.new()
var message := Label.new()
var rows := VBoxContainer.new()
var box := VBoxContainer.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color(0.07, 0.08, 0.13)
	hide()
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = 120
	box.offset_bottom = -70
	box.add_theme_constant_override("separation", 28)
	add_child(box)

	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 48)
	box.add_child(heading)
	message.add_theme_font_size_override("font_size", 30)
	message.add_theme_color_override("font_color", Color(1, 0.82, 0.4))
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(message)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 20)
	scroll.add_child(rows)
	Controls.style(close, "Close", Color(1, 1, 1, 0.14))
	close.pressed.connect(hide)
	box.add_child(close)


func _clear() -> void:
	for row in rows.get_children():
		rows.remove_child(row)
		row.queue_free()


## A button for a row. A drag on it still scrolls the list.
func _button(text: String, color_: Color, pressed: Callable) -> Button:
	var button := Button.new()
	Controls.style(button, text, color_)
	button.mouse_filter = MOUSE_FILTER_PASS
	if pressed:
		button.pressed.connect(pressed)
	return button
