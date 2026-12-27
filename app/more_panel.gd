class_name MorePanel
extends ScreenPanel
## Filming options, and what does not fit beside the main buttons.

signal reset_pressed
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
var buttons := {}


func _ready() -> void:
	title = "More"
	super()
	var grey := Color(1, 1, 1, 0.14)
	_add("countdown", grey, func() -> void:
		countdown = _next(COUNTDOWNS, countdown)
		_change())
	_add("limit", grey, func() -> void:
		limit = _next(LIMITS, limit)
		_change())
	_add("hand_sign", grey, func() -> void:
		hand_sign = not hand_sign
		_change())
	var help := Label.new()
	help.text = "Hand sign: hold up a V with two fingers for a second and a half to start or stop recording."
	help.add_theme_font_size_override("font_size", 26)
	help.modulate.a = 0.7
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(help)
	_add("room_light", grey, func() -> void:
		room_light = not room_light
		_change())
	_add("clips", Color(0.2, 0.42, 0.85), clips_pressed.emit)
	_add("reset", grey, func() -> void:
		hide() # To show the result.
		reset_pressed.emit())
	buttons.close = close
	show_values()


func show_values() -> void:
	buttons.countdown.text = "Countdown: %s" % _seconds(countdown)
	buttons.limit.text = "Stop by itself: %s" % ("Off" if limit == 0 else "after %d s" % limit)
	buttons.hand_sign.text = "Hand sign: %s" % ("On" if hand_sign else "Off")
	buttons.room_light.text = "Match the room's light: %s" % ("On" if room_light else "Off")
	buttons.clips.text = "My clips and photos"
	buttons.reset.text = "Reset size and position"


func _add(name_: String, color_: Color, pressed: Callable) -> void:
	buttons[name_] = _button("", color_, pressed)
	rows.add_child(buttons[name_])


func _change() -> void:
	show_values()
	changed.emit()


static func _next(choices: Array, current: int) -> int:
	return choices[(choices.find(current) + 1) % choices.size()]


static func _seconds(amount: int) -> String:
	return "%d s" % amount if amount else "Off"
