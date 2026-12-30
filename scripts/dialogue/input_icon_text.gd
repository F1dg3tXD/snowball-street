class_name InputIconText
extends RefCounted
## Replaces [input_<action>] tokens in text with inline icons for the player's
## current input device (see InputIcons). Used by dialogue lines, the tutorial
## coach speech bubble and the dialogue balloon hint row, following the
## GunSword project's DialogueIconLabel / InputIconText pattern.

const ICON_DEFAULT_SIZE := 24
const TOKEN_PATTERN := r"\[input_([A-Za-z0-9_]+)\]"


static func process(text: String, icon_size: int = ICON_DEFAULT_SIZE) -> String:
	if not text.contains("[input_"):
		return text
	var icons := _icons()
	if icons == null:
		return text
	var regex := RegEx.create_from_string(TOKEN_PATTERN)
	var result := text
	for token_match: RegExMatch in regex.search_all(text):
		result = result.replace(token_match.get_string(), _icon_bbcode(icons, token_match.get_string(1), icon_size))
	return result


static func _icon_bbcode(icons: Node, action: String, icon_size: int) -> String:
	var path: String = str(icons.call("icon_path", action))
	if path == "":
		return action
	return "[img width=%d height=%d]%s[/img]" % [icon_size, icon_size, path]


static func _icons() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("InputIcons")
