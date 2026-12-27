class_name HandPose
extends RefCounted
## Turns one hand of a character, and curls its fingers, like the user's. Fingers
## are copied as bend angles, so that errors in tracking still give a hand that
## looks possible.

const SPEED := 16.0
const RELAX_SPEED := 5.0
## Tracking often misses a moving hand for a moment. Hold it for that long.
const HOLD := 0.35
## MediaPipe's numbers for each finger's four joints, from the palm outwards.
const FINGERS := {"Index": [5, 6, 7, 8], "Middle": [9, 10, 11, 12], "Ring": [13, 14, 15, 16], "Little": [17, 18, 19, 20]}
const THUMB := [1, 2, 3, 4]
const PARTS := ["Proximal", "Intermediate", "Distal"]
const THUMB_PARTS := ["Metacarpal", "Proximal", "Distal"]
## A relaxed finger: how far it is spread, then the bend of its three joints.
const RELAXED := Vector4(0, 0.25, 0.35, 0.2)
const MAX_SPREAD := deg_to_rad(20)
const MAX_BEND := deg_to_rad(100)
const MAX_THUMB := deg_to_rad(65)

## The hand's rotation from its rest pose, in model space.
var turn := Quaternion.IDENTITY
## From 0, hanging relaxed, to 1, following the user.
var weight := 0.0
var fingers := {} # Name -> Vector4, as in RELAXED.

var _skeleton: Skeleton3D
var _side: float
var _rest: Basis # Axes of the hand at rest; see _axes().
var _bones := {} # Name -> Array of bones, -1 where missing.
var _goal_turn := Quaternion.IDENTITY
var _goal_fingers := {}
var _thumb: Array[Vector3] = [] # Directions, along the axes of the hand.
var _goal_thumb: Array[Vector3] = []
var _rest_thumb: Array[Vector3] = []
var _age := INF


func _init(skeleton: Skeleton3D, side: String) -> void:
	_skeleton = skeleton
	_side = 1.0 if side == "Left" else -1.0
	for finger in FINGERS:
		_bones[finger] = PARTS.map(func(part: String) -> int: return skeleton.find_bone(side + finger + part))
		fingers[finger] = RELAXED
		_goal_fingers[finger] = RELAXED
	_bones.Thumb = THUMB_PARTS.map(func(part: String) -> int: return skeleton.find_bone(side + "Thumb" + part))
	var hand := _at(skeleton.find_bone(side + "Hand"))
	if _bones.Index[0] >= 0 and _bones.Middle[0] >= 0 and _bones.Little[0] >= 0:
		_rest = _axes(hand, _at(_bones.Index[0]), _at(_bones.Middle[0]), _at(_bones.Little[0]))
	else: # No finger bones: assume the standard pose, palms down.
		var along := (hand - _at(skeleton.find_bone(side + "LowerArm"))).normalized()
		_rest = _axes(hand, hand + along + Vector3.BACK, hand + along, hand + along - Vector3.BACK)
	if not -1 in _bones.Thumb:
		var a := (_at(_bones.Thumb[1]) - _at(_bones.Thumb[0])).normalized()
		var b := (_at(_bones.Thumb[2]) - _at(_bones.Thumb[1])).normalized()
		for direction in [a, b, b]: # Nothing marks the tip of the last bone.
			_rest_thumb.append(_rest.inverse() * direction)
	_thumb = _rest_thumb.duplicate()
	_goal_thumb = _rest_thumb.duplicate()


func follow(hand: HandTracker.Hand) -> void:
	_age = 0.0
	var joints := hand.joints
	var axes := _axes(joints[0], joints[5], joints[9], joints[17])
	_goal_turn = (axes * _rest.inverse()).get_rotation_quaternion()
	for finger in FINGERS:
		var bones: Array[Vector3] = _directions(joints, FINGERS[finger], axes)
		# Along the hand's axes: X across it, Y out of the palm, Z to the fingertips.
		_goal_fingers[finger] = Vector4(
				clampf(atan2(bones[0].x, maxf(bones[0].z, 0.3)), -MAX_SPREAD, MAX_SPREAD) * maxf(bones[0].z, 0.0),
				clampf(atan2(bones[0].y, bones[0].z), -0.3, MAX_BEND),
				minf(bones[0].angle_to(bones[1]), MAX_BEND),
				minf(bones[1].angle_to(bones[2]), MAX_BEND))
	if _rest_thumb:
		_goal_thumb = _directions(joints, THUMB, axes)


func update(delta: float, seen: bool) -> void:
	_age += delta
	var following := seen and _age < HOLD
	weight = move_toward(weight, float(following), RELAX_SPEED * delta)
	var blend := 1.0 - exp(-SPEED * delta)
	turn = turn.slerp(_goal_turn, blend) if weight > 0.0 else _goal_turn
	for finger in FINGERS:
		fingers[finger] = fingers[finger].lerp(RELAXED.lerp(_goal_fingers[finger], weight), blend)
	for i in _thumb.size():
		_thumb[i] = BodyPose.toward(_thumb[i], BodyPose.toward(_rest_thumb[i], _goal_thumb[i], weight), blend)


## Poses the fingers, given the hand's rotation from its rest pose.
func pose(body: BodyPose, hand_turn: Quaternion) -> void:
	for finger in FINGERS:
		var amount: Vector4 = fingers[finger]
		var spread := Quaternion(_rest.y, amount.x)
		var bend := 0.0
		for i in 3:
			bend += amount[i + 1]
			if _bones[finger][i] >= 0:
				# Turning around X by a negative angle bends Z towards Y, the palm.
				body.turn_bone(_bones[finger][i], hand_turn * spread * Quaternion(_rest.x, -bend))
	for i in _thumb.size():
		var from := _rest * _rest_thumb[i]
		var swing := Quaternion(from, (_rest * _thumb[i]).normalized())
		if swing.get_angle() > MAX_THUMB:
			swing = Quaternion.IDENTITY.slerp(swing, MAX_THUMB / swing.get_angle())
		body.turn_bone(_bones.Thumb[i], hand_turn * swing)


func _at(bone: int) -> Vector3:
	return _skeleton.get_bone_global_rest(bone).origin


## The axes of a hand: X across it, Y out of the palm, Z towards the fingers.
func _axes(wrist: Vector3, index: Vector3, middle: Vector3, little: Vector3) -> Basis:
	var z := (middle - wrist).normalized()
	var y := (z.cross(index - little) * _side).normalized()
	return Basis(y.cross(z), y, z)


static func _directions(joints: PackedVector3Array, chain: Array, axes: Basis) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 3:
		out.append(axes.inverse() * (joints[chain[i + 1]] - joints[chain[i]]).normalized())
	return out
