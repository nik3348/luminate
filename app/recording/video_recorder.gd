class_name VideoRecorder
extends Node
## Records a viewport and the microphone to a video in the phone's gallery.
## The work is done by the Android add-on in recorder_plugin/. An iOS version
## would provide the same methods and signal.

## The recording has ended. `error` is empty if the video was saved.
signal finished(error: String)

const PLUGIN := "LuminateRecorder"
const WIDTH := 1080

var recording := false
## Whether the last video is still being written.
var saving := false
var seconds := 0.0
var _plugin: Object
var _source: SubViewport
var _crop := Rect2(0, 0, 1, 1)


func _ready() -> void:
	if Engine.has_singleton(PLUGIN):
		_plugin = Engine.get_singleton(PLUGIN)
		_plugin.connect("finished", _on_finished)
	RenderingServer.frame_post_draw.connect(_on_drawn)


## Checks the add-on and asks for the microphone, before a countdown for example.
## Returns an empty string, or what is wrong.
func prepare() -> String:
	if _plugin == null:
		return "Recording only works on Android."
	if not await Permissions.ask(get_tree(), "RECORD_AUDIO"):
		return "Microphone permission denied. Allow it in Settings > Apps > Luminate."
	return ""


## Records the part of `source` inside `area`, which is in its pixels. Returns
## an empty string, or what went wrong. Call prepare() first,
## and not while `saving`: the end of the last video would end this one.
func start(source: SubViewport, area: Rect2) -> String:
	_source = source
	_crop = Rect2(area.position / Vector2(source.size), area.size / Vector2(source.size))
	# Video encoders need even sizes; multiples of 16 are the safest.
	var height := roundi(WIDTH * area.size.y / area.size.x / 16.0) * 16
	var error: String = _plugin.start(WIDTH, height, CameraView.HOLD_MS)
	recording = error.is_empty()
	seconds = 0.0
	return error


func stop() -> void:
	if recording:
		recording = false
		saving = true
		_plugin.stop()


func _process(delta: float) -> void:
	if recording:
		seconds += delta


func _on_drawn() -> void:
	if not recording:
		return
	var texture := RenderingServer.viewport_get_texture(_source.get_viewport_rid())
	_plugin.frame(RenderingServer.texture_get_native_handle(texture),
			_crop.position.x, _crop.position.y, _crop.end.x, _crop.end.y)


func _on_finished(error: String) -> void:
	recording = false # Leaving the app also ends a recording.
	saving = false
	finished.emit(error)
