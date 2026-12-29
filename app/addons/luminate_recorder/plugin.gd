@tool
extends EditorPlugin

var _export := RecorderExport.new()


func _enter_tree() -> void:
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)


class RecorderExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "LuminateRecorder"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return ["luminate_recorder/luminate_recorder.aar"]
