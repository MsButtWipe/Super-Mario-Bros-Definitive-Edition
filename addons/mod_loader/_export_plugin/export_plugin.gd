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
	
	# Definitive Edition: the processed script is stored beside the original's path and remapped to it,
	# like Godot does with compiled scripts. Storing both under one path makes Android packages invalid.
	var hookable_file := hook_pre_processor.process_script(path, true).to_utf8_buffer()
	add_file(path.trim_suffix(".gd") + ".hooked.gd", hookable_file, true)
