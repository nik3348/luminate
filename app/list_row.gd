class_name ListRow
extends Button
## A row of a page: a name, with a smaller line below it and a value on the right if there
## are any. A drag on it still scrolls the list.

var heading := Label.new()
var detail := Note.new()
var value := Label.new()
var _image := TextureRect.new()


func _init(text_: String, detail_ := "", picture := "") -> void:
	Look.plain(self)
	custom_minimum_size.y = 128 if detail_ else 104
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_PASS
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	line.add_theme_constant_override("separation", 20)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", 0)
	add_child(line)
	line.add_child(names)
	names.add_child(heading)
	names.add_child(detail)
	line.add_child(value)
	heading.text = text_
	detail.text = detail_
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for item: Array in [[heading, 34, Look.INK], [detail, 26, Look.MUTED], [value, 34, Look.MUTED]]:
		item[0].add_theme_font_size_override("font_size", item[1])
		item[0].add_theme_color_override("font_color", item[2])
	line.add_child(_image)
	_image.visible = picture != ""
	if picture:
		_image.texture = Look.icon(picture)
		_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_image.custom_minimum_size = Vector2(44, 44)
		_image.modulate = Look.MUTED
	for part: Control in find_children("*", "Control", true, false):
		part.mouse_filter = MOUSE_FILTER_IGNORE


## Shows that this row is the chosen one.
func mark() -> void:
	heading.add_theme_color_override("font_color", Look.LAMP)
	_image.modulate = Look.LAMP


## Shows what is chosen, in yellow unless it is off.
func show_value(text_: String, on: bool) -> void:
	value.text = text_
	value.add_theme_color_override("font_color", Look.LAMP if on else Look.MUTED)
