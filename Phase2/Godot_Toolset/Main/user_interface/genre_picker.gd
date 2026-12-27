#GENRE PICKER:
#	The genre column of a card that says something per genre: what the picker
#	offers, and what it is showing. Static, because two card scenes draw it - an
#	item's name and description override, and a use's three messages - and a genre
#	is one name, so both offer it and read it the same way.
#	The list offered is the toolset's genres plus whatever else the file uses,
#	handed in by the screen that holds the cards. "(choose)" is the first item,
#	because a card with no genre is one the form refuses rather than one that
#	speaks for every genre. A genre the list does not name is added as it is read,
#	the way an option button holding a slot or a range does: the card shows what
#	the file says rather than quietly moving it to the first item.

extends Reference

const NONE := "(choose)"


# What the picker offers: the genres handed in, with `current` selected.
static func fill(option: OptionButton, genres: Array, current: String) -> void:
	option.clear()
	option.add_item(NONE)
	for genre in genres:
		option.add_item(str(genre))
	choose(option, current)


# Selects a genre, adding it when the list does not offer it.
static func choose(option: OptionButton, genre: String) -> void:
	if genre == "":
		option.select(0)
		return
	for i in range(option.get_item_count()):
		if option.get_item_text(i) == genre:
			option.select(i)
			return
	option.add_item(genre)
	option.select(option.get_item_count() - 1)


# The genre the picker is showing, or "" while nothing is chosen.
static func chosen(option: OptionButton) -> String:
	var index = option.get_selected()
	if index <= 0:
		return ""
	return option.get_item_text(index)
