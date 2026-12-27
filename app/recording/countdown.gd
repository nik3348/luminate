class_name Countdown
extends Label
## Counts down in large digits over the picture.

signal done

var running := false
var _left := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", 260)
	add_theme_constant_override("outline_size", 24)
	add_theme_color_override("font_outline_color", Color(Look.NIGHT, 0.6))
	hide()


## With 0 seconds it is done at once.
func begin(seconds: int) -> void:
	_left = seconds
	running = seconds > 0
	if running:
		text = str(seconds)
		show()
	else:
		done.emit()


## Stops without being done.
func cancel() -> void:
	running = false
	hide()


func _process(delta: float) -> void:
	if not running:
		return
	_left -= delta
	text = str(ceili(_left))
	if _left <= 0.0:
		cancel()
		done.emit()
