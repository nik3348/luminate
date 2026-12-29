class_name AvatarView
extends SubViewportContainer
## Draws the VRM character on a transparent layer above the camera, with its
## eyes over the user's eyes and its head turned the same way.

## The character is seen from as far away as the user is, or things that come closer would
## not grow like the user's. But not from closer than this, in centimetres: like a selfie at
## arm's length, that would make its nose large and its ears small.
const CLOSEST := 45.0
## Shoulders are further away than the eyes, in centimetres.
const SHOULDERS_BEHIND := 5.0
## A hand's distance follows from its size, to about a fifth. That is good enough up to the
## first distance of the user, and useless from the second.
const HANDS_SURE := 90.0
const HANDS_UNSURE := 150.0
## How long the user's distance still counts when a hand covers their face.
const DISTANCE_HOLD := 2.0
## Real-world centimetres that the gap between the character's eyes covers.
## Human eyes are about 6.3 cm apart; more makes the character's head larger.
const EYE_GAP_CM := 8.0
## A person's height from eyes to ankles. A character is drawn no taller, because
## many have eyes close together, and going by those alone made them far too large.
const HEIGHT_CM := 150.0
## A nudge up to the first, in centimetres, fits the character to the user, so the
## hands stay on theirs. From the second on, it is somewhere else, hands included.
const HANDS_STAY := 25.0
const HANDS_GO := 45.0
const POSE_SPEED := 20.0
## That smoothing arrives this many milliseconds late, so the head aims for where it is on the
## picture that much later than the one shown.
const POSE_MS := roundi(1000.0 / POSE_SPEED)
## How long to keep the last expression when the face is lost, before relaxing
## and placing the head from the body instead.
const FACE_HOLD := 0.3
## How fast the character changes between fitting the face and the whole body.
const FIT_SPEED := 1.2
const LIGHT_SPEED := 2.0
## With neither a face nor a body in the picture for this many seconds, the character fades
## out, in so many seconds, and comes back faster.
const ALONE := 1.0
const FADE_OUT := 0.3
const FADE_IN := 0.15
## A character that was just chosen shows itself for this long, also when nobody is there.
const SHOWCASE := 3.0

## The user's own adjustments. `nudge` is in centimetres at the user's face, so
## it keeps its place on them as they move closer or further away. Full-body shots
## have their own: a small drag there is many centimetres, far too many up close.
var nudge := Vector2.ZERO
var nudge_whole := Vector2.ZERO
## The camera picture, as fractions of this view. The character's eyes stay in it.
var picture := Rect2(0, 0, 1, 1)
var size_factor := 1.0
## The room's light, from RoomLight. The character changes to it gradually.
var light := Color.WHITE
## When the camera picture on screen was taken. While it is 0, the newest result counts.
var shown_ms := 0

var model: Node3D
var skeleton: Skeleton3D
var expressions: Expressions
var gaze: Gaze
var brows := Brows.new()
var body_pose: BodyPose
var _viewport := SubViewport.new()
var _camera := Camera3D.new()
var _head := -1
var _eyes := Vector3.ZERO # Midpoint between the eyes at rest, from the head bone.
var _eye_gap := 0.06
var _scores := {}
var _face_age := INF
# What tracking said last. Before it says anything, someone may be there.
var _no_face := false
var _no_body := false
var _alone := 0.0 # For how many seconds nobody has been there.
var _distance := 0.0 # Of the user's face, in centimetres.
# Metres of the character's world that the screen covers when it is as tall as the
# user, and how far that is used instead of fitting the face.
var _goal_fit := 0.0
var _fit := 0.0
var _fit_weight := 0.0
var _image_rect := Rect2()
var _view_height := 1.0 # What the screen shows from top to bottom, at a distance of 1.
var _height := 1.4 # From the eyes to the ankles.
var _heads: Array[Head] = [] # The latest, oldest first.
# Where the head should be, and the smoothed value now shown.
var _goal_screen := Vector2(0.5, 0.45)
var _goal_span := 100.0 # Centimetres covered by the height of the screen.
var _goal_turn := Quaternion.IDENTITY
var _screen := _goal_screen
var _span := _goal_span
var _turn := _goal_turn


