class_name ROMVerifier
extends Node

const VALID_HASHES := [
	"6a54024d5abe423b53338c9b418e0c2ffd86fed529556348e52ffca6f9b53b1a",
	"c9b34443c0414f3b91ef496d8cfee9fdd72405d673985afa11fb56732c96152b"
]

const WebFiles := preload("res://Scripts/Parts/WebFiles.gd")

var args: PackedStringArray
var rom_arg: String = ""
@onready var file_dialog = $FileDialog

var other_devices := Button.new()
var import_menu := ImportMenu.new()
var account_menu := AccountMenu.new()
var verified_already := false

func _ready() -> void:
	get_tree().create_timer(2).timeout.connect(GamePatch.works)
	args = OS.get_cmdline_args()
	Global.get_node("GameHUD").hide()

	# Try command line ROMs first
	for i in range(args.size()):
		match args[i]:
			"-rom":
				if i + 1 < args.size():
					rom_arg = args[i + 1].replace("\\", "/")
					print("ROM argument found: ", rom_arg)
	if rom_arg != "" and handle_rom(rom_arg):
		return
	
	# Fallback: local ROM
	var local_rom := find_local_rom(OS.get_executable_path().get_base_dir())
	if local_rom == "":
		# On phones, players can copy the ROM into the game's own folder instead.
		local_rom = find_local_rom(Global.config_path)
	if local_rom != "" and handle_rom(local_rom):
		return
	
	# Otherwise wait for dropped/selected files
	# SkyanUltra: Added button to select files for convenience
	get_window().files_dropped.connect(on_file_dropped)
	file_dialog.canceled.connect(file_prompt_closed)
	%SelectRom.pressed.connect(file_prompt_open)
	setup_other_devices()
	await get_tree().physics_frame

	# Window setup
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)

## A second button, for players who already imported on another device.
func setup_other_devices() -> void:
	other_devices.text = tr("IMPORT_TITLE") + "..."
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		other_devices.set_anchor(side, %SelectRom.get_anchor(side), true)
		other_devices.set_offset(side, %SelectRom.get_offset(side))
	other_devices.offset_top += 26
	other_devices.offset_bottom += 26
	%DefaultText.add_child(other_devices)
	# With two buttons, the accept button presses whichever is selected.
	%SelectRom.shortcut = null
	for button: Button in [%SelectRom, other_devices]:
		button.add_theme_stylebox_override("focus", button.get_theme_stylebox("hover"))
		button.mouse_entered.connect(button.grab_focus)
	%SelectRom.grab_focus()
	var layer := CanvasLayer.new()
	add_child(layer)
	for menu: FormMenu in [import_menu, account_menu]:
		menu.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(menu)
	account_menu.only_sign_in = true
	other_devices.pressed.connect(open_other_devices)
	import_menu.account_chosen.connect(account_menu.open)
	account_menu.closed.connect(import_menu.open)
	import_menu.closed.connect(back_to_buttons)
	import_menu.received.connect(copy_received)

func open_other_devices() -> void:
	set_buttons(false)
	import_menu.open()

func set_buttons(enabled: bool) -> void:
	for button: Button in [%SelectRom, other_devices]:
		button.disabled = not enabled
		button.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE

func back_to_buttons() -> void:
	# The press that closed the menu shouldn't also press a button, and the import may just have arrived.
	await get_tree().process_frame
	if not verified_already:
		set_buttons(true)
		other_devices.grab_focus()

func copy_received(bytes: PackedByteArray, from_drive: bool) -> void:
	if store_copy(bytes):
		Global.rom_path = Global.ROM_PATH
		verified(not from_drive)
	else:
		error()

func find_local_rom(folder: String) -> String:
	var dir := DirAccess.open(folder)
	if not dir:
		return ""
	for file_name in dir.get_files():
		if file_name.to_lower().ends_with(".nes"):
			return folder.path_join(file_name)
	return ""
  
func on_file_dropped(files: PackedStringArray) -> void:
	if import_menu.visible or account_menu.visible or verified_already:
		return
	for file in files:
		if handle_rom(file, true):
			return
	error()
	
