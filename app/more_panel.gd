class_name MorePanel
extends ScreenPanel
## Filming options, and what does not fit beside the main buttons.

signal changed
signal clips_pressed

const COUNTDOWNS := [0, 3, 10]
const LIMITS := [0, 15, 30, 60]

## Seconds to wait before recording or taking a photo.
var countdown := 0
## Seconds after which a recording stops by itself. 0 means never.
var limit := 0
## Whether a victory sign starts and stops a recording.
var hand_sign := false
## Whether the character takes on the light of the room.
var room_light := true
## Whether what tracking found is drawn over the picture.
var show_tracking := false
## Which of BodyTracker.MODELS finds the body.
var body_model := 0
var buttons := {}


func _ready() -> void:
	title = "More"
	super()
	_add("clips", ListRow.new("Clips and photos", "", "forward"), clips_pressed.emit)
	_add("countdown", ListRow.new("Countdown"), func() -> void:
		countdown = _next(COUNTDOWNS, countdown)
		_change())
	_add("limit", ListRow.new("Stop recording after"), func() -> void:
		limit = _next(LIMITS, limit)
		_change())
	_add("hand_sign", ListRow.new("Hand sign", "Hold up a V to start or stop recording"), func() -> void:
		hand_sign = not hand_sign
		_change())
	_add("room_light", ListRow.new("Match the room's light"), func() -> void:
		room_light = not room_light
		_change())
	_add("show_tracking", ListRow.new("Show tracking", "What MediaPipe finds, on screen only"), func() -> void:
		show_tracking = not show_tracking
		_change())
	_add("body_model", ListRow.new("Body tracking", "Full and Heavy are more accurate, but slower"), func() -> void:
		body_model = (body_model + 1) % BodyTracker.MODELS.size()
		_change())
	buttons.close = close
	show_values()


func show_values() -> void:
	buttons.countdown.show_value(_seconds(countdown), countdown > 0)
	buttons.limit.show_value(_seconds(limit), limit > 0)
	buttons.hand_sign.show_value("On" if hand_sign else "Off", hand_sign)
	buttons.room_light.show_value("On" if room_light else "Off", room_light)
	buttons.show_tracking.show_value("On" if show_tracking else "Off", show_tracking)
	buttons.body_model.show_value(BodyTracker.MODELS[body_model].capitalize(), body_model > 0)


func _add(name_: String, row: ListRow, pressed: Callable) -> void:
	buttons[name_] = row
	row.pressed.connect(pressed)
	rows.add_child(row)


func _change() -> void:
	show_values()
	changed.emit()


static func _next(choices: Array, current: int) -> int:
	return choices[(choices.find(current) + 1) % choices.size()]


static func _seconds(amount: int) -> String:
	return "%d s" % amount if amount else "Off"
