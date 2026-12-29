class_name BodyTracker
extends ImageWorker
## Finds the shoulders, arms, legs and head with MediaPipe's pose model, through GDMP.

## Emitted on the main thread. Null means no body was found.
signal tracked(body: Body)

## Bodies move slower than faces, and this leaves time for face tracking.
const MIN_INTERVAL_MS := 45
## MediaPipe's sizes of the model. A larger one is more accurate, but slower.
const MODELS := ["lite", "full", "heavy"]
## But every picture counts while an arm moves fast.
const HURRY_MS := 25
## MediaPipe's numbers for the shoulder, elbow and wrist.
const LEFT := [11, 13, 15]
const RIGHT := [12, 14, 16]
## And for the hip, knee, ankle, heel and toes.
const LEFT_LEG := [23, 25, 27, 29, 31]
const RIGHT_LEG := [24, 26, 28, 30, 32]
const NOSE := 0
const EYES := [2, 5]
const EARS := [7, 8]
## The line from the ears to the nose points this far down on a level head.
const NOSE_DROP := deg_to_rad(7)
## Looking further down than this brings the ears closer to the shoulders, like a shrug.
const LOOKS_DOWN := deg_to_rad(-25)

class Arm:
	## Directions along the upper arm and the forearm.
	var upper: Vector3
	var lower: Vector3
	## How long the model thinks they are, in metres. 0 if unknown.
	var upper_length := 0.0
	var lower_length := 0.0
	## How certain it is, from 0 to 1, that the picture shows them.
	var upper_seen := 0.0
	var lower_seen := 0.0
	## Positions, in widths of the picture, and how certain each is by itself.
	var shoulder: Vector2
	var elbow: Vector2
	var wrist: Vector2
	var shoulder_seen := 0.0
	var wrist_seen := 0.0

class Leg:
	## Directions along the thigh, the shin and the sole, and how certain each is.
	var directions: Array[Vector3] = []
	var seen: Array[float] = []

## Directions are as the character sees them: +X to its left, +Y up, +Z
## towards the camera.
class Body:
	var ms := 0 # When its picture was taken.
	var left: Arm
	var right: Arm
	## From the right shoulder to the left one.
	var shoulders: Vector3
	var shoulders_seen := 0.0
	var left_leg: Leg
	var right_leg: Leg
	## From the right hip to the left one, and from the hips to the shoulders.
	var hips: Vector3
	var spine: Vector3
	## Midpoint between the eyes, as a fraction of the picture's size.
	var eyes: Vector2
	var head_seen := 0.0
	## A rough version of FaceTracker's head rotation.
	var head_turn: Quaternion
	## How far the ears are above the shoulders, in shoulder widths. 0 if that is not in view.
	var neck := 0.0
	## How much of the picture's height one metre covers at the body.
	var scale: float
	## The same, but in widths of the picture.
	var metre: float
	## From the eyes to the ankles in metres, as if standing straight.
	var height: float
	## All landmarks as fractions of the picture's size, if ImageWorker.keep_points is on.
	var points: PackedVector2Array
	## And how certain each is, from 0 to 1.
	var points_seen: PackedFloat32Array
	## The arms, "left" and "right", that ArmCheck did not believe.
	var doubted: PackedStringArray

	## Whether a wrist is in the picture, even if something hides it.
	func has_wrist() -> bool:
		return maxf(left.wrist_seen, right.wrist_seen) > 0.1

	## Whether the picture really shows some of it. The model guesses the rest.
	func is_seen() -> bool:
		var most := maxf(head_seen, maxf(left.shoulder_seen, right.shoulder_seen))
		for leg: Leg in [left_leg, right_leg]:
			if leg: # Tests leave them out.
				most = maxf(most, leg.seen[0])
		return most > 0.5

## Which of MODELS to use. Can change at any time.
var model := 0
var _task: MediaPipePoseLandmarker


func _init() -> void:
	interval_ms = MIN_INTERVAL_MS


func _model() -> String:
	return "res://tracking/pose_landmarker_%s.task" % MODELS[model]


