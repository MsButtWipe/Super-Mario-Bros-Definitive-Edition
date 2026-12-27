extends Control
## One choice on the "How many players?" screen: that many characters next to each other, with a spotlight on them
## while they are chosen. They are the ones that the players had the last time.

const LIGHT := preload("res://Assets/Sprites/UI/CharacterSelectSpotlight.png")
## Shown until the pictures of the chosen look are there.
const FIRST_FRAMES := preload("res://Resources/SpriteFrames/Player/Mario/Small.tres")
const LIGHT_COLOUR := Color("f73910")
const UNLIT := Color(0.35, 0.35, 0.35)
const STEP := 16.0
const FLOOR := 46.0

var light := TextureRect.new()
var characters: Array[PlayerSprite] = []
var number: Label

func _init(count: int, label: Label) -> void:
	custom_minimum_size = Vector2(maxf(48, count * STEP + 12), 62)
	mouse_filter = Control.MOUSE_FILTER_STOP
	light.texture = LIGHT
	light.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	light.size = Vector2(custom_minimum_size.x, 48)
	light.self_modulate = LIGHT_COLOUR
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(light)
	for id in count:
		var character := PlayerSprite.new()
		var setter := ResourceSetterNew.new()
		setter.use_cache = false
		character.add_child(setter)
		character.resource_setter = setter
		character.player_id = id
		character.force_power_state = "0"
		character.sprite_frames = FIRST_FRAMES
		character.animation = &"FaceForward"
		character.position = Vector2(custom_minimum_size.x / 2 + (id - (count - 1) / 2.0) * STEP, FLOOR)
		characters.append(character)
		add_child(character)
	number = label
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.position = Vector2(0, 51)
	number.size = Vector2(custom_minimum_size.x, 10)
	add_child(number)

func choose(chosen: bool) -> void:
	light.visible = chosen
	for character in characters:
		character.modulate = Color.WHITE if chosen else UNLIT
		character.play(&"Pose" if chosen else &"FaceForward")
