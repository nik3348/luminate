class_name LegPose
extends RefCounted
## Turns a character's hips and legs like the user's, by copying angles. Without
## a view of the user's legs, the character stands.

const RELAX_SPEED := 3.0
const MAX_TURN := deg_to_rad(75)
const MAX_TILT := deg_to_rad(20)
## Tilts of the foot, as a sine, that count as flat on the floor.
const FLAT := 0.45
const MAX_ANKLE := deg_to_rad(40)

class Leg:
	var is_left := true
	var bones: Array[int] = [] # Upper leg, lower leg, foot.
	var rest: Array[Vector3] = [] # Directions of the thigh, shin and sole.
	var now: Array[Vector3] = []
	var goal: Array[Vector3] = []
	var follow: Array[bool] = [false, false, false]
	var weight: Array[float] = [0.0, 0.0, 0.0]

## The hips' rotation from rest, in model space.
var turn := Quaternion.IDENTITY
var _hips := -1
var _legs: Array[Leg] = []
var _goal_turn := Quaternion.IDENTITY


func _init(skeleton: Skeleton3D) -> void:
	_hips = skeleton.find_bone("Hips")
	for side in ["Left", "Right"]:
		var leg := Leg.new()
		leg.is_left = side == "Left"
		for part in ["UpperLeg", "LowerLeg", "Foot"]:
			leg.bones.append(skeleton.find_bone(side + part))
		if -1 in leg.bones or _hips < 0:
			continue
		var joints := leg.bones.map(func(bone: int) -> Vector3: return skeleton.get_bone_global_rest(bone).origin)
		leg.rest = [(joints[1] - joints[0]).normalized(), (joints[2] - joints[1]).normalized(), Vector3.BACK]
		leg.now = leg.rest.duplicate()
		leg.goal = leg.rest.duplicate()
		_legs.append(leg)


## Whether both legs are in view down to the ankles.
func is_whole() -> bool:
	return _legs.size() == 2 and _legs.all(func(leg: Leg) -> bool: return leg.follow[1])


## Whether any leg is being followed.
func is_active() -> bool:
	return _legs.any(func(leg: Leg) -> bool: return leg.follow[0])


func follow(body: BodyTracker.Body) -> void:
	for leg in _legs:
		var data: BodyTracker.Leg = null
		if body:
			data = body.left_leg if leg.is_left else body.right_leg
		for i in 3:
			# A shin counts only below a thigh that does, and so on.
			leg.follow[i] = data != null and (i == 0 or leg.follow[i - 1]) and BodyPose.follows(leg.follow[i], data.seen[i])
			if leg.follow[i]:
				leg.goal[i] = data.directions[i]
				if i == 2: # Standing feet are often seen as pointing down a little.
					var tilt := leg.goal[i].y
					leg.goal[i].y = signf(tilt) * maxf(absf(tilt) - FLAT, 0.0)
					leg.goal[i] = leg.goal[i].normalized()
	if is_active():
		_goal_turn = BodyPose.facing(body.hips, MAX_TURN, MAX_TILT)
	else:
		_goal_turn = Quaternion.IDENTITY


func update(delta: float, pose: BodyPose) -> void:
	if _legs.is_empty():
		return
	turn = turn.slerp(_goal_turn, 1.0 - exp(-BodyPose.pace(turn.angle_to(_goal_turn)) * delta))
	pose.turn_bone(_hips, turn)
	for leg in _legs:
		var chain := turn
		for i in 3:
			leg.weight[i] = move_toward(leg.weight[i], float(leg.follow[i]), RELAX_SPEED * delta)
			# A part that is out of view stays in line with the one above it.
			var idle := chain * leg.rest[i]
			var goal := BodyPose.toward(idle, leg.goal[i], leg.weight[i])
			var blend := 1.0 - exp(-BodyPose.pace(leg.now[i].angle_to(goal)) * delta)
			leg.now[i] = BodyPose.toward(leg.now[i], goal, blend)
			var bend := Quaternion(idle.normalized(), leg.now[i])
			if i == 2 and bend.get_angle() > MAX_ANKLE:
				bend = Quaternion.IDENTITY.slerp(bend, MAX_ANKLE / bend.get_angle())
			chain = bend * chain
			pose.turn_bone(leg.bones[i], chain)


func describe() -> String:
	var parts := PackedStringArray()
	for leg in _legs:
		parts.append("%s %d/3" % ["left" if leg.is_left else "right", leg.follow.count(true)])
	return ", ".join(parts)