## Where the head is on one camera picture.
class Head:
	var ms := 0
	var screen: Vector2
	var span: float
	var turn: Quaternion
	var scores := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	stretch = true
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 20, 0)
	_viewport.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.6
	_viewport.add_child(world)
	_camera.projection = Camera3D.PROJECTION_FRUSTUM
	_camera.near = 0.05
	_viewport.add_child(_camera)


## Shows a character in place of the current one. Returns false, and changes
## nothing, if it lacks what the app needs.
func show_model(new_model: Node3D) -> bool:
	var skeletons := new_model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty() or skeletons[0].find_bone("Head") < 0:
		return false
	if model:
		model.queue_free()
	model = new_model
	_viewport.add_child(model)
	skeleton = skeletons[0]
	_head = skeleton.find_bone("Head")
	expressions = Expressions.new(model)
	gaze = Gaze.new(skeleton, model.get_meta("eye_limits", {}))
	_find_eyes()
	body_pose = BodyPose.new(skeleton)
	body_pose.point_at = _point_at
	_alone = ALONE - SHOWCASE
	var foot := skeleton.find_bone("LeftFoot")
	if foot >= 0:
		_height = absf(skeleton.get_bone_global_rest(_head).origin.y + _eyes.y - skeleton.get_bone_global_rest(foot).origin.y)
	print("character is %.0f cm from eyes to ankles, eyes %.1f cm apart: %.2f of the size its eyes suggest" % [
			_height * 100.0, _eye_gap * 100.0, minf(1.0, _eye_gap / EYE_GAP_CM * HEIGHT_CM / _height)])
	return true


## Shows no character.
func clear() -> void:
	if model:
		model.queue_free()
	model = null
	skeleton = null
	expressions = null
	gaze = null
	body_pose = null
	_heads.clear()


## Follows a tracked face. `image_rect` is where the camera image is on screen.
## With no face, the body places the head. With no body either, the character
## holds its last pose with a neutral expression, and soon leaves.
func follow(face: FaceTracker.Face, image_rect: Rect2) -> void:
	_no_face = face == null
	if face == null or image_rect.size.y <= 0.0:
		return
	_face_age = 0.0
	_distance = face.distance
	_found_head(face.ms, (image_rect.position + face.eyes * image_rect.size) / size,
			2.0 * face.distance * tan(deg_to_rad(FaceTracker.FOV) / 2.0) * size.y / image_rect.size.y, face.rotation, face.shapes)


func _found_head(ms: int, screen: Vector2, span: float, turn: Quaternion, scores := {}) -> void:
	if model == null: # Nothing would take them out of the list.
		return
	if _heads and ms < _heads[-1].ms: # The body's and the face's results can cross.
		return
	var head := Head.new()
	head.ms = ms
	head.screen = screen
	head.span = span
	head.turn = turn
	head.scores = scores
	_heads.append(head)


## Aims for the head on the picture that is shown, between the two nearest results.
func _aim_head() -> void:
	if _heads.is_empty():
		return
	var ms := shown_ms + POSE_MS if shown_ms else _heads[-1].ms
	while _heads.size() > 1 and _heads[1].ms <= ms:
		_heads.pop_front()
	var from := _heads[0]
	var to := _heads[mini(1, _heads.size() - 1)]
	var part := clampf(inverse_lerp(from.ms, to.ms, ms), 0.0, 1.0) if to.ms > from.ms else 0.0
	_goal_screen = from.screen.lerp(to.screen, part)
	_goal_span = lerpf(from.span, to.span, part)
	_goal_turn = from.turn.slerp(to.turn, part)
	_scores = (from if part < 0.5 else to).scores


## Follows a tracked body. Null means that none was found.
func follow_body(body: BodyTracker.Body, image_rect: Rect2) -> void:
	_no_body = body == null or not body.is_seen()
	if body_pose == null:
		return
	body_pose.follow(body)
	if body == null or image_rect.size.y <= 0.0:
		return
	_image_rect = image_rect
	var metre := body.scale * image_rect.size.y / size.y # In screen heights.
	if body_pose.legs.is_whole():
		_goal_fit = _height / maxf(body.height * metre, 0.01)
		if _fit_weight == 0.0:
			_fit = _goal_fit
	if _face_age > FACE_HOLD and body.head_seen > 0.5:
		_found_head(body.ms, (image_rect.position + body.eyes * image_rect.size) / size, 100.0 / maxf(metre, 0.01), body.head_turn)


