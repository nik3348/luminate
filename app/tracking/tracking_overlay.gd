class_name TrackingOverlay
extends Control
## Draws what MediaPipe found over the picture, for debugging: the face in white, the body
## in yellow, and hands in cyan (the person's left) or pink (right). Above it is a table of how
## sure and how fast the models are, and how often each lost what it followed.

## Older results than this, compared with the picture on screen, are not drawn. Longer than
## HandTracker.REST_MS, or hands would flicker.
const STALE_MS := 400
const LEFT := Color.CYAN
const RIGHT := Color.HOT_PINK
## Pairs of MediaPipe's numbers that belong together.
const BODY_LINES := [0, 2, 0, 5, 2, 7, 5, 8, 11, 12, 11, 13, 13, 15, 12, 14, 14, 16, 11, 23, 12, 24, 23, 24,
		23, 25, 25, 27, 27, 29, 29, 31, 27, 31, 24, 26, 26, 28, 28, 30, 30, 32, 28, 32]
const HAND_LINES := [0, 1, 1, 2, 2, 3, 3, 4, 0, 5, 5, 6, 6, 7, 7, 8, 5, 9, 9, 10, 10, 11, 11, 12, 9, 13, 13, 14,
		14, 15, 15, 16, 13, 17, 17, 18, 18, 19, 19, 20, 0, 17]

## The picture's place, in this control's coordinates.
var area := Rect2()
## When the picture on screen was taken. Results wait until their picture is shown.
var shown_ms := 0:
	set(value):
		shown_ms = value
		queue_redraw()
## Texts about each kind's speed, for the table.
var speeds := {}
## How often each kind was lost since this was switched on, and how many there were last.
var _lost := {"face": 0, "body": 0, "hands": 0}
var _had := {"face": 0, "body": 0, "hands": 0}
var _waiting := {} # Lists of [ms, result], by kind.


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


## Takes a tracker's result for the picture of `ms`. Null means that nothing was found.
func add(kind: String, ms: int, result: Variant) -> void:
	if not visible:
		_waiting.clear()
		for each: String in _lost:
			_lost[each] = 0
			_had[each] = 0
		return
	_waiting.get_or_add(kind, []).append([ms, result])
	var count: int = result.size() if result is Array else int(result != null)
	_lost[kind] += maxi(_had[kind] - count, 0)
	_had[kind] = count


## The result that belongs to the picture on screen, or null.
func current(kind: String) -> Variant:
	var list: Array = _waiting.get(kind, [])
	while list.size() > 1 and list[1][0] <= shown_ms:
		list.pop_front()
	if list.is_empty() or list[0][0] > shown_ms or shown_ms - list[0][0] > STALE_MS:
		return null
	return list[0][1]


## The table: a text for each kind, and whether there is one now.
func lines() -> Array:
	var body: BodyTracker.Body = current("body")
	var arms := ""
	if body and body.points_seen:
		for side in [["left", BodyTracker.LEFT], ["right", BodyTracker.RIGHT]]:
			arms += "   %s wrist %.2f%s" % [side[0], body.points_seen[side[1][2]], " HELD BACK" if side[0] in body.doubted else ""]
	var found: Variant = current("hands")
	var hands := ""
	for hand: HandTracker.Hand in found if found else []:
		hands += "   %s %.2f" % ["left" if hand.is_left else "right", hand.score]
	return [["Face" + _numbers("face"), current("face") != null], ["Body" + _numbers("body") + arms, body != null],
			["Hands" + _numbers("hands") + hands, hands != ""]]


func _numbers(kind: String) -> String:
	return "   %s   lost %d" % [speeds.get(kind, ""), _lost[kind]]


func _draw_table() -> void:
	const SIZE := 20
	const LINE := 28.0
	var table := lines()
	var corner := Vector2(area.position.x, maxf(area.position.y, 90.0)) # Clear of the phone's front camera.
	draw_rect(Rect2(corner, Vector2(area.size.x, LINE * table.size() + 12.0)), Color(Look.NIGHT, 0.7))
	for i in table.size():
		draw_string(get_theme_default_font(), corner + Vector2(12, LINE * (i + 1)), table[i][0], HORIZONTAL_ALIGNMENT_LEFT,
				area.size.x - 24.0, SIZE, Look.INK if table[i][1] else Look.RED)


func _draw() -> void:
	if not area.has_area():
		return
	var face: FaceTracker.Face = current("face")
	if face:
		_dots(face.points, Color.WHITE, 2.0)
	var body: BodyTracker.Body = current("body")
	if body:
		_lines(body.points, BODY_LINES, Look.LAMP, body.points_seen)
	var hands: Variant = current("hands")
	if hands:
		for hand: HandTracker.Hand in hands:
			var color := LEFT if hand.is_left else RIGHT
			_lines(hand.points, HAND_LINES, color)
			_dots(hand.points, color, 8.0)
	_draw_table()


func _place(point: Vector2) -> Vector2:
	return area.position + point * area.size


## Lines are fainter the less certain it is that the picture shows both ends.
func _lines(points: PackedVector2Array, pairs: Array, color: Color, seen := PackedFloat32Array()) -> void:
	if points.is_empty(): # From before this was switched on.
		return
	for i in range(0, pairs.size(), 2):
		var sure := minf(seen[pairs[i]], seen[pairs[i + 1]]) if seen else 1.0
		draw_line(_place(points[pairs[i]]), _place(points[pairs[i + 1]]), Color(color, lerpf(0.2, 1.0, sure)), 4.0)


## All in one call, because a face has 478.
func _dots(points: PackedVector2Array, color: Color, width: float) -> void:
	var ends := PackedVector2Array()
	for point in points:
		ends.append(_place(point) - Vector2(width / 2.0, 0))
		ends.append(_place(point) + Vector2(width / 2.0, 0))
	if ends:
		draw_multiline(ends, color, width)
