class_name ClipStore
## The videos and photos that this app has saved to the phone's gallery.

const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


## Newest first. Each has `uri`, `kind` ("video" or "photo"), `taken` (seconds since
## 1970) and `seconds`.
static func list() -> Array:
	if not Engine.has_singleton(VideoRecorder.PLUGIN):
		return []
	var found: Variant = JSON.parse_string(_plugin().listClips())
	return found if found is Array else []


# These return an empty string, or what went wrong.

## Opens it in the phone's own player, because Godot cannot play MP4 files.
static func open(uri: String) -> String:
	return _plugin().openClip(uri)


static func share(uri: String) -> String:
	return _plugin().shareClip(uri)


static func delete(uri: String) -> String:
	return _plugin().deleteClip(uri)


## Such as "27 Dec, 14:05".
static func title(clip: Dictionary) -> String:
	var bias: int = Time.get_time_zone_from_system().bias
	var time := Time.get_datetime_dict_from_unix_time(int(clip.taken) + bias * 60)
	return "%d %s, %02d:%02d" % [time.day, MONTHS[time.month - 1], time.hour, time.minute]


## Such as "Video, 0:20".
static func length(clip: Dictionary) -> String:
	var seconds := roundi(clip.seconds)
	return "Photo" if clip.kind == "photo" else "Video, %d:%02d" % [seconds / 60, seconds % 60]


static func _plugin() -> Object:
	return Engine.get_singleton(VideoRecorder.PLUGIN)
