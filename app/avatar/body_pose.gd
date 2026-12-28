class_name BodyPose
extends RefCounted
## Turns a character's body and arms like the user's; LegPose does the legs. It copies angles, not
## positions, because their proportions differ. What the camera cannot see
## relaxes.

const ARM_SPEED := 14.0
## For how far a hand is in front, which trembles more than its place on the picture.
const DEPTH_SPEED := 9.0
## How quickly a hand glides to where it should be. It has momentum, so that uneven results
## do not make it jerk.
const GLIDE := 20.0
## Smaller movements of the body model's wrist than this are only its shaking.
const SHAKING := 0.015
## Further than a wrist can move between two results: the model took something else.
const JUMP := 0.3
## Picture widths a second at which a wrist is in a hurry.
const HURRY := 0.3
## A wrist's speed is taken from its places during this time, in seconds: the time between
## only two is too uneven.
const SPEED_TIME := 0.1
## Gliding arrives this many milliseconds late, so the hand is sent to where it is on the
## picture that much later than the one shown. That picture is usually known already, because
## the camera's are held back. If not, the hand's speed tells, for at most so many seconds.
## Slower than SLOW, in picture widths a second, that fades out.
const GLIDE_MS := roundi(2000.0 / GLIDE)
const LONGEST_LEAD := 0.17
const SLOW := Vector2(0.05, 0.4)
## Never further than this, in picture widths: a hand can stop at any moment.
const MOST_AHEAD := 0.12
const TORSO_SPEED := 8.0
## How fast an arm changes between following and hanging relaxed.
const RELAX_SPEED := 6.0
## Certainty at which a part starts and stops being followed.
const START := 0.65
const STOP := 0.4
## Furthest from a wrist, in picture widths, that a hand can belong to it.
const HAND_REACH := 0.25
## What it costs, in picture widths, when a hand looks like the other one.
const WRONG_SIDE := 0.2
## And what a hand gains for being where this arm's hand was last found.
const SAME_HAND := 0.05
## Two hands that are closer than so many hand lengths are one hand, found twice: the hand
## model does that when it moves fast. If they are a left and a right one, they may be folded.
const TWICE := 1.0
const TWICE_FOLDED := 0.4
## A person's hand, from the wrist to the middle knuckle, in metres.
const HAND := 0.1
## How long an arm that is lost keeps its pose. Tracking misses arms now and then.
const ARM_HOLD := 0.5
## A person's upper arm and forearm in metres, for arms whose elbow is out of view.
const UPPER_ARM := 0.28
const FOREARM := 0.25
## How far in front of the shoulder the hand of such an arm is, if it can be.
const AHEAD := 0.2
## Hands are kept at least this far in front of the shoulder when their size decides,
## because it can be a fifth wrong, and they must not end up in the body.
const NEAREST := 0.08
## How much of its depth an arm that is too short keeps, if only the body model gave it.
const DEPTH_KEPT := 0.7
## And what it keeps in any case, in arm lengths.
const LEAST_DEPTH := 0.4
const MAX_WRIST_BEND := deg_to_rad(75)
const MAX_TURN := deg_to_rad(45)
const MAX_LEAN := deg_to_rad(25)
## The body model's depth is rough, so small bends of the back are ignored.
const BEND_IGNORED := deg_to_rad(10)
## How far a relaxed arm hangs down from horizontal.
const HANG := deg_to_rad(70)
## The same for one that passes the side on its way behind the back.
const PASSING := deg_to_rad(80)
## How far a full shrug raises the shoulders, in shoulder widths, and turns their bones at most.
const SHRUG := 0.15
const MAX_SHRUG := deg_to_rad(35)

## A hand behind the back is not found, and the body model then guesses it in front. It is
## believed to be behind after so many looks for it in vain and so many seconds, while the arm
## looks like that; see _looks_behind(). It comes back when it is found so many times, or when
## its arm does not look like that for so many seconds: a single result is often wrong.
const LOOKS := 4
const LOST := 0.45
const SIGHTS := 2
const DOUBT := 0.6
## Where such a hand goes: how far from the middle to the shoulder, and how far behind the
## hips, in shoulder widths. One hand is behind the other, or they would be in each other.
const BEHIND_ASIDE := 0.3
const BEHIND_DEPTH := 0.42
const BEHIND_APART := 0.12
## How fast an arm goes there, round the side of the body, and comes back.
const BEHIND_SPEED := 3.0
const RETURN_SPEED := 4.0

