class_name Permissions
## Asks for Android permissions.


static func has(name: String) -> bool:
	return OS.get_name() != "Android" or "android.permission." + name in OS.get_granted_permissions()


## Returns whether the permission is granted, asking the user if needed.
static func ask(tree: SceneTree, name: String) -> bool:
	if OS.get_name() != "Android" or OS.request_permission(name):
		return true
	while true:
		var result: Array = await tree.on_request_permissions_result
		if result[0].ends_with(name):
			return result[1]
	return false
