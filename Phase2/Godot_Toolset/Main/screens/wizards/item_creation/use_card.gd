#USE:
#	One use of an item: the verb and the text shown when it works, plus the
#	button that removes this use.
#	The card authors a subset for now: the verb, and the default text of the
#	success message. The genre overrides that message also carries, and
#	anything else the use already had - resolution, consumes, effect, failure
#	and empty texts - are held and written back untouched, so editing a use
#	never loses what the form cannot show.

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
		preserved[key] = (
			use[key].duplicate(true)
			if typeof(use[key]) == TYPE_DICTIONARY or typeof(use[key]) == TYPE_ARRAY
			else use[key])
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
	var message = description.get("success", {})
	var held_more = false
	if typeof(message) == TYPE_DICTIONARY:
		for key in message.keys():
			if key != "default":
				held_more = true
	else:
		message = {}
	var success = success_edit.text.strip_edges()
	# The drawn field is the message's default, so only that is written; a
	# message that also carries text the form does not show stays in the record
	# even when the default is left empty.
	if success != "" or held_more:
		message["default"] = success
		description["success"] = message
	elif description.has("success"):
		description.erase("success")
	if description.empty():
		use.erase("description")
	else:
		use["description"] = description
	return use


func _on_remove_pressed() -> void:
	emit_signal("remove_requested", self)