class Limb:
	var upper_bone := -1
	var lower_bone := -1
	var hand_bone := -1
	var side := 1.0 # 1 for left, -1 for right.
	var shoulder_bone := -1 # Characters may lack it.
	var shrug := 0.0 # How far a full shrug turns it.
	var upper: Vector3
	var lower: Vector3
	var goal_upper: Vector3
	var goal_lower: Vector3
	var follow_upper := false
	var follow_lower := false
	var weight_upper := 0.0
	var weight_lower := 0.0
	# On the picture, in widths of it.
	var wrist: Vector2 # Where the body model puts it.
	var found: Vector2 # Where the hand model last found it, moved along with `wrist`.
	# As the hand model said it, and where the body model put the wrist on that picture.
	var found_wrist: Vector2
	var found_knuckle: Vector2
	var found_from: Vector2
	var trail: Array[Vector3] = [] # The latest wrists of the body model, with their times.
	var hurries := false
	var velocity: Vector2 # In picture widths a second; less when it slows down.
	var speed := 0.0 # The same, without that.
	var spot_speed: Vector2 # Of the drawn hand.
	var knuckle_speed: Vector2
	var shoulder: Vector2
	var metre := 0.0
	# What the tracker is certain of.
	var saw_upper := false
	var saw_lower := false
	var saw_shoulder := false
	var saw_wrist := false
	# Whether each part's direction is known, and for how long it has not been.
	var knows_upper := false
	var knows_lower := false
	var upper_age := INF
	var lower_age := INF
	# Seconds since a hand was last found for it.
	var hand_age := INF
	# Where the wrist and the middle knuckle should be drawn, in widths of the
	# picture, and the smoothed values in use.
	var goal_spot: Vector2
	var goal_knuckle: Vector2
	var spot: Vector2
	var knuckle: Vector2
	var to_knuckle: Vector3 # From the wrist, at rest.
	var palm: Vector3 # The same, as last posed.
	# How far the hand is in front of the shoulder in metres, going by its size, and how far
	# to believe that: as last found, and smoothed.
	var goal_ahead := 0.0
	var goal_trust := 0.0
	var ahead := 0.0
	var trust := 0.0
	var short_of := 0.0 # The depth it cannot reach.
	var roll := 0.0 # Of the hand around the forearm.
	var hand: HandPose
	# Hands behind the back.
	var missed := 0 # How often in a row its hand was looked for in vain.
	var behind := false
	var sights := 0 # How often it was found since, if it was behind.
	var doubt := 0.0 # For how long its arm has not looked like it.
	var back: Vector3 # From the shoulder to the place for the hand, at rest.
	var weight_behind := 0.0

## Gives the point of the character's world that is drawn at a place on the picture,
## in widths of it, at a depth. Set by AvatarView; without it, arms copy angles only.
var point_at := Callable()
## When the camera picture on screen was taken. AvatarView keeps it up to date; while it is 0,
## hands go to where they were last found.
var shown_ms := 0
## How long the user's metre is in the character's world. Set by AvatarView too.
var metre := 1.0

var _skeleton: Skeleton3D
var legs: LegPose
var shrug := Shrug.new()
var _torso_bones: Array[int] = []
var _limbs: Array[Limb] = []
var _follow_torso := false
var _goal_torso := Quaternion.IDENTITY
var _torso := Quaternion.IDENTITY


