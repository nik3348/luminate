class_name ImageReader
## Copies a viewport's picture to the CPU. Godot's own way makes the whole app
## wait for the graphics chip, about 30 ms when the phone has slowed it down, so
## on Android the add-on in recorder_plugin/ does it without waiting.

const PLUGIN := "LuminateRecorder"
const MAX_WAIT := 20 # Frames.


## Call it when the viewport has just been drawn. Returns null if it failed.
static func read(viewport: SubViewport) -> Image:
	if not Engine.has_singleton(PLUGIN):
		return viewport.get_texture().get_image()
	var plugin := Engine.get_singleton(PLUGIN)
	var size := viewport.size
	var texture := RenderingServer.viewport_get_texture(viewport.get_viewport_rid())
	if not plugin.requestPixels(RenderingServer.texture_get_native_handle(texture), size.x, size.y):
		return viewport.get_texture().get_image()
	for i in MAX_WAIT:
		await RenderingServer.frame_post_draw
		var pixels: PackedByteArray = plugin.takePixels()
		if pixels.size() == size.x * size.y * 4:
			var image := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, pixels)
			return image
	return null
