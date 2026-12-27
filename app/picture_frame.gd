class_name PictureFrame
extends Control
## Blackens everything around the camera picture, so that the screen shows
## exactly what a recording contains.

## The picture's place, in this control's coordinates.
var area := Rect2():
	set(value):
		if value != area:
			area = value
			queue_redraw()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	if not area.has_area(): # No camera: leave the character visible.
		return
	draw_rect(Rect2(0, 0, size.x, area.position.y), Color.BLACK)
	draw_rect(Rect2(0, area.end.y, size.x, size.y - area.end.y), Color.BLACK)
	draw_rect(Rect2(0, area.position.y, area.position.x, area.size.y), Color.BLACK)
	draw_rect(Rect2(area.end.x, area.position.y, size.x - area.end.x, area.size.y), Color.BLACK)
