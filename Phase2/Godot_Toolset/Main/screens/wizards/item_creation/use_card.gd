#USE CARD:
#	One use of an item: the verb and the text shown when it works, plus the
#	button that removes this card.
#	The card authors a subset for now. Anything else the use already carried -
#	resolution, consumes, effect, failure and empty texts - is held and written
#	back untouched, so editing a use never loses what the form cannot show.

extends PanelContainer

signal remove_requested(card)

onready var verb_edit = get_node("VBox/VerbRow/VerbEdit")
onready var success_edit = get_node("VBox/SuccessRow/SuccessEdit")
onready var remove_button = get_node("VBox/VerbRow/RemoveButton")

var preserved = {}


func _ready() -> void:
	remove_button.connect("pressed", self, "_on_remove_pressed")


func load_use(use: Dictionary) -> void:
	preserved = {}
	for key in use.keys():
		if key == "id":
			continue
		preserved[key] = use[key].duplicate(true) if typeof(use[key]) == TYPE_DICTIONARY or typeof(use[key]) == TYPE_ARRAY else use[key]
	verb_edit.text = str(use.get("id", ""))
	var description = preserved.get("description", {})
	var success = description.get("success", {})
	success_edit.text = str(success.get("default", ""))


func record() -> Dictionary:
	var use = preserved.duplicate(true)
	var verb = verb_edit.text.strip_edges().to_lower()
	if verb != "":
		use["id"] = verb

	var description = use.get("description", {})
	if typeof(description) != TYPE_DICTIONARY:
		description = {}
	else:
		description = description.duplicate(true)
	var success = success_edit.text.strip_edges()
	if success != "":
		description["success"] = {"default": success}
	elif description.has("success"):
		description.erase("success")
	if description.empty():
		use.erase("description")
	else:
		use["description"] = description
	return use


func _on_remove_pressed() -> void:
	emit_signal("remove_requested", self)