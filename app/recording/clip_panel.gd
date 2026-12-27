class_name ClipPanel
extends ScreenPanel
## Lists the app's videos and photos, to watch, share or delete.

const MOST := 50
## Seconds in which a second tap on Delete counts.
const SURE := 3.0


func _ready() -> void:
	title = "My clips and photos"
	super()


func refresh() -> void:
	_clear()
	var clips := ClipStore.list().slice(0, MOST)
	message.text = "" if clips else "Nothing recorded yet."
	for clip: Dictionary in clips:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		rows.add_child(row)
		var watch := _button(ClipStore.title(clip), Color(1, 1, 1, 0.14), func() -> void: _report(ClipStore.open(clip.uri)))
		watch.alignment = HORIZONTAL_ALIGNMENT_LEFT
		watch.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(watch)
		var share := _button("Share", Color(0.2, 0.42, 0.85), func() -> void: _report(ClipStore.share(clip.uri)))
		share.size_flags_horizontal = SIZE_SHRINK_END
		row.add_child(share)
		var delete := _button("Delete", Color(0.6, 0.08, 0.12, 0.8), Callable())
		delete.custom_minimum_size.x = 136 # Fits both texts.
		delete.size_flags_horizontal = SIZE_SHRINK_END
		delete.pressed.connect(_delete.bind(delete, clip.uri))
		row.add_child(delete)


func _delete(button: Button, uri: String) -> void:
	if button.text == "Sure?":
		var error := ClipStore.delete(uri)
		refresh()
		_report(error, false)
		return
	button.text = "Sure?"
	await get_tree().create_timer(SURE).timeout
	if is_instance_valid(button):
		button.text = "Delete"


## Shows what went wrong, if anything, with a fresh list: the clip may be gone.
func _report(error: String, stale := true) -> void:
	if error:
		if stale:
			refresh()
		message.text = error
