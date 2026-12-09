#CARD GROUP:
#	A column of cards of one kind, which is what a form's genre overrides and its
#	uses are: the group makes them, clears them, and takes one out when the card's
#	own button asks. The screen that holds the cards says what one of them is
#	filled with, and which of its fields is an edit; the group owns how a card is
#	made and how one goes, which both kinds do the same way.
#	Removal is the reason this is a thing rather than four functions in a form. A
#	card is taken out of the tree and queued, never freed at once: the card's own
#	remove button is what asks, and Godot refuses to free the object that is
#	emitting the signal it is in the middle of. A card freed at that moment stays
#	in the tree - widgets, signals and all - outside the form that made it.

extends Reference

# Emitted after a card has gone, so the screen holding it can say the document
# changed.
signal removed

var scene = null
var container = null


func _init(card_scene, card_container) -> void:
	scene = card_scene
	container = card_container


# Makes a card and adds it to the group, and hands it back to be wired and filled.
func add() -> Control:
	var card = scene.instance()
	container.add_child(card)
	card.connect("remove_requested", self, "_on_card_removed")
	return card


func remove(card) -> void:
	container.remove_child(card)
	card.queue_free()


func clear() -> void:
	for card in cards():
		remove(card)


func cards() -> Array:
	return container.get_children()


func _on_card_removed(card) -> void:
	remove(card)
	emit_signal("removed")
