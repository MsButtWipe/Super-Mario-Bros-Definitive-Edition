class_name PackNinePatch
extends NinePatchRect

@onready var resource_getter = ResourceGetter.new()

func _ready() -> void:
	update()
	Global.level_theme_changed.connect(update)

func update() -> void:
	# It can still be asked for after it left the screen.
	if not is_instance_valid(resource_getter):
		return
	texture = resource_getter.get_resource(texture)

func _exit_tree() -> void:
	resource_getter.free()
