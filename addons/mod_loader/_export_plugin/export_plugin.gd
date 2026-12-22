extends EditorExportPlugin

static var hook_pre_processor: _ModLoaderModHookPreProcessor

func _get_name() -> String:
	return "Godot Mod Loader Export Plugin"

func _export_begin(features: PackedStringArray, is_debug: bool, path: String, flags: int) -> void:
	hook_pre_processor = _ModLoaderModHookPreProcessor.new()
	hook_pre_processor.process_begin()

func _export_file(path: String, type: String, features: PackedStringArray) -> void:
	if path.begins_with("res://addons") or path.begins_with("res://mods-unpacked"):
		return

	if type != "GDScript":
		return
	
	# Definitive Edition: "remap" makes Godot leave out the original file, so the processed script is the
	# only one stored under this path. Two files with one path make Android packages invalid.
	var hookable_file := hook_pre_processor.process_script(path, true).to_utf8_buffer()
	add_file(path, hookable_file, true)
