class_name OwnMods
extends RefCounted
## The mods and levels the player added without GameBanana. They can go to the player's own Google Drive as one file,
## and come back from there on another device. Never through the account server.

const KIND := "smbmods"
const FILE_NAME := "Super Mario Bros. Definitive Edition mods.zip"
const LIMIT := 200_000_000
## Code isn't brought along, because it has to be agreed to on each device.
const FOLDERS := ["custom_characters", "resource_packs", "level_packs", "custom_levels"]

static func home() -> String:
	return Global.config_path

static func own_paths() -> Array[String]:
	var from_website := []
	for key in GameBanana.installed:
		from_website.append_array(GameBanana.paths_of(key))
	var own: Array[String] = []
	for folder in FOLDERS:
		var place := home().path_join(folder)
		for entry in Array(DirAccess.get_directories_at(place)) + Array(DirAccess.get_files_at(place)):
			var path: String = folder.path_join(entry)
			# The game's own graphics come from the import, which has its own way to other devices.
			if path in from_website or path in ["resource_packs/" + Global.ROM_PACK_NAME, "custom_levels/autosaves"]:
				continue
			own.append(path)
	return own

static func files_in(path: String) -> Array[String]:
	if FileAccess.file_exists(home().path_join(path)):
		return [path]
	var files: Array[String] = []
	for file in DirAccess.get_files_at(home().path_join(path)):
		files.append(path.path_join(file))
	for folder in DirAccess.get_directories_at(home().path_join(path)):
		files.append_array(files_in(path.path_join(folder)))
	return files

## Everything as one .zip, or nothing when that is too large.
static func pack(paths: Array[String], temporary: String) -> PackedByteArray:
	var zip := ZIPPacker.new()
	if zip.open(temporary) != OK:
		return PackedByteArray()
	var size := 0
	for path in paths:
		for file in files_in(path):
			if not ModInstaller.is_wanted(file) or file.get_extension().to_lower() == "zip":
				continue
			var data := FileAccess.get_file_as_bytes(home().path_join(file))
			size += data.size()
			if size > LIMIT:
				break
			zip.start_file(file)
			zip.write_file(data)
			zip.close_file()
	zip.close()
	var packed := FileAccess.get_file_as_bytes(temporary) if size <= LIMIT else PackedByteArray()
	DirAccess.remove_absolute(temporary)
	return packed

static func is_good(bytes: PackedByteArray) -> bool:
	return bytes.size() > 22 and bytes.decode_u32(0) == 0x04034b50

## Puts back what isn't here, and returns how many that were. Nothing is ever replaced.
static func unpack(bytes: PackedByteArray, temporary: String) -> int:
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return 0
	file.store_buffer(bytes)
	file.close()
	var zip := ZIPReader.new()
	var added := {}
	var here := {}
	var size := 0
	if zip.open(temporary) == OK:
		for path in zip.get_files():
			var parts := path.split("/")
			if parts.size() < 2 or not parts[0] in FOLDERS or not ModInstaller.is_wanted(path) or path.get_extension().to_lower() == "zip":
				continue
			var entry := parts[0].path_join(parts[1])
			if not added.has(entry) and not here.has(entry):
				var exists := DirAccess.dir_exists_absolute(home().path_join(entry)) or FileAccess.file_exists(home().path_join(entry))
				(here if exists else added)[entry] = true
			if here.has(entry):
				continue
			var data := zip.read_file(path)
			size += data.size()
			if size > LIMIT * 2:
				break
			DirAccess.make_dir_recursive_absolute(home().path_join(path).get_base_dir())
			var output := FileAccess.open(home().path_join(path), FileAccess.WRITE)
			if output != null:
				output.store_buffer(data)
		zip.close()
	DirAccess.remove_absolute(temporary)
	return added.size()

## Runs something slow beside the game.
static func beside(work: Callable) -> Variant:
	var result := []
	var task := WorkerThreadPool.add_task(func(): result.append(work.call()))
	while not WorkerThreadPool.is_task_completed(task):
		await Global.get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return result[0]

## Brings what the drive has here, and then saves everything together, so that no device overwrites another one's mods.
## {error, got, saved}
static func sync() -> Dictionary:
	var temporary := home().path_join("own_mods.zip")
	var found: Dictionary = await ImportTransfer.find_in_drive(KIND, is_good, LIMIT)
	if not found.error in ["", "not_in_drive"]:
		return {"error": found.error}
	var got := 0
	if found.error == "":
		got = await beside(unpack.bind(found.bytes, temporary))
		if got > 0:
			GameBanana.needs_reload = true
	var paths := own_paths()
	if paths.is_empty():
		return {"error": "no_mods"}
	var bytes: PackedByteArray = await beside(pack.bind(paths, temporary))
	if not is_good(bytes):
		return {"error": "mods_too_large"}
	var error := ""
	if found.error == "":
		error = await ImportTransfer.replace(found.pass_code, found.id, bytes)
	else:
		error = await ImportTransfer.upload(found.pass_code, bytes, FILE_NAME, KIND)
	return {"error": error, "got": got, "saved": paths.size()}
