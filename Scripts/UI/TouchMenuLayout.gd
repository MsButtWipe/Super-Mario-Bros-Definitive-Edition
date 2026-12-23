class_name TouchMenuLayout
extends Node
## For phones and tablets: the title screen's logo on one side and its entries as big buttons on
## the other, and big buttons in the pause menu. Which side is chosen in the Touch settings.

enum Side { NORMAL, RIGHT, LEFT }
const BUTTON_HEIGHT := 30.0
const PAUSE_HEIGHT := 24.0
const GAP := 5
const MARGIN := 14.0
const LOGO_WIDTH := 176.0
## Below the score at the top.
const TOP := 36.0

var title: TitleScreen = null
var logo: Node2D = null
var lists: Array[Node] = []
var before: Array[Dictionary] = []
var shown_as := []

static func add_to_title(screen: TitleScreen) -> void:
	if TouchControls.enabled:
		var layout := TouchMenuLayout.new()
		layout.title = screen
		layout.logo = screen.get_node("Logo")
		layout.lists = screen.find_children("*", "VBoxContainer", true, false).filter(func(list): return list is TitleScreenOptions)
		screen.add_child(layout)

static func add_to_pause(menu: Control) -> TouchMenuLayout:
	if not TouchControls.enabled or menu.options.is_empty():
		return null
	var layout := TouchMenuLayout.new()
	layout.lists = [menu]
	menu.add_child(layout)
	return layout

## The menu has other entries now.
func start_over() -> void:
	put_back()
	shown_as = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(_delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var side: int = Settings.file.touch.menu_side
	var insets := TouchControls.picture_insets()
	var width := clampf(size.x * 0.36, 112, 190)
	# On a narrow picture there is no room beside the logo.
	if title != null and size.x < LOGO_WIDTH + width + MARGIN * 2 + insets.x + insets.y:
		side = Side.NORMAL
	if shown_as != [size, side, insets]:
		put_back()
		shown_as = [size, side, insets]
		if side != Side.NORMAL:
			for list in lists:
				make_buttons(list, side, width)
	if title != null:
		var middle := size.x / 2
		if side == Side.RIGHT:
			middle = (insets.x + size.x - width - MARGIN - insets.y) / 2
		elif side == Side.LEFT:
			middle = (size.x - insets.y + width + MARGIN + insets.x) / 2
		logo.position.x = (get_viewport().get_canvas_transform().affine_inverse() * Vector2(middle, 0)).x if side != Side.NORMAL else 0.0
		var in_list := title.active_options.active
		TouchControls.set_menu(in_list and side != Side.NORMAL, in_list and title.active_options.name == "Options1")

func _exit_tree() -> void:
	if title != null:
		TouchControls.set_menu(false, false)

func remember(node: Node, properties: Array) -> void:
	var values := {}
	for property: String in properties:
		values[property] = node.get(property)
	before.append({"node": node, "values": values})

func put_back() -> void:
	for entry in before:
		if is_instance_valid(entry.node):
			for property: String in entry.values:
				entry.node.set(property, entry.values[property])
	before.clear()

func make_buttons(list: Node, side: int, width: float) -> void:
	var in_title := title != null
	var insets := TouchControls.picture_insets()
	var box := list if in_title else (list.options[0] as Control).get_parent()
	if in_title:
		remember(box, ["anchor_left", "anchor_right", "anchor_top", "anchor_bottom", "offset_left", "offset_right", "offset_top", "offset_bottom", "grow_horizontal", "grow_vertical", "alignment"])
		var edge := 1.0 if side == Side.RIGHT else 0.0
		box.anchor_left = edge
		box.anchor_right = edge
		box.anchor_top = 0.0
		box.anchor_bottom = 1.0
		# Longer words, as in other languages, grow towards the middle.
		box.grow_horizontal = Control.GROW_DIRECTION_BEGIN if side == Side.RIGHT else Control.GROW_DIRECTION_END
		var start := MARGIN + (insets.y if side == Side.RIGHT else insets.x + 10)
		box.offset_left = -start - width if side == Side.RIGHT else start
		box.offset_right = -start if side == Side.RIGHT else start + width
		box.offset_top = TOP
		box.offset_bottom = -MARGIN
		box.alignment = BoxContainer.ALIGNMENT_CENTER
	remember(box, ["theme_override_constants/separation"])
	box.set("theme_override_constants/separation", GAP)
	for part in box.get_children():
		if part is Label:
			remember(part, ["size_flags_horizontal", "horizontal_alignment", "vertical_alignment", "custom_minimum_size", "theme_override_styles/normal"])
			part.size_flags_horizontal = Control.SIZE_FILL
			part.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			part.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			if part in list.options:
				part.custom_minimum_size = Vector2(0 if in_title else 100, BUTTON_HEIGHT if in_title else PAUSE_HEIGHT)
				part.set("theme_override_styles/normal", button_look())
		elif in_title and part.name == "Buffer":
			remember(part, ["visible"])
			part.visible = false

static func button_look() -> StyleBoxFlat:
	var look := StyleBoxFlat.new()
	look.bg_color = Color(0, 0, 0, 0.6)
	look.border_color = Color.WHITE
	look.set_border_width_all(1)
	look.anti_aliasing = false
	look.content_margin_left = 6
	look.content_margin_right = 6
	return look