## Follows the tracked hands, an array of HandTracker.Hand.
func follow_hands(hands: Array) -> void:
	if body_pose == null:
		return
	for hand: HandTracker.Hand in hands:
		if hand.metre > 0.0 and _face_age < DISTANCE_HOLD and _image_rect.has_area():
			var away := 100.0 * _image_rect.size.y / _image_rect.size.x / (2.0 * _half_view() * hand.metre)
			hand.ahead = (_distance + SHOULDERS_BEHIND - away) / 100.0
			hand.trust = 1.0 - smoothstep(HANDS_SURE, HANDS_UNSURE, _distance)
	body_pose.follow_hands(hands)


## Half the height of what the phone's camera sees, at a distance of 1.
static func _half_view() -> float:
	return tan(deg_to_rad(FaceTracker.FOV) / 2.0)


## Moves the character by a distance in this view's own pixels.
func drag(pixels: Vector2) -> void:
	if model == null:
		return
	if body_pose and body_pose.legs.is_whole():
		nudge_whole = _keep_inside(nudge_whole + pixels / size.y * _span)
	else:
		nudge = _keep_inside(nudge + pixels / size.y * _span)


## Which of the two nudges is in use.
func nudge_name() -> String:
	return "nudge_whole" if body_pose and body_pose.legs.is_whole() else "nudge"


## Whether the user has clearly moved or resized the character.
func is_moved() -> bool:
	return model != null and (get(nudge_name()).length() > 1.0 or not is_equal_approx(size_factor, 1.0))


## Shortens a nudge that would move the character's eyes out of the picture.
func _keep_inside(wanted: Vector2) -> Vector2:
	var centimetre := Vector2(size.y / size.x, 1.0) / _span # As fractions of this view.
	return ((_screen + wanted * centimetre).clamp(picture.position, picture.end) - _screen) / centimetre


## Fades the character out when nobody is there, and in again. Not with `modulate`, which is
## the light's.
func _come_and_go(delta: float) -> void:
	_alone = _alone + delta if _no_face and _no_body else 0.0
	var here := _alone < ALONE
	if not visible and here and shown_ms and _heads and _heads[0].ms > shown_ms:
		return # Tracking is ahead of the picture on screen, where nobody is yet.
	self_modulate.a = move_toward(self_modulate.a, float(here), delta / (FADE_IN if here else FADE_OUT))
	if visible and self_modulate.a == 0.0:
		_heads.clear() # Or it would come back on its way from there.
	visible = self_modulate.a > 0.0 # Hidden, it is not drawn at all.


func _process(delta: float) -> void:
	if model == null:
		return
	var was_away := not visible
	_come_and_go(delta)
	# Tints the drawn layer, because some materials ignore lights.
	modulate = modulate.lerp(light, 1.0 - exp(-LIGHT_SPEED * delta))
	_aim_head()
	body_pose.shown_ms = shown_ms
	_face_age += delta
	if _face_age > FACE_HOLD:
		_scores = {}
	var blend := 1.0 if was_away else 1.0 - exp(-POSE_SPEED * delta)
	_fit = lerpf(_fit, _goal_fit, 1.0 if was_away else 1.0 - exp(-5.0 * delta))
	_fit_weight = move_toward(_fit_weight, float(body_pose.legs.is_whole()), 1.0 if was_away else FIT_SPEED * delta)
	_screen = _screen.lerp(_goal_screen, blend)
	_span = lerpf(_span, _goal_span, blend)
	_turn = _turn.slerp(_goal_turn, blend)
	gaze.update(_scores, _distance, delta)
	var sure := 1.0 - smoothstep(Gaze.SURE, Gaze.UNSURE, _distance)
	brows.update(_scores, sure, delta)
	expressions.update(_scores, delta, gaze.look, brows.lift, sure)
	body_pose.update(delta, _place) # The arms need to know where everything is drawn.