func _init(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	legs = LegPose.new(skeleton)
	for name in ["Spine", "Chest", "UpperChest"]:
		if skeleton.find_bone(name) >= 0:
			_torso_bones.append(skeleton.find_bone(name))
	for side in ["Left", "Right"]:
		var limb := Limb.new()
		limb.side = 1.0 if side == "Left" else -1.0
		limb.upper_bone = skeleton.find_bone(side + "UpperArm")
		limb.lower_bone = skeleton.find_bone(side + "LowerArm")
		limb.hand_bone = skeleton.find_bone(side + "Hand")
		if limb.upper_bone < 0 or limb.lower_bone < 0 or limb.hand_bone < 0:
			continue
		limb.shoulder_bone = skeleton.find_bone(side + "Shoulder")
		limb.hand = HandPose.new(skeleton, side)
		var middle := skeleton.find_bone(side + "MiddleProximal")
		if middle >= 0:
			limb.to_knuckle = skeleton.get_bone_global_rest(middle).origin - skeleton.get_bone_global_rest(limb.hand_bone).origin
		limb.upper = _hanging(limb)
		limb.lower = limb.upper
		limb.goal_upper = limb.upper
		limb.goal_lower = limb.upper
		limb.back = _find_back(limb)
		_limbs.append(limb)
	_measure_shoulders()
	update(0.0)


## From a shoulder to where its hand goes behind the back.
func _find_back(limb: Limb) -> Vector3:
	var at := func(bone: int) -> Vector3: return _skeleton.get_bone_global_rest(bone).origin
	var shoulder: Vector3 = at.call(limb.upper_bone)
	var hips: Vector3 = at.call(maxi(_skeleton.find_bone("Hips"), 0))
	var waist: Vector3 = at.call(_torso_bones[0]) if _torso_bones else hips
	var half := absf(shoulder.x - hips.x)
	return Vector3(hips.x + limb.side * half * BEHIND_ASIDE, waist.y, hips.z - half * 2.0 * (BEHIND_DEPTH + (BEHIND_APART if limb.side > 0.0 else 0.0))) - shoulder


## Works out how far each shoulder bone turns to raise the shoulders by SHRUG.
func _measure_shoulders() -> void:
	if _limbs.size() < 2:
		return
	var at := func(bone: int) -> Vector3: return _skeleton.get_bone_global_rest(bone).origin
	var width: float = at.call(_limbs[0].upper_bone).distance_to(at.call(_limbs[1].upper_bone))
	for limb in _limbs:
		if limb.shoulder_bone >= 0:
			var length: float = at.call(limb.shoulder_bone).distance_to(at.call(limb.upper_bone))
			limb.shrug = minf(asin(minf(SHRUG * width / maxf(length, 0.001), 1.0)), MAX_SHRUG)


## Takes a new result from the tracker. Null means no body was found.
func follow(body: BodyTracker.Body) -> void:
	legs.follow(body)
	shrug.follow(body.neck if body else 0.0)
	_follow_torso = body != null and follows(_follow_torso, body.shoulders_seen)
	if _follow_torso:
		var whole := legs.is_whole()
		_goal_torso = facing(body.shoulders, LegPose.MAX_TURN if whole else MAX_TURN, MAX_LEAN)
		if whole: # Only then are the hips, and so the back, really in view.
			var bend := atan2(body.spine.z, body.spine.y)
			bend = signf(bend) * maxf(absf(bend) - BEND_IGNORED, 0.0)
			_goal_torso = Quaternion(Vector3.RIGHT, clampf(bend, deg_to_rad(-15), deg_to_rad(70))) * _goal_torso
	for limb in _limbs:
		var arm: BodyTracker.Arm = null
		if body:
			arm = body.left if limb.side > 0.0 else body.right
		limb.saw_upper = arm != null and follows(limb.saw_upper, arm.upper_seen)
		limb.saw_lower = limb.saw_upper and follows(limb.saw_lower, arm.lower_seen)
		limb.saw_shoulder = arm != null and follows(limb.saw_shoulder, arm.shoulder_seen)
		limb.saw_wrist = arm != null and follows(limb.saw_wrist, arm.wrist_seen)
		if arm:
			limb.shoulder = arm.shoulder
			limb.wrist = arm.wrist
			limb.metre = body.metre
		var maybe_behind := _judge_behind(limb, body)
		limb.knows_upper = false
		limb.knows_lower = false
		var has_hand := limb.hand_age < HandPose.HOLD
		_trace(limb, body.ms if body else 0)
		if limb.behind or (maybe_behind and not has_hand):
			# Stays where it was last seen, which is beside the body, until it is certain.
			limb.velocity = Vector2.ZERO
			limb.knows_upper = true
			limb.knows_lower = true
			continue
		if arm and not has_hand and _is_on_other(limb, arm):
			continue # The arm is lost, rather than at the other arm's hand.
		if has_hand:
			_carry(limb)
		if limb.saw_lower and not (has_hand and limb.saw_shoulder and _is_elsewhere(limb)):
			limb.goal_upper = arm.upper
			limb.goal_lower = arm.lower
			limb.knows_upper = true
			limb.knows_lower = true
		elif limb.saw_shoulder and has_hand:
			_reach_for(limb, limb.found)
		elif limb.saw_shoulder and limb.saw_wrist:
			_reach_for(limb, arm.wrist)
		elif limb.saw_upper:
			limb.goal_upper = arm.upper
			limb.knows_upper = true
		if limb.knows_lower and not has_hand: # The hand model is more exact.
			limb.goal_spot = limb.wrist
			limb.goal_knuckle = limb.wrist


## Decides whether a hand is behind the back. Returns whether it may be: then its arm looks
## like that, but its hand has not been missed for long enough.
func _judge_behind(limb: Limb, body: BodyTracker.Body) -> bool:
	var looks := body != null and _looks_behind(limb, body)
	if looks:
		limb.doubt = 0.0
	if limb.doubt > DOUBT:
		limb.behind = false
	elif looks and not limb.behind and limb.missed >= LOOKS and limb.hand_age > LOST:
		limb.behind = true
		limb.sights = 0
	return looks and limb.missed > 1 and not limb.hurries


## The other arm, or null.
func _other(limb: Limb) -> Limb:
	for one in _limbs:
		if one != limb:
			return one
	return null


## Whether a place on the picture is at the hand that was last found for the other arm.
func _is_at_others(limb: Limb, spot: Vector2, lengths: float) -> bool:
	var other := _other(limb)
	return other != null and other.hand_age < HandPose.HOLD \
			and minf(spot.distance_to(other.found), spot.distance_to(other.goal_knuckle)) < lengths * HAND * other.metre


## Whether the body model puts a hand that it cannot see at the other arm's, on the far side
## of the body. It often does. Hands that are folded in the middle are fine.
func _is_on_other(limb: Limb, arm: BodyTracker.Arm) -> bool:
	var other := _other(limb)
	if other == null or limb.missed < 2 or not _is_at_others(limb, arm.wrist, 1.5):
		return false
	var width := (other.shoulder.x - limb.shoulder.x) * -limb.side
	return (arm.wrist.x - limb.shoulder.x) * -limb.side > 0.6 * width


## Whether an arm looks as if its hand is behind the back. The limits are from photos: 13 of
## that, and others of folded arms, hands in pockets and hands in front. The body model's
## depth is no help, because it puts them all in front.
func _looks_behind(limb: Limb, body: BodyTracker.Body) -> bool:
	var arm := body.left if limb.side > 0.0 else body.right
	var other := body.right if limb.side > 0.0 else body.left
	var width := (body.left.shoulder.x - body.right.shoulder.x) # Negative for someone seen from behind.
	if width < 0.02 or not limb.saw_upper or arm.wrist_seen < 0.1:
		return false
	# From the shoulder, in shoulder widths: towards the other one, and down.
	var inwards := Vector2(-limb.side, 1.0) / width
	var elbow := (arm.elbow - arm.shoulder) * inwards
	var wrist := (arm.wrist - arm.shoulder) * inwards
	var across := (other.wrist.x - other.shoulder.x) * limb.side / width
	if limb.behind and _is_at_others(limb, arm.wrist, 2.0):
		return true # The guess for a hidden hand jumps to the one that can be seen.
	var slack := 0.15 if limb.behind else 0.0
	var partner := _other(limb)
	var other_behind := partner != null and partner.behind
	# A hand that is seen may move across the body, but does not make folded arms.
	var free := limb.behind and partner != null and partner.hand_age < HandPose.HOLD
	return absf(wrist.x) < 0.25 + slack and wrist.y < 1.35 + slack \
			and wrist.y > (0.3 if other_behind else 0.55 - slack) \
			and elbow.x < 0.05 and elbow.x < wrist.x and elbow.y > 0.3 \
			and wrist.distance_to(elbow) < (0.75 + slack) * elbow.length() \
			and (free or across < 0.45 + slack or other.wrist_seen < 0.1) # Or the arms are folded.


## Points an arm at a wrist on the picture, without knowing where the elbow is.
func _reach_for(limb: Limb, wrist: Vector2) -> void:
	var directions := reach(limb.shoulder, wrist, limb.metre, limb.side)
	limb.goal_upper = directions[0]
	limb.goal_lower = directions[1]
	limb.knows_upper = true
	limb.knows_lower = true


## Remembers where the body model saw a wrist lately.
func _trace(limb: Limb, ms: int) -> void:
	limb.hurries = false
	limb.velocity = Vector2.ZERO
	var before := limb.speed
	limb.speed = 0.0
	if not limb.saw_wrist:
		limb.trail.clear()
		return
	if limb.trail:
		var step := limb.wrist.distance_to(Vector2(limb.trail[-1].x, limb.trail[-1].y))
		if step > JUMP: # What was found before cannot be compared with this.
			limb.trail.clear()
			limb.found_wrist = limb.found
			limb.found_knuckle = limb.goal_knuckle
			limb.found_from = limb.wrist
	limb.trail.append(Vector3(limb.wrist.x, limb.wrist.y, ms))
	if limb.trail.size() > 8:
		limb.trail.pop_front()
	limb.velocity = _velocity(limb.trail)
	limb.speed = limb.velocity.length()
	limb.hurries = limb.speed > HURRY
	# A hand that slows down is about to stop, and must not shoot past.
	var slowing := pow(minf(limb.speed / maxf(before, 0.01), 1.0), 3.0)
	limb.velocity *= smoothstep(SLOW.x, SLOW.y, limb.speed) * slowing


## The speed that fits the latest places best, in picture widths a second.
static func _velocity(trail: Array[Vector3]) -> Vector2:
	var used := trail.filter(func(point: Vector3) -> bool: return trail[-1].z - point.z <= SPEED_TIME * 1000.0)
	if used.size() < 2:
		return Vector2.ZERO
	var middle := Vector3.ZERO
	for point: Vector3 in used:
		middle += point / used.size()
	var along := Vector2.ZERO
	var spread := 0.0
	for point: Vector3 in used:
		var off := point - middle
		along += Vector2(off.x, off.y) * off.z
		spread += off.z * off.z
	return along / spread * 1000.0 if spread > 0.0 else Vector2.ZERO


## Where the body model saw the wrist on the picture of that time.
static func _wrist_at(limb: Limb, ms: int) -> Vector2:
	if limb.trail.is_empty():
		return limb.wrist
	var later := limb.trail[-1]
	for i in range(limb.trail.size() - 1, -1, -1):
		var point := limb.trail[i]
		if point.z <= ms:
			var part := inverse_lerp(point.z, later.z, ms) if later.z > point.z else 0.0
			return Vector2(point.x, point.y).lerp(Vector2(later.x, later.y), clampf(part, 0.0, 1.0))
		later = point
	return Vector2(later.x, later.y)


## Moves a hand along with the body model's wrist since the picture it was found on. The
## hand model is more exact, but slower, and it loses a hand that is blurred by moving.
func _carry(limb: Limb) -> void:
	var moved := Vector2.ZERO
	if limb.trail and limb.found_wrist.distance_to(limb.found_from) < HAND_REACH:
		moved = _steady(limb.wrist - limb.found_from)
	limb.found = limb.found_wrist + moved
	limb.goal_spot = limb.found
	limb.goal_knuckle = limb.found_knuckle + moved


## A movement of the body model's wrist without its shaking.
static func _steady(moved: Vector2) -> Vector2:
	return moved * maxf(0.0, 1.0 - SHAKING / maxf(moved.length(), SHAKING))


## From where a hand was on the last result's picture to where it should be sent now.
func _since_result(limb: Limb) -> Vector2:
	if shown_ms == 0 or limb.trail.is_empty() or limb.behind:
		return Vector2.ZERO
	var late := shown_ms + GLIDE_MS - limb.trail[-1].z # Of that result, in milliseconds.
	if late < 0.0:
		return _steady(_wrist_at(limb, shown_ms + GLIDE_MS) - limb.wrist)
	return (limb.velocity * minf(late / 1000.0, LONGEST_LEAD)).limit_length(MOST_AHEAD)


## Whether an arm moves so fast that it should be looked for as often as possible.
func hurries() -> bool:
	return _limbs.any(func(limb: Limb) -> bool: return limb.hurries)


## Whether an arm's hand was found far from where the body model puts its wrist. The
## body model can be wrong while it sounds certain.
func _is_elsewhere(limb: Limb) -> bool:
	return limb.found.distance_to(limb.wrist) >= HAND_REACH


## Takes new hands from the tracker and gives each to the nearest wrist. A hand with
## no wrist near it goes to the arm of its own side, if that can reach it.
func follow_hands(hands: Array) -> void:
	var pairs := []
	for limb in _limbs:
		for hand: HandTracker.Hand in hands:
			if limb.hand_age > HandPose.HOLD and _is_at_others(limb, hand.wrist, 1.5) and hands.size() == 1:
				continue # It is still the other arm's, even if that is not in view just now.
			var distance := limb.wrist.distance_to(hand.wrist)
			var fits := hand.is_left == (limb.side > 0.0)
			if (limb.saw_lower or (limb.saw_shoulder and limb.saw_wrist)) and distance < HAND_REACH:
				# When the hands are close together, their shape decides.
				var known := limb.hand_age < HandPose.HOLD and limb.found.distance_to(hand.wrist) < 0.1
				pairs.append([distance + (0.0 if fits else WRONG_SIDE) - (SAME_HAND if known else 0.0), limb, hand])
			elif limb.saw_shoulder and fits \
					and limb.shoulder.distance_to(hand.wrist) < (UPPER_ARM + FOREARM) * 1.5 * limb.metre:
				pairs.append([HAND_REACH, limb, hand]) # After a wrist that is near.
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var taken := []
	for pair in pairs:
		if not pair[1] in taken and not pair[2] in taken and not taken.any(_is_twice.bind(pair[2])):
			if pair[1].behind: # One sighting may be a mistake.
				pair[1].sights += 1
				taken.append_array([pair[1], pair[2]])
				if pair[1].sights < SIGHTS:
					continue
			pair[1].hand.follow(pair[2])
			pair[1].hand_age = 0.0
			pair[1].missed = 0
			pair[1].behind = false
			pair[1].found_wrist = pair[2].wrist
			pair[1].goal_ahead = clampf(pair[2].ahead, NEAREST, UPPER_ARM + FOREARM)
			pair[1].goal_trust = pair[2].trust
			pair[1].found_knuckle = pair[2].knuckle
			pair[1].found_from = _wrist_at(pair[1], pair[2].ms)
			_carry(pair[1])
			if not pair[1].saw_lower or (pair[1].saw_shoulder and _is_elsewhere(pair[1])):
				_reach_for(pair[1], pair[1].found)
			taken.append_array([pair[1], pair[2]])
	for limb in _limbs:
		if limb not in taken:
			limb.missed += 1
			limb.sights = 0


## Whether something that was given out, an arm or a hand, is the same hand as this one.
static func _is_twice(taken: Variant, hand: HandTracker.Hand) -> bool:
	if taken is not HandTracker.Hand:
		return false
	var length := maxf(hand.wrist.distance_to(hand.knuckle), taken.wrist.distance_to(taken.knuckle))
	var apart := maxf(hand.wrist.distance_to(taken.wrist), hand.knuckle.distance_to(taken.knuckle))
	return apart < length * (TWICE if hand.is_left == taken.is_left else TWICE_FOLDED)


## Whether an arm is in view, so that looking for hands makes sense.
func wants_hands() -> bool:
	return _limbs.any(func(limb: Limb) -> bool: return limb.saw_lower or limb.saw_shoulder)


## `before_arms` is called when the torso is in place, but the arms are not yet.
func update(delta: float, before_arms := Callable()) -> void:
	legs.update(delta, self)
	_torso = _torso.slerp(_goal_torso if _follow_torso else Quaternion.IDENTITY, 1.0 - exp(-TORSO_SPEED * delta))
	for i in _torso_bones.size():
		turn_bone(_torso_bones[i], legs.turn.slerp(_torso, (i + 1.0) / _torso_bones.size()))
	shrug.update(delta)
	for limb in _limbs:
		if limb.shoulder_bone >= 0:
			turn_bone(limb.shoulder_bone, _torso * Quaternion(Vector3.BACK, limb.side * limb.shrug * shrug.lift))
	if before_arms:
		before_arms.call()
	var blend := 1.0 - exp(-ARM_SPEED * delta)
	for limb in _limbs:
		limb.upper_age = 0.0 if limb.knows_upper else limb.upper_age + delta
		limb.lower_age = 0.0 if limb.knows_lower else limb.lower_age + delta
		limb.hand_age += delta
		limb.doubt += delta
		limb.follow_upper = limb.upper_age < ARM_HOLD
		limb.follow_lower = limb.lower_age < ARM_HOLD
		limb.weight_upper = move_toward(limb.weight_upper, float(limb.follow_upper), RELAX_SPEED * delta)
		limb.weight_lower = move_toward(limb.weight_lower, float(limb.follow_lower), RELAX_SPEED * delta)
		var hanging := _torso * _hanging(limb)
		limb.upper = toward(limb.upper, toward(hanging, limb.goal_upper, limb.weight_upper), blend)
		# A forearm that is out of view continues the line of the upper arm.
		limb.lower = toward(limb.lower, toward(limb.upper, limb.goal_lower, limb.weight_lower), blend)
		limb.hand.update(delta, limb.follow_lower)
		var ahead := _since_result(limb)
		if limb.weight_lower > 0.0:
			var moved := glide(limb.spot, limb.spot_speed, limb.goal_spot + ahead, delta)
			limb.spot = moved[0]
			limb.spot_speed = moved[1]
			moved = glide(limb.knuckle, limb.knuckle_speed, limb.goal_knuckle + ahead, delta)
			limb.knuckle = moved[0]
			limb.knuckle_speed = moved[1]
		else:
			limb.spot = limb.goal_spot
			limb.knuckle = limb.goal_knuckle
			limb.spot_speed = Vector2.ZERO
			limb.knuckle_speed = Vector2.ZERO
		limb.ahead = lerpf(limb.ahead, limb.goal_ahead, 1.0 - exp(-DEPTH_SPEED * delta) if limb.trust > 0.0 else 1.0)
		limb.trust = lerpf(limb.trust, limb.goal_trust, blend)
		var directions: Array[Vector3] = [limb.upper, limb.lower]
		if point_at and limb.weight_lower > 0.0:
			directions = _land(limb)
		limb.weight_behind = move_toward(limb.weight_behind, float(limb.behind), (BEHIND_SPEED if limb.behind else RETURN_SPEED) * delta)
		if limb.weight_behind > 0.0:
			directions = _round_the_side(limb, directions, smoothstep(0.0, 1.0, limb.weight_behind) * 2.0)
		_pose(limb, directions[0], directions[1])


## Moves a point towards a goal like a damped spring: it has momentum, so it never jerks,
## and does not swing past. Returns its new place and speed.
static func glide(from: Vector2, speed: Vector2, goal: Vector2, delta: float) -> Array[Vector2]:
	var off := from - goal
	var push := (speed + GLIDE * off) * delta
	var left := exp(-GLIDE * delta)
	return [goal + (off + push) * left, (speed - GLIDE * push) * left]


## How many parts of the left and right arm are being followed, for the statistics.
func describe() -> String:
	var parts := PackedStringArray()
	for limb in _limbs:
		parts.append("%s %d/3%s" % ["left" if limb.side > 0.0 else "right", int(limb.follow_upper) + int(limb.follow_lower) + int(limb.hand.weight > 0.5), " behind" if limb.behind else ""])
	parts.append("shrug %.1f" % shrug.lift)
	return ", ".join(parts)


## Gives a bone a model-space rotation away from its rest pose, whatever its
## parents are doing.
func turn_bone(bone: int, turn: Quaternion) -> void:
	var wanted := turn * _skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
	var parent := _skeleton.get_bone_parent(bone)
	if parent >= 0:
		wanted = _skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion().inverse() * wanted
	_skeleton.set_bone_pose_rotation(bone, wanted)


## Bends an arm so that its hand is drawn over the user's hand. Copied angles alone
## miss it, because characters have other shoulders and arms than people. Keeps
## the copied depth, and the side to which the elbow points.
func _land(limb: Limb) -> Array[Vector3]:
	var shoulder := _skeleton.get_bone_global_pose(limb.upper_bone).origin
	var rest_elbow := _skeleton.get_bone_global_rest(limb.lower_bone).origin
	var a := rest_elbow.distance_to(_skeleton.get_bone_global_rest(limb.upper_bone).origin)
	var b := rest_elbow.distance_to(_skeleton.get_bone_global_rest(limb.hand_bone).origin)
	var copied := limb.upper * a + limb.lower * b
	# The size of the hand tells its distance better than the body model's guess.
	var trust := limb.trust * limb.hand.weight
	copied.z = lerpf(copied.z, limb.ahead * metre, trust)
	# The knuckles count once the hand is followed; until then the wrist does.
	var palm := limb.palm * limb.hand.weight
	var spot := limb.spot.lerp(limb.knuckle, limb.hand.weight)
	var longest := (a + b) * 0.999
	# Averaged, because an arm near its limit gives up a lot of depth for a small step aside.
	limb.short_of = lerpf(limb.short_of, copied.z - _reachable(shoulder + palm, spot, copied.z, longest, DEPTH_KEPT * (1.0 - trust)), 0.25)
	copied.z -= limb.short_of
	var to: Vector3 = point_at.call(spot, shoulder.z + copied.z + palm.z) - palm - shoulder
	var flat := Vector2(to.x, to.y).limit_length(sqrt(maxf(longest * longest - copied.z * copied.z, 0.0)))
	var ahead := sqrt(longest * longest - flat.length_squared())
	# Close to the shoulder, the hand goes further to the front instead of folding.
	var shortest := maxf((a + b) * 0.4, absf(a - b) * 1.1)
	var out := sqrt(maxf(shortest * shortest - flat.length_squared(), 0.0))
	to = Vector3(flat.x, flat.y, clampf(copied.z, -ahead, ahead))
	if to.z < out: # Gradually, or a hand behind the shoulder would jump to the front.
		to.z = lerpf(to.z, out, minf(out / shortest * 2.0, 1.0))
	# A straight arm shows no side; then the elbow points down, as in reach().
	var side := (limb.upper * a).slide(copied.normalized()).slide(to.normalized()) + Vector3(0.5 * limb.side, -1, -0.3).slide(to.normalized()) * a * 0.1
	var bent := _bend(a, b, to, side)
	return [toward(limb.upper, bent[0], limb.weight_lower), toward(limb.lower, bent[1], limb.weight_lower)]


## Directions of an upper arm and forearm of these lengths that end at `to`, from the
## shoulder, with the elbow towards `side`, which is square to that.
static func _bend(a: float, b: float, to: Vector3, side: Vector3) -> Array[Vector3]:
	var along := (a * a - b * b + to.length_squared()) / (2.0 * to.length())
	var aside := sqrt(maxf(a * a - along * along, 0.0))
	var elbow := to.normalized() * along + side.normalized() * aside
	return [elbow.normalized(), (to - elbow).normalized()]


## An arm on its way from `from` (0) to behind the back (2). Halfway it hangs at the side:
## the straight way would lead through the body.
func _round_the_side(limb: Limb, from: Array[Vector3], way: float) -> Array[Vector3]:
	var hanging := _torso * Vector3(cos(PASSING) * limb.side, -sin(PASSING), 0)
	if way < 1.0:
		return [toward(from[0], hanging, way), toward(from[1], hanging, way)]
	var elbow := _skeleton.get_bone_global_rest(limb.lower_bone).origin
	var a := elbow.distance_to(_skeleton.get_bone_global_rest(limb.upper_bone).origin)
	var b := elbow.distance_to(_skeleton.get_bone_global_rest(limb.hand_bone).origin)
	var to := limb.back.limit_length((a + b) * 0.98)
	to *= maxf(1.0, absf(a - b) * 1.1 / to.length())
	var bent := _bend(a, b, to, Vector3(limb.side, 0, -1).slide(to.normalized()))
	return [toward(hanging, _torso * bent[0], way - 1.0), toward(hanging, _torso * bent[1], way - 1.0)]


## The most depth, up to `depth`, at which an arm of this length gets to its place on the
## picture. An arm that is too short gives up some, but not all: that would push a hand on
## the belly into the body.
func _reachable(from: Vector3, spot: Vector2, depth: float, longest: float, kept: float) -> float:
	var least := maxf(depth * kept, minf(depth, longest * LEAST_DEPTH))
	var near: Vector3 = point_at.call(spot, from.z + depth) - from
	if near.length() <= longest or depth <= least:
		return depth
	var far: Vector3 = point_at.call(spot, from.z + least) - from
	# Everything in between is on the line of sight from the one to the other. Its nearest
	# point is the best there is if the arm reaches none of them.
	var line := near - far
	var low := clampf(-far.dot(line) / line.length_squared(), 0.0, 1.0)
	var high := 1.0
	for i in 8:
		var middle := (low + high) / 2.0
		if far.lerp(near, middle).length() <= longest:
			low = middle
		else:
			high = middle
	return lerpf(least, depth, low)


func _pose(limb: Limb, upper_arm: Vector3, forearm: Vector3) -> void:
	var shoulder := _skeleton.get_bone_global_rest(limb.upper_bone).origin
	var elbow := _skeleton.get_bone_global_rest(limb.lower_bone).origin
	var wrist := _skeleton.get_bone_global_rest(limb.hand_bone).origin
	var upper := _swing(_torso, elbow - shoulder, upper_arm)
	turn_bone(limb.upper_bone, upper)
	var lower := _swing(upper, wrist - elbow, forearm)
	# Until the hand itself is found, its roll is unknown. People mostly show
	# their palm when they raise a hand, so turn it to the camera. At rest it
	# faces down.
	var palm := lower * Vector3.DOWN
	var facing := Vector3.BACK.slide(forearm)
	var roll := 0.0
	if facing.length() > 0.1:
		roll = palm.signed_angle_to(facing, forearm) * smoothstep(0.25, 0.7, forearm.y) * smoothstep(0.1, 0.4, facing.length())
	var bend := Quaternion.IDENTITY
	if limb.hand.weight > 0.0:
		var seen := limb.hand.turn * lower.inverse()
		var seen_roll := _roll_of(seen, forearm)
		var seen_bend := seen * Quaternion(forearm, seen_roll).inverse()
		if seen_bend.get_angle() > PI:
			seen_bend = -seen_bend
		if seen_bend.get_angle() > MAX_WRIST_BEND:
			seen_bend = Quaternion.IDENTITY.slerp(seen_bend, MAX_WRIST_BEND / seen_bend.get_angle())
		# Keep turning the same way past half a turn, instead of jumping round.
		seen_roll = limb.roll + wrapf(seen_roll - limb.roll, -PI, PI)
		if absf(seen_roll) > PI * 1.15:
			seen_roll = wrapf(seen_roll, -PI, PI)
		roll = lerpf(roll, seen_roll, limb.hand.weight)
		bend = Quaternion.IDENTITY.slerp(seen_bend, limb.hand.weight)
	if limb.weight_behind > 0.5: # The palm faces away from the body.
		var away := (_torso * Vector3.FORWARD).slide(forearm)
		roll = lerp_angle(roll, palm.signed_angle_to(away, forearm), limb.weight_behind * 2.0 - 1.0)
	limb.roll = roll
	turn_bone(limb.lower_bone, Quaternion(forearm, roll / 2.0) * lower)
	var hand := bend * Quaternion(forearm, roll) * lower
	turn_bone(limb.hand_bone, hand)
	# _land() uses this for the next frame's forearm, which decides the palm again. Without
	# the average, a nearly straight arm could shake between two poses.
	limb.palm = limb.palm.lerp(hand * limb.to_knuckle, 0.5)
	limb.hand.pose(self, hand)


## How far a rotation rolls around `axis`.
static func _roll_of(turn: Quaternion, axis: Vector3) -> float:
	return wrapf(2.0 * atan2(Vector3(turn.x, turn.y, turn.z).dot(axis), turn.w), -PI, PI)


## The rotation of a body whose right-to-left line is `across`.
static func facing(across: Vector3, max_turn: float, max_lean: float) -> Quaternion:
	var turn := clampf(atan2(-across.z, across.x), -max_turn, max_turn)
	var lean := clampf(atan2(across.y, Vector2(across.x, across.z).length()), -max_lean, max_lean)
	return Quaternion(Vector3.UP, turn) * Quaternion(Vector3.BACK, lean)


## Adds the shortest rotation to `turn` that points `rest` along `direction`.
static func _swing(turn: Quaternion, rest: Vector3, direction: Vector3) -> Quaternion:
	return Quaternion((turn * rest).normalized(), direction) * turn


## Directions of an upper arm and forearm that put the wrist where it is on the
## picture. `metre` is how much of the picture a metre covers there.
static func reach(shoulder: Vector2, wrist: Vector2, metre: float, side: float) -> Array[Vector3]:
	var longest := (UPPER_ARM + FOREARM) * 0.999
	var flat := ((wrist - shoulder) / maxf(metre, 0.01)).limit_length(longest)
	var to := Vector3(flat.x, -flat.y, minf(AHEAD, sqrt(maxf(longest * longest - flat.length_squared(), 0.0))))
	# The elbow is somewhere on a circle around that line: mostly down, a bit
	# outwards and back, as people hold it.
	var along := (UPPER_ARM * UPPER_ARM - FOREARM * FOREARM + to.length_squared()) / (2.0 * to.length())
	var aside := sqrt(maxf(UPPER_ARM * UPPER_ARM - along * along, 0.0))
	var elbow := to.normalized() * along + Vector3(0.5 * side, -1, -0.3).slide(to.normalized()).normalized() * aside
	return [elbow.normalized(), (to - elbow).normalized()]


static func _hanging(limb: Limb) -> Vector3:
	return Vector3(cos(HANG) * limb.side, -sin(HANG), 0)


static func toward(from: Vector3, to: Vector3, weight: float) -> Vector3:
	# Too close together to find an axis to turn around.
	if from.distance_squared_to(to) < 1e-6:
		return to
	# Exact opposites have no single way round; go via the front.
	if from.dot(to) < -0.999:
		to = (to + Vector3(0, 0, 0.1)).normalized()
	return from.slerp(to, weight).normalized()


## How fast to blend towards a goal that is `off` radians away: slowly when it is
## close, which hides the small errors of tracking, and fast for real movement.
static func pace(off: float) -> float:
	return remap(clampf(rad_to_deg(off), 3.0, 15.0), 3.0, 15.0, 3.0, 14.0)


static func follows(already: bool, seen: float) -> bool:
	return seen > (STOP if already else START)
