class_name Gaze
extends RefCounted
## Where the character looks. Turns MediaPipe's scores for both eyes into one direction,
## and turns the character's eye bones if it has them. Expressions does the same for
## characters that look with face shapes instead.

## Eyes that look straight ahead can still score 0.1 or 0.2, and few people reach 1.
const REST := 0.12
const FULL := 0.75
## Centimetres. Further away the scores drift, and tremble.
const SURE := 120.0
const UNSURE := 250.0
## How fast to follow, by how far off the character's eyes are: slowly when close, which
## hides trembling, and fast for a real glance.
const SLOW_SPEED := 4.0
const FAST_SPEED := 25.0

## Both eyes, from -1 to 1. +X is the character's left, +Y is up.
var look := Vector2.ZERO
var _skeleton: Skeleton3D
var _limits: Dictionary # In degrees; see VrmLoader.eye_limits().
var _bones: Array[int] = [] # Left and right, or empty.


func _init(skeleton: Skeleton3D, limits: Dictionary) -> void:
	_skeleton = skeleton
	_limits = limits
	if skeleton == null or limits.is_empty():
		return
	var bones: Array[int] = [skeleton.find_bone("LeftEye"), skeleton.find_bone("RightEye")]
	if bones.min() >= 0:
		_bones = bones


## Without scores, the eyes return to the middle. `distance` is the user's, in centimetres.
func update(scores: Dictionary, distance: float, delta: float) -> void:
	var left := _open(scores, "Left")
	var right := _open(scores, "Right")
	var goal := Vector2.ZERO
	if left + right > 0.0:
		goal = (left * _eye(scores, "Left", "Out", "In") + right * _eye(scores, "Right", "In", "Out")) / (left + right)
	goal = Vector2(_range(goal.x), _range(goal.y)) * (1.0 - smoothstep(SURE, UNSURE, distance))
	var speed := remap(clampf(look.distance_to(goal), 0.1, 0.4), 0.1, 0.4, SLOW_SPEED, FAST_SPEED)
	# The scores say "down" for closed eyes, so these keep their direction.
	look = look.lerp(goal, 1.0 - exp(-speed * maxf(left, right) * delta))
	if _bones:
		_turn(_bones[0], _limits.outer if look.x > 0.0 else _limits.inner)
		_turn(_bones[1], _limits.inner if look.x > 0.0 else _limits.outer)


## Turns an eye within the head, starting from the direction it has at rest.
func _turn(bone: int, sideways: float) -> void:
	var up: float = _limits.up if look.y > 0.0 else _limits.down
	var turn := Quaternion.from_euler(Vector3(-deg_to_rad(look.y * up), deg_to_rad(look.x * sideways), 0.0))
	var parent := _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(bone)).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(bone, parent.inverse() * turn * parent * _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())


## One eye's direction. `to_left` and `to_right` are what MediaPipe calls the character's
## left and right for this eye: away from the nose ("Out") or towards it ("In").
static func _eye(scores: Dictionary, eye: String, to_left: String, to_right: String) -> Vector2:
	return Vector2(scores.get("eyeLook" + to_left + eye, 0.0) - scores.get("eyeLook" + to_right + eye, 0.0),
			scores.get("eyeLookUp" + eye, 0.0) - scores.get("eyeLookDown" + eye, 0.0))


## How far to trust an eye: 1 while it is open, 0 once it is closed.
static func _open(scores: Dictionary, eye: String) -> float:
	return 1.0 - smoothstep(0.3, 0.5, scores.get("eyeBlink" + eye, 0.0))


static func _range(score: float) -> float:
	return signf(score) * clampf(inverse_lerp(REST, FULL, absf(score)), 0.0, 1.0)
