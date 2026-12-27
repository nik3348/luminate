class_name FakeRecorder
extends Object
## Stands in for the Android add-on in tests on the desktop.

signal finished(error: String)

const SAVING := 0.4 # Seconds.

var saving := SAVING

var calls: Array[String] = []
## What every method that can fail answers.
var error := ""
## How many frames came, and the part and texture of the last one.
var frames := 0
var crop := Rect2()
var late_ms := 0
var drawn := 0
var photo := PackedByteArray()
var clips: Array[Dictionary] = []


func start(_width: int, _height: int, late: int) -> String:
	late_ms = late
	calls.append("start")
	return error


## Like the real one, it says so only when the file is ready.
func stop() -> void:
	calls.append("stop")
	await Engine.get_main_loop().create_timer(saving).timeout
	finished.emit("")


func frame(texture: int, left: float, top: float, right: float, bottom: float) -> void:
	frames += 1
	crop = Rect2(left, top, right - left, bottom - top)
	drawn = texture


func requestPixels(_texture: int, _width: int, _height: int) -> bool:
	return false


func takePixels() -> PackedByteArray:
	return PackedByteArray()


func savePhoto(jpeg: PackedByteArray) -> String:
	calls.append("savePhoto")
	photo = jpeg
	return error


func listClips() -> String:
	return JSON.stringify(clips)


func openClip(uri: String) -> String:
	calls.append("openClip " + uri)
	return error


func shareClip(uri: String) -> String:
	calls.append("shareClip " + uri)
	return error


func deleteClip(uri: String) -> String:
	calls.append("deleteClip " + uri)
	clips = clips.filter(func(clip: Dictionary) -> bool: return clip.uri != uri)
	return error
