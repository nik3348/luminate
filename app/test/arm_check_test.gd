extends "res://test/base_test.gd"
## Arms that the body model cannot have right:  ./test.sh arm_check_test

const HERE := Vector2(0.3, 0.6)
const THERE := Vector2(0.8, 0.6)
var arms: ArmCheck
var ms := 0


func _ready() -> void:
	_start()
	check("a single jump is not followed", _feed(THERE) == HERE and _feed(HERE) == HERE)
	_start()
	check("a real move is, once four results agree", _feed(THERE) == HERE and _feed(THERE) == HERE and _feed(THERE) == HERE and _feed(THERE + Vector2(0.1, 0)) == THERE + Vector2(0.1, 0))
	_start()
	_feed(THERE)
	_feed(THERE)
	_feed(Vector2(0.3, 1.2))
	check("results that jump about do not agree", _feed(THERE) == HERE)
	_start()
	var stays := true
	for i in 20:
		stays = _feed(HERE if i % 2 else THERE) == HERE and stays
	check("flickering between two places stays at the first", stays)
	_start()
	var at := HERE
	var late := 0
	for i in 30: # A wave of four picture widths a second.
		at.x = 0.5 + 0.4 * sin(i * 0.066 * 10.0)
		late += int(_feed(at) != at)
	check("a fast wave is followed, %d late" % late, late == 0)
	_start()
	_feed(THERE, 0.2)
	check("a wrist that was only guessed did not jump", _feed(HERE) == HERE and _feed(THERE, 0.2) == THERE and _feed(HERE) == HERE)
	_start()
	ms += 100 # A slow model.
	check("slower results may be further apart", _feed(HERE + Vector2(0.5, 0)) == HERE + Vector2(0.5, 0))

	_start()
	var body: BodyTracker.Body
	for i in 5:
		body = _body(THERE, 1.0, 0.05)
		arms.check(body)
	check("a wrong length is never believed, however long it lasts", body.left.wrist == HERE and body.doubted == PackedStringArray(["left"]))
	check("the other arm is not affected", body.right.wrist == THERE and body.right.wrist_seen == 1.0)
	for i in 5:
		body = _body(THERE, 1.0, 0.05)
		arms.check(body)
	check("later the arm counts as lost, but not its shoulder", body.left.upper_seen == 0.0 and body.left.lower_seen == 0.0
			and body.left.wrist_seen == 0.0 and body.left.shoulder_seen == 1.0)
	check("and it comes back at once", _feed(THERE) == THERE)
	arms.check(null)
	arms = ArmCheck.new()
	check("the first result can be wrong too", _feed(THERE, 1.0, 0.05) == THERE)
	finish()


func _start() -> void:
	arms = ArmCheck.new()
	_feed(HERE)


## Where the left wrist is after the check.
func _feed(wrist: Vector2, seen := 1.0, forearm := 0.24) -> Vector2:
	var body := _body(wrist, seen, forearm)
	arms.check(body)
	return body.left.wrist


func _body(wrist: Vector2, seen: float, forearm: float) -> BodyTracker.Body:
	ms += 66
	var body := BodyTracker.Body.new()
	body.ms = ms
	for side in ["left", "right"]:
		var arm := BodyTracker.Arm.new()
		arm.wrist = wrist if side == "left" else THERE
		arm.upper_length = 0.26
		arm.lower_length = forearm if side == "left" else 0.24
		arm.upper_seen = 1.0
		arm.shoulder_seen = 1.0
		arm.lower_seen = seen if side == "left" else 1.0
		arm.wrist_seen = arm.lower_seen
		body.set(side, arm)
	return body
