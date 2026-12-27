class_name RecordButton
extends Button
## The round button that starts and stops a recording. Its ring fills up while the hand
## sign is held.

const RADIUS := 48.0

var stops := false # Whether a tap ends something.
var held := 0.0: # From 0 to 1.
	set(value):
		if value != held:
			held = value
			queue_redraw()
var _shape := 0.0 # From a disc to a square.


func _ready() -> void:
	Look.plain(self)
	add_theme_font_size_override("font_size", 24)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var space := StyleBoxEmpty.new()
		space.content_margin_top = RADIUS + 26.0 # The text goes below the ring, in line with the other buttons'.
		add_theme_stylebox_override(state, space)


func _process(delta: float) -> void:
	var goal := float(stops)
	if _shape != goal:
		_shape = move_toward(_shape, goal, delta * 6.0)
		queue_redraw()


func _draw() -> void:
	var middle := Vector2(size.x / 2.0, RADIUS)
	draw_arc(middle, RADIUS - 3.0, 0, TAU, 64, Color(Look.INK, 0.35 if held > 0.0 else 1.0), 5.0, true)
	if held > 0.0:
		draw_arc(middle, RADIUS - 3.0, -PI / 2.0, -PI / 2.0 + TAU * held, 64, Look.LAMP, 6.0, true)
	var half := lerpf(RADIUS - 11.0, 19.0, _shape)
	if button_pressed or is_pressed():
		half *= 0.92
	var inside := Look.box(Look.RED, int(lerpf(half, 7.0, _shape)))
	inside.corner_detail = 16
	draw_style_box(inside, Rect2(middle - Vector2(half, half), Vector2(half, half) * 2.0))
