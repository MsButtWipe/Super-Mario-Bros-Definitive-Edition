extends VBoxContainer

var page_number := 1
@onready var http_request: HTTPRequest = $HTTPRequest
@onready var loading: Label = $LoadingMSG
@onready var separator: HSeparator = $HSeparator

const WebFiles := preload("res://Scripts/Parts/WebFiles.gd")
const LSS_URL := "https://levelsharesquare.com"

signal closed
signal level_selected(container: OnlineLevelContainer)

var list := {}
const ONLINE_LEVEL_CONTAINER = preload("uid://cr2pku7fjkgpo")

var filter = 0
var selected_lvl_idx := -1
var order := 0
var search := ""
static var number_of_pages := -1

## On a touch screen the page can also be changed below the levels.
var page_below: Control = null
var page_changes := 0

const PAGE_DELAY := 0.4

func _ready() -> void:
	set_process(false)
	if TouchControls.enabled:
		use_touch_layout()

## The options scroll away with the levels, so that these get the whole height, and everything is easier to hit.
func use_touch_layout() -> void:
	var list_node: Control = %OnlineLevelList
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_node.get_parent().add_child(column)
	var options: Control = $VBoxContainer
	for part: Control in [options, separator, loading, %OverloadMSG, %ErrorMSG, %SearchFail, list_node]:
		part.reparent(column, false)
	page_below = preload("res://Scenes/Parts/SelectableOptionLabel.tscn").instantiate()
	page_below.title = %Page.title
	page_below.values = %Page.values
	page_below.value_changed.connect(func(index: int):
		%Page.selected_index = index
		set_page(index))
	page_below.hide()
	column.add_child(page_below)
	for option: Control in [%RefreshList, %Sort, %Order, %Page, page_below]:
		option.custom_minimum_size.y = 22
		if option.has_node("Value"):
			option.always_show_arrows = true
			for label: Label in [option.get_node("Title"), option.get_node("Value")]:
				label.size_flags_vertical = Control.SIZE_EXPAND_FILL
				label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			option.get_node("Value").size_flags_horizontal = Control.SIZE_EXPAND_FILL
			option.get_node("Value").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	%RefreshList.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func open(refresh_list := true) -> void:
	show()
	if refresh_list:
		grab_levels()
	await get_tree().physics_frame
	if selected_lvl_idx >= 0:
		%OnlineLevelList.get_child(selected_lvl_idx).grab_focus()
	else:
		%RefreshList.grab_focus()
	set_process(true)

func _process(_delta: float) -> void:
	if (Global.multibind_action_just_pressed("ui_back") || Input.is_action_just_pressed("mb_right")) and CustomLineEdit.editing == false:
		closed.emit()
		close()

func close() -> void:
	set_process(false)
	hide()

func grab_levels() -> void:
	selected_lvl_idx = -1
	page_changes += 1
	if page_below != null:
		page_below.hide()
		$ScrollContainer.scroll_vertical = 0
	%OverloadMSG.hide()
	%ErrorMSG.hide()
	%SearchFail.hide()
	http_request.cancel_request()
	for i in %OnlineLevelList.get_children():
		i.queue_free()
	loading.show()
	var filter_str = ["", "", "&sort=plays", "&sort=rating"][filter]
	var get_type = ["featured?", "get?", "get?", "get?"][filter]
	var page_str = "&page=" + str(page_number)
	var search_query = "&name=" + search.uri_encode()
	var url = LSS_URL + "/api/levels/filter/" + get_type + "game=" + str(Global.LSS_GAME_ID) + "&authors=1" + filter_str + page_str + "&sortType=" + str(order) + search_query
	http_request.request(WebFiles.level_site(url), [], HTTPClient.METHOD_GET)

func level_list_retrieved(result := 0, response_code := 0, headers: PackedStringArray = [], body: PackedByteArray = []) -> void:
	loading.hide()
	var string = body.get_string_from_utf8()
	if response_code == HTTPClient.RESPONSE_BAD_REQUEST and search != "":
		%SearchFail.show()
		return
	if response_code != HTTPClient.RESPONSE_OK:
		%ErrorMSG.show()
		return
	if string == "Too many requests, please slow down!":
		%OverloadMSG.show()
		return
	var json = JSON.parse_string(string)
	list = json
	spawn_containers()
	%Page.values.clear()
	number_of_pages = json.numberOfPages
	setup_page_numbers()
	if page_below != null:
		page_below.selected_index = %Page.selected_index
		page_below.visible = number_of_pages > 1

func setup_page_numbers() -> void:
	for i in number_of_pages:
		%Page.values.append(str(int(i + 1)))

func spawn_containers() -> void:
	separator.show()
	for i in list.levels:
		var container = ONLINE_LEVEL_CONTAINER.instantiate()
		container.level_name = i.name
		if i.has("status"):
			container.featured = i.status == "Featured"
		container.level_author = i.author.username
		container.difficulty = i.difficulty
		container.level_id = i._id
		container.ratings = i.rates
		container.level_selected.connect(show_info)
		if i.has("thumbnail"):
			if i.thumbnail != null:
				container.thumbnail_url = i.thumbnail
		%OnlineLevelList.add_child(container)
		if page_below != null:
			# Nothing is chosen before a tap opens it, so long names always move.
			for text in container.find_children("*", "AutoScrollContainer", true, false):
				text.set_focused(true)

func show_info(container: OnlineLevelContainer) -> void:
	selected_lvl_idx = container.get_index()
	level_selected.emit(container)

func set_filter(filter_idx := 0) -> void:
	filter = filter_idx
	go_to_first_page()
	grab_levels()

func set_page(page_idx := 0) -> void:
	page_number = page_idx + 1
	# Going through several pages only loads the last one.
	page_changes += 1
	var change := page_changes
	await get_tree().create_timer(PAGE_DELAY).timeout
	if change == page_changes:
		grab_levels()

func go_to_first_page() -> void:
	page_number = 1
	%Page.selected_index = 0

func set_order(order_idx := 0) -> void:
	order = [-1, 1][order_idx]
	grab_levels()

func set_search(search_query := "") -> void:
	search = search_query
	go_to_first_page()
	grab_levels()