func file_prompt_open() -> void:
	if WebFiles.is_web():
		WebFiles.pick(".nes,.zip", func(file: Dictionary): file_from_page(file.name, file.bytes))
		return
	$FileDialog.show()
	%SelectRom.disabled = true
	
func file_prompt_closed() -> void:
	%SelectRom.disabled = false

## The page only has what's in the file, so it becomes a file of the game's own first.
func file_from_page(file_name: String, bytes: PackedByteArray) -> void:
	if verified_already:
		return
	var path := "user://chosen." + file_name.get_extension().to_lower()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		error()
		return
	file.store_buffer(bytes)
	file.close()
	handle_rom(path, true)
	DirAccess.remove_absolute(path)

func file_chosen(path: String) -> void:
	handle_rom(path, true)

func handle_rom(path: String, by_player := false) -> bool:
	file_prompt_closed()
	if path.get_extension() in ["zip", "7z", "rar", "tar", "gz", "gzip", "bz2"]:
		zip_error()
		return false
	if not is_valid_rom(path):
		if path.get_extension() in ["nes", "nez", "fds", "qd", "unf", "unif", "nsf", "nsfe"]:
			error()
		else: extension_error()
		return false
	Global.rom_path = path
	# A page throws away a dropped or chosen file right after this, before the pictures are made from it.
	if copy_rom(path) and WebFiles.is_web():
		Global.rom_path = Global.ROM_PATH
	verified(by_player)
	return true

func copy_rom(file_path: String) -> bool:
	# Read and written by hand, because files picked on Android are not plain paths.
	return store_copy(FileAccess.get_file_as_bytes(file_path))

func store_copy(bytes: PackedByteArray) -> bool:
	var copy := FileAccess.open(Global.ROM_PATH, FileAccess.WRITE)
	if not copy:
		return false
	var stored := copy.store_buffer(bytes)
	copy.close()
	return stored

static func get_hash(file_path: String) -> String:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if not file:
		return ""
	return hash_of(file.get_buffer(40976))

static func hash_of(bytes: PackedByteArray) -> String:
	var data := bytes.slice(16, 40976)
	return Marshalls.raw_to_base64(data).sha256_text()

static func is_valid_copy(bytes: PackedByteArray) -> bool:
	return hash_of(bytes) in VALID_HASHES

static func is_valid_rom(rom_path := "") -> bool:
	return get_hash(rom_path) in VALID_HASHES


func error() -> void:
	%Error.show()
	%ZipError.hide()
	%ExtensionError.hide()
	$ErrorSFX.play()

func zip_error() -> void:
	%ZipError.show()
	%Error.hide()
	%ExtensionError.hide()
	$ErrorSFX.play()
	
func extension_error() -> void:
	%ExtensionError.show()
	%Error.hide()
	%ZipError.hide()
	$ErrorSFX.play()

func verified(offer := false) -> void:
	verified_already = true
	$BGM.queue_free()
	%DefaultText.queue_free()
	%SuccessMSG.show()
	$SuccessSFX.play()
	await get_tree().create_timer(3, false).timeout
	if offer:
		await offer_other_devices()

	var target_scene := "res://Scenes/Levels/TitleScreen.tscn"
	if not Global.rom_assets_exist:
		target_scene = "res://Scenes/Levels/RomResourceGenerator.tscn"
	Global.transition_to_scene(target_scene)

## Asks once whether the player's other devices should be able to get this copy too.
func offer_other_devices() -> void:
	if AccountManager.is_signed_in():
		await ImportTransfer.refresh()
		if ImportTransfer.is_linked() or not ImportTransfer.can_link():
			return
	elif not AccountManager.is_available():
		return
	%SuccessMSG.hide()
	import_menu.offering = true
	import_menu.open()
	await import_menu.closed

func _exit_tree() -> void:
	Global.get_node("GameHUD").show()

func create_file_pointer(file_path: String) -> void:
	var pointer := FileAccess.open(Global.ROM_POINTER_PATH, FileAccess.WRITE)
	if pointer:
		pointer.store_string(file_path)
		pointer.close()
