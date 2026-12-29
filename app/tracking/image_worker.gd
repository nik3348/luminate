class_name ImageWorker
extends Node
## Runs a MediaPipe task on camera images, on its own thread with the blocking
## call, so results never arrive on one of MediaPipe's threads. Face and body
## tracking extend this.

## How long the last image took.
var detect_ms := 0.0
## How old it was when its result was ready. CameraView.HOLD_MS should not be much less.
var age_ms := 0
## When the image of the last result was taken.
var result_ms := 0
## Whether results also hold all landmarks, for TrackingOverlay.
var keep_points := false
## The least time between two images, for is_due().
var interval_ms := 0
var _last_ms := 0 # When the last image came.
## Height of the current image divided by its width. For the thread only.
var _aspect := 1.0
var _thread := Thread.new()
var _wake := Semaphore.new()
var _mutex := Mutex.new()
var _image: Image
var _image_ms := 0 # When it was taken.
var _quit := false


func _ready() -> void:
	_thread.start(_run)


func _exit_tree() -> void:
	_mutex.lock()
	_quit = true
	_mutex.unlock()
	_wake.post()
	_thread.wait_to_finish()


## Whether it is time for another image.
func is_due() -> bool:
	return Time.get_ticks_msec() - _last_ms >= interval_ms


## Queues an upright image, taken at `ms`, which must not be used afterwards. It replaces one
## that is still waiting, so results always come from the newest image.
func submit(image: Image, ms: int) -> void:
	_last_ms = Time.get_ticks_msec()
	_mutex.lock()
	var waiting := _image != null
	_image = image
	_image_ms = ms
	_mutex.unlock()
	if not waiting:
		_wake.post()


## Where landmarks are, as fractions of the whole image, of which `part` was searched. Empty
## unless they are wanted.
func _points(landmarks: Array, part := Rect2(0, 0, 1, 1)) -> PackedVector2Array:
	var points := PackedVector2Array()
	if keep_points:
		for landmark: MediaPipeNormalizedLandmark in landmarks:
			points.append(part.position + Vector2(landmark.x, landmark.y) * part.size)
	return points


## Prepares the task, on the thread. Returns whether that worked.
func _open_task(_options: MediaPipeTaskBaseOptions) -> bool:
	return false


## Path of the model file. If it changes, the task is opened again before the next image.
func _model() -> String:
	return ""


## Changes an image before detection, on the thread.
func _prepare(image: Image) -> Image:
	return image


## Finds something in an image that was taken at `_ms`, on the thread. Null means it is not there.
func _detect(_input: MediaPipeImage, _ms: int) -> Variant:
	return null


## Hands over a result, on the main thread.
func _publish(_result: Variant) -> void:
	pass


func _open(model: String) -> bool:
	var options := MediaPipeTaskBaseOptions.new()
	options.delegate = MediaPipeTaskBaseOptions.DELEGATE_CPU
	options.model_asset_buffer = FileAccess.get_file_as_bytes(model)
	if _open_task(options):
		return true
	push_error("Tracking could not start: " + model)
	return false


func _run() -> void:
	var model := _model()
	if not _open(model):
		return
	var last_ms := -1
	while true:
		_wake.wait()
		_mutex.lock()
		var image := _image
		var image_ms := _image_ms
		_image = null
		var stop := _quit
		_mutex.unlock()
		if stop:
			return
		if model != _model():
			model = _model()
			if not _open(model):
				return
		image = _prepare(image)
		image.convert(Image.FORMAT_RGB8)
		_aspect = float(image.get_height()) / image.get_width()
		var input := MediaPipeImage.new()
		input.set_image(image)
		var started := Time.get_ticks_usec()
		# MediaPipe requires timestamps that always increase.
		last_ms = maxi(last_ms + 1, image_ms)
		var result: Variant = _detect(input, last_ms)
		_finish.call_deferred(result, (Time.get_ticks_usec() - started) / 1000.0, image_ms)


func _finish(result: Variant, ms: float, image_ms: int) -> void:
	detect_ms = ms
	age_ms = Time.get_ticks_msec() - image_ms
	result_ms = image_ms
	_publish(result)
