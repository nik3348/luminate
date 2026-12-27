class_name RoomLight
## Works out how bright and what colour a room's light is from the camera picture, as a
## colour to multiply the character with. White is a well-lit room with white light.

const INTERVAL_MS := 500
const COLUMNS := 18
const ROWS := 32
## Brightness that light things, such as walls, have in a well-lit room.
const LIT := 0.68
const DARKEST := 0.45
## How strongly brightness and colour are copied. In full they would copy the room's paint
## and furniture too, not only its light.
const BRIGHTNESS := 0.7
const COLOUR := 0.6
const MOST_COLOUR := 0.18
## Pixels this bright are lamps or windows, which hide their colour.
const GLARE := 0.97
## Pixels more colourful than this have a colour of their own.
const COLOURFUL := 0.5


static func measure(image: Image) -> Color:
	var brightness := PackedFloat32Array()
	var sum := Vector3.ZERO
	for row in ROWS:
		for column in COLUMNS:
			var pixel := image.get_pixel(int((column + 0.5) * image.get_width() / COLUMNS), int((row + 0.5) * image.get_height() / ROWS))
			var value := pixel.get_luminance()
			if maxf(pixel.r, maxf(pixel.g, pixel.b)) >= GLARE:
				continue
			brightness.append(value)
			if pixel.s < COLOURFUL:
				sum += Vector3(pixel.r, pixel.g, pixel.b)
	if brightness.size() < COLUMNS * ROWS / 10: # Glare everywhere.
		return Color.WHITE
	# The lighter things show the light. Dark ones say more about themselves.
	brightness.sort()
	var light := brightness[brightness.size() * 4 / 5]
	var level := clampf(pow(light / LIT, BRIGHTNESS), DARKEST, 1.0)
	var tint := Vector3.ONE
	var middle := (sum.x + sum.y + sum.z) / 3.0
	if middle > 1.0: # Else there is hardly anything to judge by.
		tint = (Vector3.ONE + (sum / middle - Vector3.ONE) * COLOUR).clampf(1.0 - MOST_COLOUR, 1.0 + MOST_COLOUR)
	tint *= level
	return Color(minf(tint.x, 1.0), minf(tint.y, 1.0), minf(tint.z, 1.0))
