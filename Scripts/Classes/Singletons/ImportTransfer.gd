extends Node
## Brings the player's import, their own copy of the original game, to their other devices: through the Google Drive they
## linked to their Butt Wipe Account, or over the same Wi-Fi (see NearbyCopy).
## The account server only knows that the player has imported. The copy itself goes straight to and from the drive.

signal changed

const GAME := "smb"
const FILE_NAME := "Super Mario Bros. Definitive Edition import.nes"
const MAX_SIZE := NearbyCopy.MAX_SIZE
const ASK_EVERY := 3.0
const LINK_WITHIN := 600.0

var drive_server := "https://www.googleapis.com"
var working := false
## Opens a web page. The tests put their own here.
var browser: Callable = OS.shell_open
## Goes up when waiting for a link ends, so that an older wait stops.
var link_wait := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--drive-server="):
			drive_server = arg.trim_prefix("--drive-server=")
	AccountManager.changed.connect(account_changed)

func has_copy() -> bool:
	return Global.rom_path != ""

# --- What the account knows. Kept with the slot's sign-in, so the Wi-Fi also works without the internet. ---

func note() -> Dictionary:
	var kept = AccountManager.session.get("import")
	return kept if kept is Dictionary else {}

func has_imported() -> bool:
	return note().get("imported", false) == true

func can_link() -> bool:
	return note().get("drive_available", false) == true

func is_linked() -> bool:
	return note().get("drive_linked", false) == true

func pair_key() -> PackedByteArray:
	return read_key(note())

static func read_key(from_note) -> PackedByteArray:
	var key := str(from_note.get("pair_key", "")) if from_note is Dictionary else ""
	return key.hex_decode() if key.length() == 64 and key.is_valid_hex_number() else PackedByteArray()

## The keys of every account that a profile on this device is signed in to.
func all_keys() -> Array[PackedByteArray]:
	var keys: Array[PackedByteArray] = []
	var places: Array = SaveManager.profiles().map(func(id: String): return Global.Profiles.folder(Global.shared_path, id).path_join("saves/account.json"))
	for path: String in [SaveManager.saves_path("account.json")] + places:
		if FileAccess.file_exists(path):
			var key := read_key(JSONParser.parse_to_dict(path).get("import"))
			if not key.is_empty() and not key in keys:
				keys.append(key)
	return keys

## Asks the server, and tells it if this device has the import. Returns "" or an error code.
func refresh() -> String:
	if not AccountManager.is_signed_in():
		return "signed_out"
	var token: String = AccountManager.session.token
	var answer := await ask_server(HTTPClient.METHOD_POST if has_copy() else HTTPClient.METHOD_GET, "/games/%s/import" % GAME)
	if answer.has("error"):
		return answer.error
	keep(token, {"import": answer})
	return ""

## Changes something in the sign-in, unless it is another one by now.
func keep(token: String, values: Dictionary) -> void:
	if AccountManager.session.get("token", "") != token:
		return
	var before := AccountManager.session.duplicate(true)
	AccountManager.session.merge(values, true)
	if AccountManager.session != before:
		AccountManager.save_session()
	changed.emit()

func ask_server(method: HTTPClient.Method, path: String) -> Dictionary:
	return await AccountManager.send_request(method, path, null if method == HTTPClient.METHOD_GET else {}, AccountManager.session.get("token", ""))

func account_changed() -> void:
	# Right after signing in on a device that already has the import.
	if AccountManager.is_signed_in() and note().is_empty():
		keep_up()

## Brings the note up to date, and saves a copy to a linked drive that doesn't have one yet.
func keep_up() -> void:
	if working or not has_copy() or not AccountManager.is_signed_in():
		return
	working = true
	if await refresh() == "" and is_linked() and not AccountManager.session.get("in_drive", false):
		await save_to_drive()
	working = false
	changed.emit()

# --- Linking Google Drive ---

## Opens the browser, and waits until the drive is linked there. Returns "" or an error code.
func link_drive() -> String:
	link_wait += 1
	var this_wait := link_wait
	var token: String = AccountManager.session.get("token", "")
	var answer := await ask_server(HTTPClient.METHOD_POST, "/drive/link")
	if answer.has("error"):
		return answer.error
	if not str(answer.get("url", "")).begins_with(AccountManager.server_url.trim_suffix("/") + "/"):
		return "server_error"
	if this_wait != link_wait:
		return "cancelled"
	browser.call(answer.url)
	var until := Time.get_ticks_msec() + int(LINK_WITHIN * 1000)
	while Time.get_ticks_msec() < until:
		await get_tree().create_timer(ASK_EVERY, true, false, true).timeout
		if this_wait != link_wait or AccountManager.session.get("token", "") != token:
			return "cancelled"
		if (await ask_server(HTTPClient.METHOD_GET, "/drive")).get("linked", false) == true:
			if this_wait != link_wait:
				return "cancelled"
			keep(token, {"in_drive": false})
			return await refresh()
	return "link_expired"

func stop_linking() -> void:
	link_wait += 1

