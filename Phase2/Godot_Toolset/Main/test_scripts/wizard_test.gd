#ITEM CREATION WIZARD TEST:
#	Instantiates the item wizard scene, fills the form, adds genre override cards
#	and use cards, edits and removes them, and reopens a fresh wizard to check
#	what it shows.
#	Run: godot3 --no-window --path Main res://test_scripts/wizard_test.tscn

extends Node

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const WIZARD = preload("res://screens/wizards/item_creation/item_creation_wizard.tscn")

const PATH := "user://wizard_test/items.json"
const CARDS := "Scroll/VBox/OverridesContainer"
const USES := "Scroll/VBox/UsesContainer"

var failures = 0


func _ready() -> void:
	print("--- item creation wizard test ---")
	var dir = Directory.new()
	if dir.dir_exists("user://wizard_test"):
		dir.remove(PATH)

	var wizard = WIZARD.instance()
	add_child(wizard)

	wizard.get_node("Scroll/VBox/PathRow/PathEdit").text = PATH
	wizard._reload_items()
	wizard.get_node("Scroll/VBox/IdRow/IdEdit").text = "test_wand"
	wizard.get_node("Scroll/VBox/NameRow/NameEdit").text = "Test Wand"
	wizard.get_node("Scroll/VBox/DescRow/DescEdit").text = "A stub of ash."
	wizard.get_node("Scroll/VBox/WeaponCheck").pressed = true
	wizard.get_node("Scroll/VBox/WeaponFields/DamageEdit").text = "2D"
	wizard.get_node("Scroll/VBox/WeaponFields/RangedCheck").pressed = true
	wizard.get_node("Scroll/VBox/WeaponFields/MaxRangeSpin").value = 30
	wizard.get_node("Scroll/VBox/EquipCheck").pressed = true

	# One genre override card.
	wizard._on_add_override()
	_check(wizard.get_node(CARDS).get_child_count() == 1, "add creates a genre card")
	var card = wizard.get_node(CARDS).get_child(0)
	card.select_genre("SCIENCE_FICTION")
	card.name_edit.text = "Arc Pistol"
	card.desc_edit.text = "A pulsewand."

	# One use card.
	wizard._on_add_use()
	_check(wizard.get_node(USES).get_child_count() == 1, "add creates a use card")
	var use_card = wizard.get_node(USES).get_child(0)
	use_card.verb_edit.text = "zap"
	use_card.success_edit.text = "A bolt leaps from the coil."

	wizard._on_save()
	var status = wizard.get_node("CommitRow/StatusLabel").text
	_check(status.find("Saved") >= 0, "wizard reports saved: " + status)

	var api = ItemDocument.new()
	var loaded = api.load_path(PATH)
	_check(loaded.ok, "wizard output loads")
	_check(loaded.doc["definitions"].size() == 1, "one definition written")
	var definition = loaded.doc["definitions"][0]
	_check(not definition.has("genre"), "no genre field on the item")
	_check(definition["id"] == "test_wand", "id written")
	_check(definition["name"]["default"] == "Test Wand", "default name written")
	_check(definition["description"]["default"] == "A stub of ash.", "default description written")
	_check(definition["name"]["overrides"].size() == 1, "one genre name written")
	_check(definition["name"]["overrides"][0]["genre"][0] == "SCIENCE_FICTION", "override genre written")
	_check(definition["name"]["overrides"][0]["value"] == "Arc Pistol", "override name written")
	_check(definition["description"]["overrides"].size() == 1, "one genre description written")
	_check(definition["aspects"]["weapon"]["damage"]["raw"] == "2D", "damage written")
	_check(definition["aspects"]["weapon"]["range"]["max_range"] == 30, "range written")
	_check(definition["aspects"]["equip"]["slot"] == "hand", "slot written")
	_check(definition["uses"].size() == 1, "one use written")
	_check(definition["uses"][0]["id"] == "zap", "use verb written")
	_check(definition["uses"][0]["description"]["success"]["default"].find("bolt") >= 0, "use success text written")

	# Saving the same id again updates in place and keeps the cards' contents.
	wizard.get_node("Scroll/VBox/NameRow/NameEdit").text = "Test Wand II"
	wizard._on_save()
	var reloaded = api.load_path(PATH)
	_check(reloaded.doc["definitions"].size() == 1, "second save updates by id")
	_check(reloaded.doc["definitions"][0]["name"]["default"] == "Test Wand II", "updated name lands")
	_check(reloaded.doc["definitions"][0]["name"]["overrides"].size() == 1, "override survives the update")
	_check(reloaded.doc["definitions"][0]["uses"].size() == 1, "use survives the update")

	# A fresh wizard must draw the cards.
	var reopened = WIZARD.instance()
	add_child(reopened)
	reopened.get_node("Scroll/VBox/PathRow/PathEdit").text = PATH
	reopened._reload_items()
	_check(reopened.get_node("Scroll/VBox/ItemsRow/ItemsOption").get_item_count() == 1, "reopened selector lists the item")
	_check(reopened.get_node(CARDS).get_child_count() == 1, "reopened form draws one genre card")
	var reopened_card = reopened.get_node(CARDS).get_child(0)
	_check(reopened_card.genre() == "SCIENCE_FICTION", "reopened genre card shows the genre")
	_check(reopened_card.name_edit.text == "Arc Pistol", "reopened genre card shows the name")
	_check(reopened.get_node(USES).get_child_count() == 1, "reopened form draws one use card")
	var reopened_use = reopened.get_node(USES).get_child(0)
	_check(reopened_use.verb_edit.text == "zap", "reopened use card shows the verb")
	_check(reopened_use.success_edit.text.find("bolt") >= 0, "reopened use card shows the success text")
	_check(reopened.get_node("Scroll/VBox/WeaponCheck").pressed, "reopened form shows the weapon aspect")
	_check(reopened.get_node("Scroll/VBox/WeaponFields/MaxRangeSpin").value == 30, "reopened form shows the range")

	# A second use.
	reopened._on_add_use()
	_check(reopened.get_node(USES).get_child_count() == 2, "second use card added")
	var second_use = reopened.get_node(USES).get_child(1)
	second_use.verb_edit.text = "fire"
	second_use.success_edit.text = "The coil spits flame."
	reopened._on_save()
	var two = api.load_path(PATH)
	_check(two.doc["definitions"][0]["uses"].size() == 2, "second use saved")
	_check(two.doc["definitions"][0]["uses"][0]["id"] == "zap", "first use kept")
	_check(two.doc["definitions"][0]["uses"][1]["id"] == "fire", "second use stored")

	# Two uses with the same verb are refused.
	var clash_card = reopened.get_node(USES).get_child(1)
	clash_card.verb_edit.text = "zap"
	reopened._on_save()
	var clash_status = reopened.get_node("CommitRow/StatusLabel").text
	_check(clash_status.find("Not saved") >= 0, "duplicate verb is refused: " + clash_status.replace("\n", " / "))
	clash_card.verb_edit.text = "fire"

	# A use key the form does not show must survive an edit.
	var seeded = api.load_path(PATH)
	var seeded_doc = seeded.doc.duplicate(true)
	seeded_doc["definitions"][0]["uses"][1]["effect"] = {
		"stats": ["Health"],
		"amount": {"raw": "-1D", "backend": null}
	}
	var seeded_save = api.save_path(PATH, seeded.doc, seeded.revision, seeded_doc, ["definitions"])
	_check(seeded_save.ok, "use effect seeded")

	var preserver = WIZARD.instance()
	add_child(preserver)
	preserver.get_node("Scroll/VBox/PathRow/PathEdit").text = PATH
	preserver._reload_items()
	var preserve_use = preserver.get_node(USES).get_child(1)
	preserve_use.success_edit.text = "The coil spits flame and sparks."
	preserver._on_save()
	var after = api.load_path(PATH)
	var uses = after.doc["definitions"][0]["uses"]
	_check(uses.size() == 2, "both uses still there after the edit")
	_check(uses[1].has("effect"), "unshown use key survives")
	_check(uses[1]["effect"]["amount"]["raw"] == "-1D", "unshown use key is intact")
	_check(uses[1]["description"]["success"]["default"].find("sparks") >= 0, "edited text landed")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)