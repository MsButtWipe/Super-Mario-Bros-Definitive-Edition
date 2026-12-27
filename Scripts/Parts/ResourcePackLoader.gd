extends Node
const WebFiles := preload("res://Scripts/Parts/WebFiles.gd")
const RESOURCE_PACK_CONTAINER = preload("uid://lggi3b4310yl")

var resource_packs := []
var containers := []


func _ready() -> void:
	get_resource_packs()

func open_folder() -> void:
	WebFiles.open_folder(Global.config_path.path_join("resource_packs"), ".zip", get_resource_packs)

func get_resource_packs() -> void:
	for i in containers:
		get_parent().options.erase(i)
		i.queue_free()
	containers = []
	resource_packs = []
	for i in DirAccess.get_directories_at(Global.config_path.path_join("resource_packs")):
		resource_packs.append(i)
	for i in resource_packs:
		var pack_info_path = Global.config_path.path_join("resource_packs/" + i + "/pack_info.json")
		if FileAccess.file_exists(pack_info_path) and i != Global.ROM_PACK_NAME:
			create_container(Global.config_path.path_join("resource_packs/" + i))

func create_container(resource_pack := "") -> void:
	var container = RESOURCE_PACK_CONTAINER.instantiate()
	container.pack_json = JSONParser.parse_to_dict(resource_pack + "/pack_info.json")
	if FileAccess.file_exists(resource_pack + "/config.json"):
		container.config = JSONParser.parse_to_dict(resource_pack + "/config.json")
		container.config_path = resource_pack + "/config.json"
	if FileAccess.file_exists(resource_pack + "/icon.png"):
		var image = Image.new()
		image.load(resource_pack + "/icon.png")
		container.icon = ImageTexture.create_from_image(image)
	elif FileAccess.file_exists(resource_pack + "/icon.gif"):
		# The GIF library is not available on every platform, so it can't be named directly.
		if Engine.has_singleton("GifManager"):
			container.icon = Engine.get_singleton("GifManager").animated_texture_from_file(resource_pack + "/icon.gif")
	container.pack_id = resource_pack.replace(Global.config_path.path_join("resource_packs"), "").trim_prefix("/")
	$"../ScrollContainer/VBoxContainer".add_child(container)
	containers.append(container)
	container.add_to_group("Options")
	container.open_config.connect(owner.open_pack_config_menu)
	get_parent().options.append(container)
