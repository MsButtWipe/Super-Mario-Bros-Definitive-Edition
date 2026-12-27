extends Node
## Butt Wipe Accounts, shared by every Definitive Edition game. Each profile can be signed in to its own account, which keeps a copy of
## all its save slots. The server is in the Server folder.

signal changed
signal busy_changed

## Set in Project Settings once the server is online. "-- --account-server=URL" overrides it for testing.
var server_url: String = ProjectSettings.get_setting("application/account_server", "")

## Butt Wipe Accounts work in every Definitive Edition game. Each game has its own save in the account.
const SAVE_PATH := "/games/smb/save"
const WebFiles := preload("res://Scripts/Parts/WebFiles.gd")
const KEY_ITERATIONS := 100_000
const MAX_UNPACKED_BYTES := 24_000_000
const SYNC_DELAY := 5.0

## The profile's sign-in: username, token, revision and the hash of what was last synced.
var session := {}
## Set when this device and the account both have progress the other one lacks.
var conflict := {}
var last_error := ""
## True only on the title screen before a game is being set up, so progress never changes mid-game.
var can_replace_progress := false
var busy := false:
	set(value):
		busy = value
		busy_changed.emit()

var sync_timer := Timer.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--account-server="):
			server_url = arg.trim_prefix("--account-server=")
	sync_timer.one_shot = true
	sync_timer.timeout.connect(sync)
	add_child(sync_timer)
	SaveManager.slot_changed.connect(load_session)
	SaveManager.progress_saved.connect(queue_sync)
	Settings.saved.connect(settings_saved)
	load_session()

func is_available() -> bool:
	return server_url != ""

func is_signed_in() -> bool:
	return session.get("token", "") != ""

func username() -> String:
	return session.get("username", "")

# --- Sign-in kept with the profile ---

func session_path() -> String:
	return SaveManager.saves_path("account.json")

func load_session() -> void:
	var token: String = session.get("token", "")
	session = JSONParser.parse_to_dict(session_path()) if FileAccess.file_exists(session_path()) else {}
	# Another slot of the same profile doesn't answer the question.
	if session.get("token", "") != token:
		conflict = {}
	last_error = ""
	changed.emit()

func save_session() -> void:
	JSONParser.save_to_file(session, session_path())
	changed.emit()

func forget_session() -> void:
	session = {}
	conflict = {}
	DirAccess.remove_absolute(session_path())
	changed.emit()

# --- Account actions. Each returns "" on success, or an error code. ---

func sign_up(account_name: String, password: String) -> Dictionary:
	return await start_session("/signup", {"username": account_name, "key": await make_key(account_name, password)})

func log_in(account_name: String, password: String) -> Dictionary:
	return await start_session("/login", {"username": account_name, "key": await make_key(account_name, password)})

func recover(account_name: String, code: String, password: String) -> Dictionary:
	return await start_session("/recover", {"username": account_name, "recovery_code": code, "new_key": await make_key(account_name, password)})

func start_session(path: String, body: Dictionary) -> Dictionary:
	var answer := await request(HTTPClient.METHOD_POST, path, body)
	if answer.has("token"):
		session = {"username": answer.username, "token": answer.token, "revision": 0, "synced": ""}
		save_session()
	return answer

func log_out() -> void:
	await request(HTTPClient.METHOD_POST, "/logout", {})
	forget_session()

func delete_account(password: String) -> Dictionary:
	var answer := await request(HTTPClient.METHOD_POST, "/delete-account", {"key": await make_key(username(), password)})
	if not answer.has("error"):
		forget_session()
	return answer

# --- Syncing ---

func queue_sync() -> void:
	if is_available() and is_signed_in() and conflict.is_empty():
		sync_timer.start(SYNC_DELAY)

func settings_saved() -> void:
	if is_signed_in() and CloudSaves.write_settings():
		queue_sync()

