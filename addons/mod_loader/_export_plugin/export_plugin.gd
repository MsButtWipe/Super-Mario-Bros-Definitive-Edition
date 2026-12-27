extends EditorExportPlugin

static var hook_pre_processor: _ModLoaderModHookPreProcessor

func _get_name() -> String:
	return "Godot Mod Loader Export Plugin"

# Definitive Edition: the game itself keeps its scripts pre-read, which starts seconds sooner. The ones that mods
# can hook into go into a pack of their own, and game_patch.gd only puts it over the others if there are mods.
const HOOKED := "res://hooked_scripts.zip"

func _export_begin(features: PackedStringArray, is_debug: bool, path: String, flags: int) -> void:
	hook_pre_processor = _ModLoaderModHookPreProcessor.new()
	hook_pre_processor.process_begin()
	# Several builds run at the same time.
	var file := OS.get_temp_dir().path_join("hooked_scripts_%d.zip" % OS.get_process_id())
	var zip := ZIPPacker.new()
	if zip.open(file) != OK:
		push_error("The pack of hooked scripts couldn't be made")
		return
	# Packed again it would be slower to open, and the game is compressed for downloading anyway.
	zip.compression_level = ZIPPacker.COMPRESSION_NONE
	pack_folder(zip, "res://Scripts")
	pack_folder(zip, "res://Scenes")
	pack_folder(zip, "res://Resources")
	zip.close()
	add_file(HOOKED, FileAccess.get_file_as_bytes(file), false)
	DirAccess.remove_absolute(file)

func pack_folder(zip: ZIPPacker, folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder):
		pack_folder(zip, folder.path_join(sub))
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() == "gd":
			var script := folder.path_join(file)
			write(zip, script, hook_pre_processor.process_script(script, true))
			# The built game looks here for where the script really is.
			write(zip, script + ".remap", "[remap]\n\npath=\"%s\"\n" % script)

func write(zip: ZIPPacker, path: String, text: String) -> void:
	zip.start_file(path.trim_prefix("res://"))
	zip.write_file(text.to_utf8_buffer())
	zip.close_file()
