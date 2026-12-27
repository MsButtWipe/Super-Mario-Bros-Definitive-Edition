extends RefCounted
## Files in the browser version. A web page can't look into folders: the player hands it files, or gets them as downloads.

static var waiting: JavaScriptObject = null

static func is_web() -> bool:
	return OS.has_feature("web")

## Lets the player choose a file, and gives {name, bytes} to "found". Nothing happens when they choose none.
static func pick(types: String, found: Callable) -> void:
	waiting = JavaScriptBridge.create_callback(func(args: Array) -> void:
		found.call({"name": str(args[0]), "bytes": Marshalls.base64_to_raw(str(args[1]))}))
	JavaScriptBridge.get_interface("window").smbFileChosen = waiting
	JavaScriptBridge.eval("""
		(function() {
			const input = document.createElement('input');
			input.type = 'file';
			input.accept = %s;
			input.onchange = function() {
				const file = input.files[0];
				if (!file) return;
				const reader = new FileReader();
				reader.onload = function() { window.smbFileChosen(file.name, reader.result.split(',')[1] || ''); };
				reader.readAsDataURL(file);
			};
			input.click();
		})();
	""" % JSON.stringify(types), true)

static func save(path: String) -> void:
	JavaScriptBridge.download_buffer(FileAccess.get_file_as_bytes(path), path.get_file())

# --- The game's own folders ---

## Shows one of the game's folders. In a browser the player adds a file to it instead: "types" says which, and "added"
## is called afterwards. What is inside a .zip gets a folder of its own.
static func open_folder(folder: String, types: String, added := Callable()) -> void:
	if not is_web():
		OS.shell_show_in_file_manager(ProjectSettings.globalize_path(folder), true)
		return
	pick(types, func(file: Dictionary):
		if store(folder, file.name, file.bytes) and added.is_valid():
			added.call())

static func store(folder: String, file_name: String, bytes: PackedByteArray) -> bool:
	var path := folder.path_join(ModInstaller.safe_name(file_name.get_file()))
	if not write(path, bytes):
		return false
	if path.get_extension().to_lower() != "zip":
		return true
	var zip := ZIPReader.new()
	var opened := zip.open(path) == OK
	if opened:
		for inside in zip.get_files():
			var parts := inside.replace("\\", "/").split("/", false)
			if inside.ends_with("/") or parts.is_empty() or ".." in parts or not inside.get_extension().to_lower() in ModInstaller.FILE_TYPES:
				continue
			var names := Array(parts).map(func(part): return ModInstaller.safe_name(part))
			write(path.get_basename().path_join("/".join(names)), zip.read_file(inside))
		zip.close()
	DirAccess.remove_absolute(path)
	return opened

static func write(path: String, bytes: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return true

## Everything in a folder as one download.
static func save_folder(folder: String, file_name: String) -> bool:
	var path := "user://" + file_name
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return false
	add_to_zip(zip, folder, "")
	zip.close()
	save(path)
	DirAccess.remove_absolute(path)
	return true

static func add_to_zip(zip: ZIPPacker, folder: String, inside: String) -> void:
	for file in DirAccess.get_files_at(folder):
		zip.start_file(inside + file)
		zip.write_file(FileAccess.get_file_as_bytes(folder.path_join(file)))
		zip.close_file()
	for next in DirAccess.get_directories_at(folder):
		add_to_zip(zip, folder.path_join(next), inside + next + "/")

# --- Other things only a page has ---

const LSS := "https://levelsharesquare.com/api/levels/"

## LevelShareSquare only answers its own pages. So a page asks the account server to pass the question on, or the program
## that started the page when that runs on this computer.
static func level_site(url: String) -> String:
	if not is_web() or not url.begins_with(LSS):
		return url
	var here := str(JavaScriptBridge.eval("location.hostname === 'localhost' ? location.origin : ''", true))
	var server: String = here if here != "" else AccountManager.server_url.trim_suffix("/") + "/v1"
	return server + "/levels/" + url.trim_prefix(LSS)

## The same slow key that AccountManager makes, by the browser itself, which takes a moment instead of a minute.
static func make_key(password: String, salt: String, iterations: int, done: Callable) -> void:
	waiting = JavaScriptBridge.create_callback(func(args: Array) -> void: done.call(str(args[0])))
	JavaScriptBridge.get_interface("window").smbKeyMade = waiting
	JavaScriptBridge.eval("""
		(async function() {
			try {
				const text = new TextEncoder();
				const key = await crypto.subtle.importKey('raw', text.encode(%s), 'PBKDF2', false, ['deriveBits']);
				const bits = await crypto.subtle.deriveBits({name: 'PBKDF2', hash: 'SHA-256', salt: text.encode(%s), iterations: %d}, key, 256);
				window.smbKeyMade(Array.from(new Uint8Array(bits), b => b.toString(16).padStart(2, '0')).join(''));
			} catch (error) {
				window.smbKeyMade('');
			}
		})();
	""" % [JSON.stringify(password), JSON.stringify(salt), iterations], true)