func _open_task(options: MediaPipeTaskBaseOptions) -> bool:
	_task = MediaPipePoseLandmarker.new() # A used one keeps its old model.
	return _task.initialize(options, MediaPipeVisionTask.RUNNING_MODE_VIDEO, 1, 0.5, 0.5, 0.5, false)


func _publish(result: Variant) -> void:
	tracked.emit(result)


func _detect(input: MediaPipeImage, ms: int) -> Variant:
	var result: MediaPipePoseLandmarkerResult = _task.detect_video(input, ms)
	if result == null or result.pose_landmarks.is_empty() or result.pose_world_landmarks.is_empty():
		return null
	var on_image: Array = result.pose_landmarks[0].landmarks
	var in_space: Array = result.pose_world_landmarks[0].landmarks
	var body := Body.new()
	body.ms = ms
	body.left = _arm(LEFT, on_image, in_space)
	body.right = _arm(RIGHT, on_image, in_space)
	for pair in [[body.left, LEFT], [body.right, RIGHT]]:
		pair[0].shoulder = in_widths(on_image[pair[1][0]], _aspect)
		pair[0].elbow = in_widths(on_image[pair[1][1]], _aspect)
		pair[0].wrist = in_widths(on_image[pair[1][2]], _aspect)
		pair[0].shoulder_seen = _seen(on_image[pair[1][0]])
		pair[0].wrist_seen = _seen(on_image[pair[1][2]])
	body.shoulders = _point(in_space[LEFT[0]]) - _point(in_space[RIGHT[0]])
	body.shoulders_seen = minf(_seen(on_image[LEFT[0]]), _seen(on_image[RIGHT[0]]))
	body.left_leg = _leg(LEFT_LEG, on_image, in_space)
	body.right_leg = _leg(RIGHT_LEG, on_image, in_space)
	_measure(body, on_image, in_space)
	body.points = _points(on_image)
	if body.points:
		for landmark in on_image:
			body.points_seen.append(_seen(landmark))
	return body


func _measure(body: Body, on_image: Array, in_space: Array) -> void:
	var at := func(i: int) -> Vector3: return _point(in_space[i])
	var shoulders: Vector3 = (at.call(LEFT[0]) + at.call(RIGHT[0])) / 2.0
	var hips: Vector3 = (at.call(LEFT_LEG[0]) + at.call(RIGHT_LEG[0])) / 2.0
	var ears: Vector3 = (at.call(EARS[0]) + at.call(EARS[1])) / 2.0
	var eyes: Vector3 = (at.call(EYES[0]) + at.call(EYES[1])) / 2.0
	body.hips = at.call(LEFT_LEG[0]) - at.call(RIGHT_LEG[0])
	body.spine = shoulders - hips
	body.eyes = (Vector2(on_image[EYES[0]].x, on_image[EYES[0]].y) + Vector2(on_image[EYES[1]].x, on_image[EYES[1]].y)) / 2.0
	body.head_seen = minf(_seen(on_image[EYES[0]]), _seen(on_image[EYES[1]]))
	var across: Vector3 = at.call(EARS[0]) - at.call(EARS[1])
	var ahead: Vector3 = at.call(NOSE) - ears
	var up := atan2(ahead.y, Vector2(ahead.x, ahead.z).length()) + NOSE_DROP
	body.head_turn = Quaternion(Vector3.UP, atan2(-across.z, across.x)) * Quaternion(Vector3.RIGHT, -up) \
			* Quaternion(Vector3.BACK, atan2(across.y, Vector2(across.x, across.z).length()))
	if up > LOOKS_DOWN:
		body.neck = _neck(on_image, in_space)
	# Compare the same lines on the picture and in space: across the trunk, and
	# down to the ankles if they are in view, so that the feet fit too.
	var pairs := [[LEFT[0], RIGHT[0]], [LEFT[0], RIGHT_LEG[0]], [RIGHT[0], LEFT_LEG[0]]]
	if minf(body.left_leg.seen[1], body.right_leg.seen[1]) > 0.5:
		pairs.append_array([[LEFT[0], LEFT_LEG[2]], [RIGHT[0], RIGHT_LEG[2]]])
	var on_picture := 0.0
	var real := 0.0
	for pair in pairs:
		on_picture += in_widths(on_image[pair[0]], _aspect).distance_to(in_widths(on_image[pair[1]], _aspect)) / _aspect
		var line: Vector3 = at.call(pair[0]) - at.call(pair[1])
		real += Vector2(line.x, line.y).length()
	body.scale = on_picture / maxf(real, 0.05)
	body.metre = body.scale * _aspect
	body.height = eyes.distance_to(shoulders) + body.spine.length()
	for leg in [LEFT_LEG, RIGHT_LEG]:
		body.height += (at.call(leg[0]).distance_to(at.call(leg[1])) + at.call(leg[1]).distance_to(at.call(leg[2]))) / 2.0


