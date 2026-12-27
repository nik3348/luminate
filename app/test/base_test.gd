extends Node
## What all tests share.

var failures := 0


func check(what: String, ok: bool) -> void:
	print("ok   " if ok else "BAD  ", what)
	failures += int(not ok)


func finish() -> void:
	print("PASS" if failures == 0 else "FAIL: %d" % failures)
	get_tree().quit(failures)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