## Brings the profile and the account together. Leaves both alone and sets "conflict" if both moved on.
func sync() -> void:
	if busy or not is_available() or not is_signed_in():
		return
	busy = true
	var token: String = session.token
	var remote := await request(HTTPClient.METHOD_GET, SAVE_PATH)
	if session.get("token", "") == token and not remote.has("error"):
		var local := pack_saves()
		var has_local_changes: bool = local.hash != session.synced and (not SaveManager.is_empty() or has_only_minor_changes(local))
		var has_remote_changes: bool = int(remote.revision) != int(session.revision)
		if has_remote_changes and int(remote.revision) > 0 and hides_progress_from(remote):
			remote.use_choices = true
			conflict = remote
			changed.emit()
		elif has_remote_changes and has_local_changes and int(remote.revision) > 0 and read_pack(remote.data) != local.files:
			var both := merge(local, remote)
			if both.is_empty():
				conflict = remote
				changed.emit()
			elif can_replace_progress:
				use_files(both)
				# The sign-in lies in the same folder.
				JSONParser.save_to_file(session, session_path())
				CloudSaves.use_settings()
				SaveManager.reload_slot()
				await upload(pack_saves(), int(remote.revision))
		elif has_remote_changes and int(remote.revision) > 0:
			if can_replace_progress:
				use_remote(remote)
		elif has_local_changes or int(remote.revision) == 0:
			await upload(local, int(remote.revision))
		else:
			last_error = ""
	# Only once both sides are the same, and uploaded at once, so that the list of mods never causes two different saves.
	if is_signed_in() and conflict.is_empty() and last_error == "" and pack_saves().hash == session.synced:
		if GameBanana.share_list():
			await upload(pack_saves(), int(session.revision))
	busy = false

## Whether only settings, or the choice of what to save, changed on this device.
func has_only_minor_changes(local: Dictionary) -> bool:
	return session.has("files") and CloudSaves.only_minor(CloudSaves.changed_files(local.files, session.files, func(_path): return true))

## Progress that was left out of the account until another device chose to put it in again. It mustn't be replaced without asking.
func hides_progress_from(remote: Dictionary) -> bool:
	var files := read_pack(remote.data)
	var choices := CloudSaves.choices()
	if SaveManager.is_empty():
		return false
	return files.keys().any(func(path: String):
		var here := CloudSaves.read_file(path)
		return not path in CloudSaves.MINOR and not CloudSaves.is_kept(path, choices) and here != "" and here != files[path])

## Both sides together when one of them has no new progress, and otherwise nothing.
func merge(local: Dictionary, remote: Dictionary) -> Dictionary:
	var files := read_pack(remote.data)
	if not session.has("files") or files.is_empty():
		return {}
	var here := CloudSaves.choices()
	var there := CloudSaves.read_choices(files.get(CloudSaves.CHOICES_FILE, ""))
	var kept := func(path): return CloudSaves.is_kept(path, here) and CloudSaves.is_kept(path, there)
	var changed_here := CloudSaves.changed_files(local.files, session.files, kept)
	var changed_there := CloudSaves.changed_files(files, session.files, kept)
	var both: Dictionary = files.duplicate() if CloudSaves.only_minor(changed_here) else local.files.duplicate()
	if CloudSaves.only_minor(changed_here):
		for path in changed_here:
			if local.files.has(path):
				both[path] = local.files[path]
	elif CloudSaves.only_minor(changed_there):
		for path in changed_there:
			if files.has(path) and not path in changed_here:
				both[path] = files[path]
	else:
		return {}
	return both

func upload(local: Dictionary, base_revision: int) -> void:
	var token: String = session.get("token", "")
	var answer := await request(HTTPClient.METHOD_PUT, SAVE_PATH, {"base_revision": base_revision, "data": local.data})
	if session.get("token", "") != token or not is_signed_in():
		return
	if answer.has("revision"):
		session.revision = answer.revision
		session.synced = local.hash
		session.files = hashes_of(local.files)
		session.synced_at = int(Time.get_unix_time_from_system())
		save_session()
	elif answer.get("error") == "newer_save":
		queue_sync()

func use_remote(remote: Dictionary) -> void:
	var kept := session.duplicate()
	if not unpack_saves(remote.data):
		last_error = "damaged_save"
		changed.emit()
		return
	kept.revision = remote.revision
	kept.synced = hash_of(remote.data)
	kept.files = hashes_of(read_pack(remote.data))
	kept.synced_at = int(Time.get_unix_time_from_system())
	session = kept
	conflict = {}
	JSONParser.save_to_file(session, session_path())
	CloudSaves.use_settings()
	SaveManager.reload_slot()