## From between the shoulders to between the ears, in shoulder widths, or 0 if not in view.
func _neck(on_image: Array, in_space: Array) -> float:
	for i: int in EARS + [LEFT[0], RIGHT[0]]:
		if _seen(on_image[i]) < 0.5:
			return 0.0
	var at := func(i: int) -> Vector2: return in_widths(on_image[i], _aspect)
	var across: Vector2 = at.call(LEFT[0]) - at.call(RIGHT[0])
	var line := _point(in_space[LEFT[0]]) - _point(in_space[RIGHT[0]])
	# Turning away makes the shoulders look narrower, but not the neck shorter.
	var shown := Vector2(line.x, line.y).length() / maxf(line.length(), 0.01)
	if shown < 0.6 or across.length() < 0.01:
		return 0.0
	var up: Vector2 = (at.call(LEFT[0]) + at.call(RIGHT[0]) - at.call(EARS[0]) - at.call(EARS[1])) / 2.0
	# Square to the shoulders, so that leaning sideways changes nothing.
	return absf(up.cross(across.normalized())) / across.length() * shown


static func _leg(joints: Array, on_image: Array, in_space: Array) -> Leg:
	var leg := Leg.new()
	var certain := 1.0
	for part in [[0, 1], [1, 2], [3, 4]]: # Thigh, shin, and sole from heel to toes.
		var from: int = joints[part[0]]
		var to: int = joints[part[1]]
		leg.directions.append((_point(in_space[to]) - _point(in_space[from])).normalized())
		certain = minf(certain, minf(_seen(on_image[from]), _seen(on_image[to])))
		leg.seen.append(certain)
	return leg


static func _arm(joints: Array, on_image: Array, in_space: Array) -> Arm:
	var arm := Arm.new()
	var shoulder := _point(in_space[joints[0]])
	var elbow := _point(in_space[joints[1]])
	var wrist := _point(in_space[joints[2]])
	arm.upper = (elbow - shoulder).normalized()
	arm.lower = (wrist - elbow).normalized()
	arm.upper_length = shoulder.distance_to(elbow)
	arm.lower_length = elbow.distance_to(wrist)
	arm.upper_seen = minf(_seen(on_image[joints[0]]), _seen(on_image[joints[1]]))
	arm.lower_seen = minf(arm.upper_seen, _seen(on_image[joints[2]]))
	return arm


## Where a landmark is on the image, with the same scale in both directions.
static func in_widths(landmark: MediaPipeNormalizedLandmark, aspect: float) -> Vector2:
	return Vector2(landmark.x, landmark.y * aspect)


## MediaPipe has +Y down and +Z away from the camera.
static func _point(landmark: MediaPipeLandmark) -> Vector3:
	return Vector3(landmark.x, -landmark.y, -landmark.z)


## MediaPipe also guesses joints outside the picture. Those do not count.
static func _seen(landmark: MediaPipeNormalizedLandmark) -> float:
	var inside := Rect2(0, 0, 1, 1).grow(0.03).has_point(Vector2(landmark.x, landmark.y))
	return landmark.visibility if inside else 0.0
