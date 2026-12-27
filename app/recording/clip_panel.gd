class_name ClipPanel
extends ScreenPanel
## Lists the app's videos and photos, to watch, share or delete.

const MOST := 50


func _ready() -> void:
	title = "Clips and photos"
	super()


func refresh() -> void:
	_clear()
	var clips := ClipStore.list().slice(0, MOST)
	message.text = "" if clips else "Nothing recorded yet."
	for clip: Dictionary in clips:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 0)
		rows.add_child(line)
		var watch := ListRow.new(ClipStore.title(clip), ClipStore.length(clip))
		watch.pressed.connect(func() -> void: _report(ClipStore.open(clip.uri)))
		line.add_child(watch)
		line.add_child(_small("share", func() -> void: _report(ClipStore.share(clip.uri))))
		line.add_child(_delete_button(func() -> void:
			var error := ClipStore.delete(clip.uri)
			refresh()
			_report(error, false)))


## Shows what went wrong, if anything, with a fresh list: the clip may be gone.
func _report(error: String, stale := true) -> void:
	if error:
		if stale:
			refresh()
		message.text = error