func unlink_drive() -> String:
	var token: String = AccountManager.session.get("token", "")
	var answer := await ask_server(HTTPClient.METHOD_POST, "/drive/unlink")
	if answer.has("error"):
		return answer.error
	var new_note := note().duplicate()
	new_note.drive_linked = false
	keep(token, {"import": new_note, "in_drive": false})
	return ""

# --- Using Google Drive ---

## Saves this device's copy, unless the drive already has a good one. Returns "" or an error code.
func save_to_drive() -> String:
	var token: String = AccountManager.session.get("token", "")
	var bytes := own_copy()
	if bytes.is_empty():
		return "no_copy"
	var found := await find_in_drive()
	if found.error == "not_in_drive":
		found.error = await upload(found.pass_code, bytes)
	if found.error == "":
		keep(token, {"in_drive": true})
	return found.error

## {error, bytes}. The error is "not_in_drive" when there is no good copy there.
func find_in_drive(kind := GAME, is_good: Callable = ROMVerifier.is_valid_copy, limit := MAX_SIZE) -> Dictionary:
	var answer := await ask_server(HTTPClient.METHOD_POST, "/drive/token")
	if answer.has("error"):
		return {"error": answer.error}
	var pass_code := str(answer.get("access_token", ""))
	var query := "appProperties has { key='game' and value='%s' } and trashed=false" % kind
	var listed := await ask_drive(pass_code, HTTPClient.METHOD_GET, "/drive/v3/files?orderBy=modifiedTime%20desc&fields=files(id)&q=" + query.uri_encode())
	if listed.error != "":
		return listed
	var list = JSON.parse_string(listed.bytes.get_string_from_utf8())
	if list is not Dictionary or list.get("files") is not Array:
		return {"error": "drive_offline"}
	for entry in list.files:
		var got := await ask_drive(pass_code, HTTPClient.METHOD_GET, "/drive/v3/files/%s?alt=media" % str(entry.get("id", "")).uri_encode(), PackedByteArray(), "", limit)
		if got.error == "" and is_good.call(got.bytes):
			got.id = str(entry.id)
			got.pass_code = pass_code
			return got
		# A file that is gone or damaged doesn't matter if there is a better one, but a lost connection does.
		if got.error == "drive_offline":
			return got
	return {"error": "not_in_drive", "pass_code": pass_code}

func upload(pass_code: String, bytes: PackedByteArray, file_name := FILE_NAME, kind := GAME) -> String:
	var boundary := Crypto.new().generate_random_bytes(16).hex_encode()
	var about := JSON.stringify({"name": file_name, "appProperties": {"game": kind}})
	var body := ("--%s\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n%s\r\n--%s\r\nContent-Type: application/octet-stream\r\n\r\n" % [boundary, about, boundary]).to_utf8_buffer()
	body.append_array(bytes)
	body.append_array(("\r\n--%s--\r\n" % boundary).to_utf8_buffer())
	return (await ask_drive(pass_code, HTTPClient.METHOD_POST, "/upload/drive/v3/files?uploadType=multipart&fields=id", body, "multipart/related; boundary=" + boundary)).error

## Puts something newer in a file the game made before.
func replace(pass_code: String, id: String, bytes: PackedByteArray) -> String:
	return (await ask_drive(pass_code, HTTPClient.METHOD_PATCH, "/upload/drive/v3/files/%s?uploadType=media&fields=id" % id.uri_encode(), bytes, "application/octet-stream")).error

## Talks to Google directly. {error, bytes}
func ask_drive(pass_code: String, method: HTTPClient.Method, path: String, body := PackedByteArray(), kind := "", limit := MAX_SIZE) -> Dictionary:
	var http := HTTPRequest.new()
	# Large files take longer than the import, which is tiny.
	http.timeout = 30 if maxi(limit, body.size()) <= MAX_SIZE * 2 else 600
	http.use_threads = not OS.has_feature("web")
	# A browser has already unpacked what Google sends. Unpacking it once more would fail.
	http.accept_gzip = not OS.has_feature("web")
	http.body_size_limit = limit
	add_child(http)
	var headers := PackedStringArray(["Authorization: Bearer " + pass_code])
	if kind != "":
		headers.append("Content-Type: " + kind)
	var result := {"error": "drive_offline", "bytes": PackedByteArray()}
	if http.request_raw(drive_server + path, headers, method, body) == OK:
		var response: Array = await http.request_completed
		if response[0] == HTTPRequest.RESULT_SUCCESS and response[1] == 200:
			result = {"error": "", "bytes": response[3]}
		elif response[0] == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED or response[1] == 404:
			result.error = "not_in_drive"
		elif response[1] == 403:
			# Full, or blocked by whoever manages the player's Google account.
			result.error = "drive_refused"
	http.queue_free()
	return result

# --- The copy itself ---

func own_copy() -> PackedByteArray:
	var bytes := FileAccess.get_file_as_bytes(Global.rom_path) if has_copy() else PackedByteArray()
	return bytes if bytes.size() <= MAX_SIZE and ROMVerifier.is_valid_copy(bytes) else PackedByteArray()
