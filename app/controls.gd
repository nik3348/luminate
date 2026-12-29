class_name Controls
extends VBoxContainer
## The on-screen buttons and size slider, along the bottom of the screen.

signal size_changed(value: float)
signal size_settled
signal flip_pressed
signal wide_toggled(on: bool)
signal more_pressed
signal photo_pressed
signal record_pressed
signal character_pressed

const MIN_SIZE := 0.5
const MAX_SIZE := 2.0

var slider := HSlider.new()
var flip := Button.new()
var wide := Button.new() # Lit while it is on.
var more := Button.new()
var photo := Button.new()
var record := RecordButton.new()
var character := Button.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	grow_vertical = GROW_DIRECTION_BEGIN
	offset_left = 40
	offset_right = -40
	offset_bottom = -45
	add_theme_constant_override("separation", 12)

	slider.min_value = MIN_SIZE
	slider.max_value = MAX_SIZE
	slider.step = 0.01
	slider.custom_minimum_size.y = 72
	slider.add_theme_stylebox_override("slider", Look.box(Color(1, 1, 1, 0.25), 3, 3))
	for area in ["grabber_area", "grabber_area_highlight"]:
		slider.add_theme_stylebox_override(area, Look.box(Look.INK, 3, 3))
	for icon in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(icon, _dot(40))
	slider.value_changed.connect(size_changed.emit)
	slider.drag_ended.connect(func(_changed: bool) -> void: size_settled.emit())
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	add_child(top)
	top.add_child(_face(28)) # From a small character to a large one.
	top.add_child(slider)
	top.add_child(_face(46))
	Look.plain(wide)
	wide.text = "Wide"
	wide.add_theme_font_size_override("font_size", 26)
	wide.custom_minimum_size = Vector2(112, 72)
	wide.toggle_mode = true
	for state in ["normal", "hover", "disabled"]:
		wide.add_theme_stylebox_override(state, _pill(Color(1, 1, 1, 0.14)))
	for state in ["pressed", "hover_pressed"]:
		wide.add_theme_stylebox_override(state, _pill(Look.LAMP))
		wide.add_theme_color_override("font_%s_color" % state, Look.NIGHT)
	wide.toggled.connect(wide_toggled.emit)
	top.add_child(wide)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	for item in [[character, "Character", character_pressed], [photo, "Photo", photo_pressed], [record, "Record", record_pressed],
			[flip, "Flip", flip_pressed], [more, "More", more_pressed]]:
		var button: Button = item[0]
		if button != record:
			Look.plain(button, item[1].to_lower(), 52)
			button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			button.add_theme_font_size_override("font_size", 24)
			for state in ["normal", "hover", "pressed", "disabled"]:
				var space := StyleBoxEmpty.new()
				space.content_margin_top = RecordButton.RADIUS - 26.0 # In line with the ring.
				button.add_theme_stylebox_override(state, space)
			button.add_theme_color_override("icon_pressed_color", Look.LAMP)
			button.add_theme_color_override("font_pressed_color", Look.LAMP)
		button.text = item[1]
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.x = 120 # All the same, so that Record is in the middle.
		button.pressed.connect(item[2].emit)
		row.add_child(button)
	record.custom_minimum_size.y = 142
	resized.connect(queue_redraw)
	show_recording(false, 0)


## Darkens the picture behind the controls, on screens where they overlap.
func _draw() -> void:
	draw_rect(Rect2(-offset_left, -16, size.x + 80, size.y + 80), Color(0, 0, 0, 0.45))


## Fills the ring of the Record button, from 0 to 1.
func show_sign(progress: float) -> void:
	record.held = progress


## Dims the size slider while there is no character.
func show_slider(on: bool) -> void:
	slider.editable = on
	slider.modulate.a = 1.0 if on else 0.3


func show_recording(on: bool, seconds: int, counting := false) -> void:
	record.text = "%d:%02d" % [seconds / 60, seconds % 60] if on else "Cancel" if counting else "Record"
	record.stops = on or counting
	character.disabled = on or counting # Its file picker would end the recording.
	wide.disabled = on or counting # A video cannot change shape.
	more.disabled = on or counting
	photo.disabled = on or counting
	flip.disabled = counting


func _face(width: int) -> TextureRect:
	var face := TextureRect.new()
	face.texture = Look.icon("character")
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = Vector2(width, width)
	face.size_flags_vertical = SIZE_SHRINK_CENTER
	face.modulate = Look.MUTED
	return face


## Lower than the area that takes the taps.
func _pill(color: Color) -> StyleBoxFlat:
	var box := Look.box(color, 28)
	box.expand_margin_top = -8
	box.expand_margin_bottom = -8
	return box


func _dot(width: int) -> Texture2D:
	var gradient := Gradient.new()
	gradient.offsets = [0.0, 0.94, 1.0]
	gradient.colors = [Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)]
	var dot := GradientTexture2D.new()
	dot.gradient = gradient
	dot.width = width
	dot.height = width
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	return dot
