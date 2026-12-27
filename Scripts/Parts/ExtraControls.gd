extends RefCounted
## The controls of the extra moves and the portal gun.
## The settings load this before anything else, so it may not name the classes of the player and the enemies.

## Controls that the original game has no use for, with the key and the controller buttons they start with.
const CONTROLS := {
	"spin_jump": [KEY_C, [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]],
	"portal_blue": [KEY_V, [JOY_AXIS_TRIGGER_LEFT]],
	"portal_orange": [KEY_B, [JOY_AXIS_TRIGGER_RIGHT]],
	"portal_reset": [KEY_R, [JOY_BUTTON_LEFT_STICK]],
}

## Loading the controls again forgets these, so this is called every time.
static func add_controls() -> void:
	for control: String in CONTROLS:
		for id in ["0", "1", "2", "3", "s"]:
			var action := "%s_%s" % [control, id]
			if InputMap.has_action(action):
				continue
			InputMap.add_action(action, 0.5)
			if id == "s":
				continue
			if id == "0":
				var key := InputEventKey.new()
				key.keycode = CONTROLS[control][0]
				InputMap.action_add_event(action, key)
			for button: int in CONTROLS[control][1]:
				var event: InputEvent
				if control in ["spin_jump", "portal_reset"]:
					event = InputEventJoypadButton.new()
					event.button_index = button
				else:
					event = InputEventJoypadMotion.new()
					event.axis = button
					event.axis_value = 1.0
				event.device = int(id)
				InputMap.action_add_event(action, event)
