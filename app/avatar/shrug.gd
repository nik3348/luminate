class_name Shrug
extends RefCounted
## How far the user raises both shoulders, from 0 to 1. The body model understates a shrug,
## by a different amount in each picture, so this is a strength and not a distance. It is
## measured from the user's own relaxed posture, which is learned while they film.

## How much shorter the neck gets, in shoulder widths, before it counts, and for all of it.
const IGNORED := 0.015
const FULL := 0.045
const SPEED := 12.0
## Tracking gives about 15 values a second, and they tremble.
const AVERAGE_SPEED := 25.0
## Seconds in which a longer and a shorter neck become the normal one. A shrug lasts a
## moment, but another way of sitting stays.
const LONGER := 2.0
const SHORTER := 20.0
## Seconds after which someone who comes into view may be someone else.
const FORGET := 2.0

var lift := 0.0
var _neck := 0.0 # As last seen, or 0.
var _average := 0.0
var _rest := 0.0
var _lost := INF


## Takes BodyTracker.Body.neck. 0 means that it is not in view.
func follow(neck: float) -> void:
	_neck = neck


func update(delta: float) -> void:
	var goal := 0.0
	if _neck > 0.0:
		if _lost > FORGET:
			_rest = _neck
		if _lost > 0.0:
			_average = _neck
		_lost = 0.0
		_average = lerpf(_average, _neck, 1.0 - exp(-AVERAGE_SPEED * delta))
		_rest = lerpf(_rest, _average, 1.0 - exp(-delta / (LONGER if _average > _rest else SHORTER)))
		goal = clampf(inverse_lerp(IGNORED, FULL, _rest - _average), 0.0, 1.0)
	else:
		_lost += delta
	lift = lerpf(lift, goal, 1.0 - exp(-SPEED * delta))
