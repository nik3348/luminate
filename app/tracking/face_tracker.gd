class_name FaceTracker
extends ImageWorker
## Finds the face in camera images with MediaPipe, through the GDMP plugin.

## Emitted on the main thread. Null means no face was found.
signal tracked(face: Face)

## Vertical field of view that MediaPipe assumes when it estimates distance.
const FOV := 63.0
## The face has to fill enough of the image to be found. If the user stands
## further back, only this many metres of the image around the head are used.
const ZOOM := 0.65
const WHOLE := Rect2(0, 0, 1, 1)
const RIGHT_EYE_OUTER := 33
const LEFT_EYE_OUTER := 263

class Face:
	var ms := 0 # When its picture was taken.
	## Midpoint between the eyes, as a fraction of the image size.
	var eyes: Vector2
	## Estimated distance from the camera in centimetres.
	var distance: float
	## Head rotation: +Y up, +Z towards the camera, identity when facing it.
	var rotation: Quaternion
	## MediaPipe expression scores from 0 to 1, by name, such as "jawOpen".
	var shapes: Dictionary
	## All landmarks as fractions of the picture's size, if ImageWorker.keep_points is on.
	var points: PackedVector2Array

var _task := MediaPipeFaceLandmarker.new()
var _region := WHOLE # Part of the image to search, as a fraction of its size.
var _used := WHOLE # The one now in use. For the thread only.


## Points the tracker at the head of a tracked body.
func aim(body: BodyTracker.Body) -> void:
	if body == null or body.head_seen < 0.5:
		_region = WHOLE
		return
	var side := body.scale * ZOOM
	if side > (0.7 if _region == WHOLE else 0.8):
		_region = WHOLE
		return
	# Moving the region interrupts tracking for a moment, so only when needed.
	var centre := _region.get_center()
	var off := (body.eyes - centre).abs()
	if _region == WHOLE or maxf(off.x, off.y) > _region.size.y * 0.2 or absf(side / _region.size.y - 1.0) > 0.3:
		side = clampf(side, 0.1, 1.0)
		_region = Rect2(body.eyes - Vector2(side, side) / 2.0, Vector2(side, side)).intersection(WHOLE)


func submit(image: Image, ms: int) -> void:
	image.set_meta("region", _region)
	super(image, ms)


func _prepare(image: Image) -> Image:
	var part: Rect2 = image.get_meta("region")
	var pixels := Rect2i(part.position * Vector2(image.get_size()), part.size * Vector2(image.get_size()))
	if part == WHOLE or pixels.size.x < 32 or pixels.size.y < 32:
		_used = WHOLE
		return image
	_used = Rect2(Vector2(pixels.position) / Vector2(image.get_size()), Vector2(pixels.size) / Vector2(image.get_size()))
	return image.get_region(pixels)


func _model() -> String:
	return "res://tracking/face_landmarker.task"


func _open_task(options: MediaPipeTaskBaseOptions) -> bool:
	return _task.initialize(options, MediaPipeVisionTask.RUNNING_MODE_VIDEO, 1, 0.5, 0.5, 0.5, true, true)


func _detect(input: MediaPipeImage, ms: int) -> Variant:
	var face := _read(_task.detect_video(input, ms))
	if face:
		face.ms = ms
	return face


func _publish(result: Variant) -> void:
	tracked.emit(result)


func _read(result: MediaPipeFaceLandmarkerResult) -> Face:
	if result == null or result.face_landmarks.is_empty():
		return null
	var matrices := result.facial_transformation_matrixes
	if matrices.is_empty() or result.face_blendshapes.is_empty():
		return null
	var face := Face.new()
	var points: Array = result.face_landmarks[0].landmarks
	face.points = _points(points, _used)
	var a = points[RIGHT_EYE_OUTER]
	var b = points[LEFT_EYE_OUTER]
	face.eyes = _used.position + Vector2(a.x + b.x, a.y + b.y) / 2.0 * _used.size
	# GDMP fills the Projection by rows, so each "column" here is a matrix row.
	var m: Projection = matrices[0]
	# MediaPipe takes its image for the whole view, so zooming looks like nearness.
	face.distance = absf(m.z.w) / _used.size.y
	face.rotation = Basis(Vector3(m.x.x, m.y.x, m.z.x), Vector3(m.x.y, m.y.y, m.z.y),
			Vector3(m.x.z, m.y.z, m.z.z)).orthonormalized().get_rotation_quaternion()
	for category in result.face_blendshapes[0].categories:
		face.shapes[category.category_name] = category.score
	if _used != WHOLE: # Too far away to tell the eyes apart, which causes false winks.
		var blink := minf(face.shapes.eyeBlinkLeft, face.shapes.eyeBlinkRight)
		face.shapes.eyeBlinkLeft = blink
		face.shapes.eyeBlinkRight = blink
	return face
