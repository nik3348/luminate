class_name Look
## The app's colours, icons and button styles. Yellow marks what is on or chosen, and red
## is only for recording and deleting.

const NIGHT := Color("14172b")
const RAISED := Color("272b47")
const INK := Color("eef0f8")
const MUTED := Color("9aa1c0")
const LAMP := Color("ffd166")
const RED := Color("f0404c")
## Smallest comfortable height of something to tap.
const TOUCH := 84


static func icon(name: String) -> Texture2D:
	return load("res://icons/%s.svg" % name)


static func box(color: Color, radius: int, margin := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


## Colours a button's text and icon alike.
static func tint(button: Button, color: Color) -> void:
	for state in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		button.add_theme_color_override("font%s_color" % state, color)
		button.add_theme_color_override("icon%s_color" % (state if state else "_normal"), color)
	for kind in ["font", "icon"]:
		button.add_theme_color_override(kind + "_disabled_color", Color(color, 0.25))


## Without a box, except while it is pressed.
static func plain(button: Button, picture := "", size := 48) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(TOUCH, TOUCH)
	button.add_theme_font_size_override("font_size", 32)
	button.add_theme_constant_override("icon_max_width", size)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if picture:
		button.icon = icon(picture)
	for state in ["normal", "hover", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", box(Color(1, 1, 1, 0.1), 20))
	tint(button, INK)


## The one thing to do on a page.
static func primary(button: Button, text: String) -> void:
	plain(button)
	button.text = text
	button.custom_minimum_size.y = 104
	for state in ["normal", "hover"]:
		button.add_theme_stylebox_override(state, box(LAMP, 52))
	button.add_theme_stylebox_override("pressed", box(LAMP.darkened(0.2), 52))
	button.add_theme_stylebox_override("disabled", box(RAISED, 52))
	tint(button, NIGHT)
	button.add_theme_color_override("font_disabled_color", MUTED)
