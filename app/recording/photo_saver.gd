class_name PhotoSaver
## Saves what a video would show to the phone's gallery, as a photo.


## `area` is the part of the stage to save, in its pixels. Returns an empty string,
## or what went wrong.
static func save(stage: SubViewport, area: Rect2) -> String:
	if not Engine.has_singleton(VideoRecorder.PLUGIN):
		return "Photos only work on Android."
	await RenderingServer.frame_post_draw
	var image := stage.get_texture().get_image().get_region(Rect2i(area))
	image.convert(Image.FORMAT_RGB8)
	return Engine.get_singleton(VideoRecorder.PLUGIN).savePhoto(image.save_jpg_to_buffer(0.92))
