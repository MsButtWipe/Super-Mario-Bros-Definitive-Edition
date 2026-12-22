class_name PretendBrowser
## Links the drive like a player would in the browser: opens the page, presses the button, and agrees at the pretend Google.

static func agree(url: String) -> void:
	var page := await fetch(url)
	var href := RegEx.create_from_string("href=\"([^\"]+)\"").search(page)
	if href != null:
		await fetch(href.get_string(1).replace("&#38;", "&"))

static func fetch(url: String) -> String:
	var http := HTTPRequest.new()
	AccountManager.add_child(http)
	http.request(url)
	var response: Array = await http.request_completed
	http.queue_free()
	return response[3].get_string_from_utf8()
