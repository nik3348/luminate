class_name HandTracker
extends ImageWorker
## Finds up to two hands and their finger joints with MediaPipe, through GDMP.

## Emitted on the main thread, with an array of Hand.
signal tracked(hands: Array)

## Hands take the longest of the three to find, so they get the fewest images.
const MIN_INTERVAL_MS := 80
## But more while a hand moves fast.
const HURRY_MS := 50
## And fewer while there is most likely none: with no wrist in the picture, and no hand found
## in the last second.
const REST_MS := 250
const REST_AFTER_MS := 1000

class Hand:
	var ms := 0 # When its picture was taken.
	## Whether it looks like the left hand of the person in the picture.
	var is_left: bool
	## How certain the model is of that, from 0.5 to 1. It gives no other score for a hand.
	var score := 0.0
	## Position of the wrist, in widths of the picture.
	var wrist: Vector2
	## And of the knuckle where the middle finger starts, the middle of an open hand.
	var knuckle: Vector2
	## MediaPipe's 21 joints. +X is the character's left, +Y up, +Z to the camera.
	var joints: PackedVector3Array
	## How much of the picture's width a metre covers at the hand, or 0 if unknown. The
	## nearer the hand, the more.
	var metre := 0.0
	## How many metres it is in front of the shoulders, and how far to believe that, from 0
	## to 1. Set by AvatarView, which knows how far away the user is.
	var ahead := 0.0
	var trust := 0.0
	## All landmarks as fractions of the picture's size, if ImageWorker.keep_points is on.
	var points: PackedVector2Array

var _task := MediaPipeHandLandmarker.new()
var _found_ms := -REST_AFTER_MS # When a hand was last found.


func _init() -> void:
	interval_ms = MIN_INTERVAL_MS


## How often to look, given whether a hand moves fast and whether a wrist is in the picture.
func set_pace(hurry: bool, wrist: bool, now := Time.get_ticks_msec()) -> void:
	if hurry:
		interval_ms = HURRY_MS
	else:
		interval_ms = MIN_INTERVAL_MS if wrist or now - _found_ms < REST_AFTER_MS else REST_MS


func _model() -> String:
	return "res://tracking/hand_landmarker.task"


func _open_task(options: MediaPipeTaskBaseOptions) -> bool:
	return _task.initialize(options, MediaPipeVisionTask.RUNNING_MODE_VIDEO, 2, 0.5, 0.5, 0.5)


func _publish(result: Variant) -> void:
	if result:
		_found_ms = Time.get_ticks_msec()
	tracked.emit(result)


func _detect(input: MediaPipeImage, ms: int) -> Variant:
	var hands := []
	var result: MediaPipeHandLandmarkerResult = _task.detect_video(input, ms)
	if result == null:
		return hands
	for i in result.hand_landmarks.size():
		var hand := Hand.new()
		hand.ms = ms
		hand.is_left = result.handedness[i].categories[0].category_name == "Left"
		hand.score = result.handedness[i].categories[0].score
		hand.wrist = BodyTracker.in_widths(result.hand_landmarks[i].landmarks[0], _aspect)
		hand.knuckle = BodyTracker.in_widths(result.hand_landmarks[i].landmarks[9], _aspect)
		for landmark in result.hand_world_landmarks[i].landmarks:
			hand.joints.append(BodyTracker._point(landmark))
		hand.metre = _scale(result.hand_landmarks[i].landmarks, hand.joints)
		hand.points = _points(result.hand_landmarks[i].landmarks)
		hands.append(hand)
	return hands


## Compares the spread of the joints on the picture with their real spread, as seen from the
## front. All of them together are steadier than any one bone.
func _scale(on_image: Array, joints: PackedVector3Array) -> float:
	var middle := Vector2.ZERO
	var real_middle := Vector2.ZERO
	for i in joints.size():
		middle += BodyTracker.in_widths(on_image[i], _aspect) / joints.size()
		real_middle += Vector2(joints[i].x, joints[i].y) / joints.size()
	var spread := 0.0
	var real := 0.0
	for i in joints.size():
		spread += BodyTracker.in_widths(on_image[i], _aspect).distance_squared_to(middle)
		real += Vector2(joints[i].x, joints[i].y).distance_squared_to(real_middle)
	return sqrt(spread / maxf(real, 1e-6))