func _place() -> void:
	body_pose.turn_bone(_head, _turn)
	# Move the camera, not the character, so that its eyes land on `_screen` plus the
	# user's nudge.
	var whole := smoothstep(0.0, 1.0, _fit_weight)
	var world_span := lerpf(_span * maxf(_eye_gap / EYE_GAP_CM, _height / HEIGHT_CM), _fit, whole) / size_factor
	var eyes := skeleton.global_transform * (skeleton.get_bone_global_pose(_head).origin + _turn * _eyes)
	# From the middle of the picture, where the phone's camera points, not of the screen.
	var middle := picture.get_center()
	var place := Vector2((_screen.x - middle.x) * size.x / size.y, _screen.y - middle.y) + _keep_inside(nudge.lerp(nudge_whole, whole)) / _span
	var offset := Vector2(place.x, -place.y) * world_span
	var away := _span * maxf(picture.size.y, 0.1) / (2.0 * _half_view()) # The user, in centimetres.
	# Without the user's own size setting, which only zooms.
	var centimetre := world_span * size_factor / _span
	var distance := maxf(away, CLOSEST) * centimetre
	body_pose.metre = centimetre * 100.0
	_view_height = world_span / distance
	_camera.size = _view_height * _camera.near
	_camera.frustum_offset = Vector2((0.5 - middle.x) * size.x / size.y, middle.y - 0.5) * _camera.size
	_camera.position = eyes + Vector3(-offset.x, -offset.y, distance)


## The point of the skeleton's space that is drawn at `spot`, in widths of the camera
## picture. `depth` is its Z.
func _point_at(spot: Vector2, depth: float) -> Vector3:
	var whole := smoothstep(0.0, 1.0, _fit_weight)
	var moved := _keep_inside(nudge.lerp(nudge_whole, whole))
	moved *= smoothstep(HANDS_STAY, HANDS_GO, moved.length())
	var pixels := _image_rect.position + spot * _image_rect.size.x + moved / _span * size.y
	var from := skeleton.global_transform.affine_inverse() * _camera.position
	var middle := picture.get_center() * size
	var ray := Vector3((pixels.x - middle.x) / size.y, (middle.y - pixels.y) / size.y, -1.0 / _view_height)
	ray = skeleton.global_transform.basis.inverse() * ray
	return from + ray * (depth - from.z) / ray.z


## Measures the eyes from the eye bones, or else from what the blinks move.
func _find_eyes() -> void:
	var sides: Array[Vector3] = []
	for bone in ["LeftEye", "RightEye"]:
		var index := skeleton.find_bone(bone)
		if index >= 0:
			sides.append(skeleton.get_bone_global_rest(index).origin)
	if sides.size() < 2:
		sides.clear()
		for expression in ["blinkLeft", "blinkRight"]:
			var center: Variant = _center_of(expressions.shapes_of(expression))
			if center != null:
				sides.append(center)
	if sides.size() < 2 or sides[0].distance_to(sides[1]) < 0.005:
		push_warning("Could not find the character's eyes; guessing.")
		_eye_gap = 0.06
		_eyes = Vector3(0, 0.06, 0.05)
		return
	_eye_gap = sides[0].distance_to(sides[1])
	_eyes = (sides[0] + sides[1]) / 2.0 - skeleton.get_bone_global_rest(_head).origin


## The middle of the vertices that a set of face shapes moves, or null.
func _center_of(shapes: Array) -> Variant:
	var box: Variant = null
	for target in shapes:
		var mesh: ArrayMesh = target[0].mesh
		var relative := mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
		for surface in mesh.get_surface_count():
			var base: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			var moved: PackedVector3Array = mesh.surface_get_blend_shape_arrays(surface)[target[1]][Mesh.ARRAY_VERTEX]
			for i in base.size():
				var shift := moved[i] if relative else moved[i] - base[i]
				if shift.length() > 0.001:
					box = AABB(base[i], Vector3.ZERO) if box == null else box.expand(base[i])
	return null if box == null else box.get_center()