func resolve_conflict(keep_this_device: bool) -> void:
	if conflict.is_empty() or busy:
		return
	var remote := conflict
	conflict = {}
	if keep_this_device:
		busy = true
		if remote.get("use_choices", false):
			JSONParser.save_to_file(read_pack(remote.data).get(CloudSaves.CHOICES_FILE, "{}"), SaveManager.saves_path(CloudSaves.CHOICES_FILE))
		await upload(pack_saves(), int(remote.revision))
		busy = false
		changed.emit()
	else:
		use_remote(remote)

# --- Packing all the slots into one piece of text ---

func saved_files() -> Array[String]:
	var files: Array[String] = []
	files.assign(CloudSaves.OF_PROFILE.filter(func(file: String): return FileAccess.file_exists(SaveManager.saves_path(file))))
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		files.append_array(files_in("slot_%d" % slot))
	files.sort()
	return files

func files_in(folder: String) -> Array[String]:
	var files: Array[String] = []
	if not DirAccess.dir_exists_absolute(SaveManager.saves_path(folder)):
		return files
	for file in DirAccess.get_files_at(SaveManager.saves_path(folder)):
		if is_safe_path(folder.path_join(file)):
			files.append(folder.path_join(file))
	for child in DirAccess.get_directories_at(SaveManager.saves_path(folder)):
		files.append_array(files_in(folder.path_join(child)))
	return files

func hashes_of(files: Dictionary) -> Dictionary:
	var hashes := {}
	for file: String in files:
		hashes[file] = files[file].sha256_text()
	return hashes

