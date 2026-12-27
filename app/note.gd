class_name Note
extends Label
## A message that takes no space while it is empty.

func _process(_delta: float) -> void:
	visible = text != ""
