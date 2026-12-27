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
var record := Button.new()
var character := Button.new()
var _held := ColorRect.new() # How long the hand sign has been held.


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	grow_vertical = GROW_DIRECTION_BEGIN
	offset_left = 40
	offset_right = -40
	offset_bottom = -45
	add_theme_constant_override("separation", 28)

	slider.min_value = MIN_SIZE
	slider.max_value = MAX_SIZE
	slider.step = 0.01
	slider.custom_minimum_size.y = 72
	slider.add_theme_stylebox_override("slider", _box(Color(0.35, 0.35, 0.38), 7, 7))
	slider.add_theme_stylebox_override("grabber_area", _box(Color(1, 1, 1, 0.8), 7, 7))
	slider.add_theme_stylebox_override("grabber_area_highlight", _box(Color.WHITE, 7, 7))
	for icon in ["grabber", "grabber_highlight"]:
		slider.add_theme_icon_override(icon, _dot(60))
	slider.value_changed.connect(size_changed.emit)
	slider.drag_ended.connect(func(_changed: bool) -> void: size_settled.emit())
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	var top := HBoxContainer.new()
	var row := HBoxContainer.new()
	for box: HBoxContainer in [top, row]:
		box.add_theme_constant_override("separation", 28)
		add_child(box)
	row.add_theme_constant_override("separation", 16)
	top.add_child(slider)
	for item in [[top, character, "Character", character_pressed], [row, more, "More", more_pressed],
			[row, photo, "Photo", photo_pressed], [row, record, "Record", record_pressed], [row, flip, "Flip", flip_pressed]]:
		style(item[1], item[2], Color(0.2, 0.2, 0.23, 0.9))
		item[1].pressed.connect(item[3].emit)
		item[0].add_child(item[1])
	style(wide, "Wide", Color(0.2, 0.2, 0.23, 0.9))
	wide.toggle_mode = true
	for state in ["pressed", "hover_pressed"]:
		wide.add_theme_stylebox_override(state, _box(Color(0.16, 0.5, 0.36), 24, 16))
	wide.toggled.connect(wide_toggled.emit)
	top.add_child(wide)
	top.add_theme_constant_override("separation", 16)
	for button: Button in [character, wide]:
		button.size_flags_horizontal = SIZE_SHRINK_END
	record.size_flags_stretch_ratio = 1.6
	_held.mouse_filter = MOUSE_FILTER_IGNORE
	_held.size.y = 10
	record.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	record.add_child(_held)
	show_recording(false, 0)


## Fills a bar along the Record button, from 0 to 1.
func show_sign(progress: float) -> void:
	_held.size.x = record.size.x * progress


func show_recording(on: bool, seconds: int, counting := false) -> void:
	var text := "Stop %d:%02d" % [seconds / 60, seconds % 60] if on else "Cancel" if counting else "Record"
	if record.text == text and record.has_meta("styled"):
		return
	record.set_meta("styled", true)
	record.text = text
	character.disabled = on or counting # Its file picker would end the recording.
	wide.disabled = on or counting # A video cannot change shape.
	more.disabled = on or counting
	photo.disabled = on or counting
	flip.disabled = counting
	var color := Color(0.85, 0.1, 0.15) if on else Color(0.6, 0.08, 0.12, 0.8)
	for state in ["normal", "hover"]:
		record.add_theme_stylebox_override(state, _box(color, 24, 16))


## Gives a button the app's look.
static func style(button: Button, text: String, color: Color) -> void:
	button.text = text
	button.focus_mode = FOCUS_NONE
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 96
	button.add_theme_font_size_override("font_size", 32)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	for state in ["normal", "hover", "disabled"]:
		button.add_theme_stylebox_override(state, _box(color, 24, 16))
	button.add_theme_stylebox_override("pressed", _box(color.darkened(0.4), 24, 16))


static func _box(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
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