func pack_saves() -> Dictionary:
	CloudSaves.write_settings()
	var files := {}
	var choices := CloudSaves.choices()
	for file in saved_files():
		if CloudSaves.is_kept(file, choices):
			files[file] = FileAccess.get_file_as_string(SaveManager.saves_path(file))
	# Up to 1.1.3 there was only one slot in it, as format 1 or 2. Those versions leave this one alone.
	var text := JSON.stringify({"format": 3, "files": files})
	var data := Marshalls.raw_to_base64(text.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	return {"data": data, "hash": text.sha256_text(), "files": files}

func unpack_text(data: String) -> String:
	var bytes := Marshalls.base64_to_raw(data)
	if bytes.is_empty():
		return ""
	return bytes.decompress_dynamic(MAX_UNPACKED_BYTES, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()

func hash_of(data: String) -> String:
	return unpack_text(data).sha256_text()

func read_pack(data: String) -> Dictionary:
	var content = JSON.parse_string(unpack_text(data))
	if not content is Dictionary or not content.get("files") is Dictionary or not content.get("format") in [1.0, 2.0, 3.0]:
		return {}
	var files: Dictionary = content.files if content.format == 3.0 else from_one_slot(content.files)
	for file in files:
		if not file is String or not is_safe_path(file) or files[file] is not String:
			return {}
	return files

## A version up to 1.1.3 saved this, so it is only about one slot. The others stay as they are here.
func from_one_slot(old: Dictionary) -> Dictionary:
	if old.is_empty():
		return {}
	var files := {}
	var slot := "slot_%d/" % clampi(int(session.get("slot", 1)), 1, SaveManager.SLOT_COUNT)
	for file in saved_files():
		if file.begins_with("slot_") and not file.begins_with(slot):
			files[file] = CloudSaves.read_file(file)
	for file in old:
		files[str(file) if file in CloudSaves.OF_PROFILE else slot + str(file)] = old[file]
	return files

func unpack_saves(data: String) -> bool:
	var files := read_pack(data)
	if files.is_empty():
		return false
	use_files(files)
	return true

## Replaces the profile's progress. What was there is kept in the folder "backup" until the next time.
func use_files(files: Dictionary) -> void:
	var choices := CloudSaves.read_choices(files.get(CloudSaves.CHOICES_FILE, ""))
	files = files.duplicate()
	# What the account doesn't keep stays as it is here.
	for path in saved_files():
		if not files.has(path) and not CloudSaves.is_kept(path, choices) and not path in CloudSaves.MINOR:
			files[path] = CloudSaves.read_file(path)
	var backup: String = SaveManager.saves_path("backup")
	SaveManager.delete_folder(backup)
	DirAccess.make_dir_recursive_absolute(backup)
	for entry: String in CloudSaves.OF_PROFILE + range(1, SaveManager.SLOT_COUNT + 1).map(func(slot): return "slot_%d" % slot):
		var place: String = SaveManager.saves_path(entry)
		if FileAccess.file_exists(place) or DirAccess.dir_exists_absolute(place):
			DirAccess.rename_absolute(place, backup.path_join(entry))
	DirAccess.make_dir_recursive_absolute(SaveManager.slot_path("", 1))
	for file in files:
		var path: String = SaveManager.saves_path(file)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		JSONParser.save_to_file(files[file], path)

## Only save files and recordings, and only inside the profile's own slots.
func is_safe_path(path: String) -> bool:
	if path.contains("..") or path.contains(":") or path.contains("\\") or path.begins_with("/"):
		return false
	if path in CloudSaves.OF_PROFILE:
		return true
	var parts := path.split("/")
	var number := parts[0].trim_prefix("slot_")
	if not parts[0].begins_with("slot_") or not number.is_valid_int() or number != str(clampi(int(number), 1, SaveManager.SLOT_COUNT)):
		return false
	if parts.size() == 4:
		return parts[1] == "marathon_recordings" and path.ends_with(".json")
	return parts.size() == 2 and path.ends_with(".sav") and not parts[1] in CloudSaves.OF_PROFILE

# --- Talking to the server ---

## Turns a password into a key slowly, so the password itself never leaves the device.
func make_key(account_name: String, password: String) -> String:
	var result := [""]
	if WebFiles.is_web():
		var made := [false]
		WebFiles.make_key(password, "smbde:" + account_name.to_lower(), KEY_ITERATIONS, func(key: String):
			result[0] = key
			made[0] = true)
		while not made[0]:
			await get_tree().process_frame
		if result[0] != "":
			return result[0]
	var task := WorkerThreadPool.add_task(func():
		result[0] = pbkdf2(password.to_utf8_buffer(), ("smbde:" + account_name.to_lower()).to_utf8_buffer(), KEY_ITERATIONS).hex_encode())
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return result[0]

## PBKDF2 with SHA-256 and a 32-byte result.
static func pbkdf2(password: PackedByteArray, salt: PackedByteArray, iterations: int) -> PackedByteArray:
	var crypto := Crypto.new()
	var block := crypto.hmac_digest(HashingContext.HASH_SHA256, password, salt + PackedByteArray([0, 0, 0, 1]))
	var a := block.decode_s64(0)
	var b := block.decode_s64(8)
	var c := block.decode_s64(16)
	var d := block.decode_s64(24)
	for i in iterations - 1:
		block = crypto.hmac_digest(HashingContext.HASH_SHA256, password, block)
		a ^= block.decode_s64(0)
		b ^= block.decode_s64(8)
		c ^= block.decode_s64(16)
		d ^= block.decode_s64(24)
	block.encode_s64(0, a)
	block.encode_s64(8, b)
	block.encode_s64(16, c)
	block.encode_s64(24, d)
	return block

func request(method: HTTPClient.Method, path: String, body = null) -> Dictionary:
	var token: String = session.get("token", "")
	var answer := await send_request(method, path, body, token)
	# Another profile is in use by now.
	if session.get("token", "") != token:
		return answer
	last_error = answer.get("error", "")
	if last_error == "signed_out" and is_signed_in():
		forget_session()
		last_error = "signed_out"
	return answer

func send_request(method: HTTPClient.Method, path: String, body = null, token := "") -> Dictionary:
	if not is_available():
		return {"error": "no_server"}
	var http := HTTPRequest.new()
	http.timeout = 12
	http.body_size_limit = 4_000_000
	add_child(http)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	var answer := {"error": "offline"}
	if http.request(server_url.trim_suffix("/") + "/v1" + path, headers, method, "" if body == null else JSON.stringify(body)) == OK:
		var response: Array = await http.request_completed
		if response[0] == HTTPRequest.RESULT_SUCCESS:
			if response[1] == 204:
				answer = {}
			else:
				var parsed = JSON.parse_string(response[3].get_string_from_utf8())
				answer = parsed if parsed is Dictionary else {"error": "server_error"}
				if response[1] >= 400 and not answer.has("error"):
					answer = {"error": "server_error"}
	http.queue_free()
	return answer
