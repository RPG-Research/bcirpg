#GENRE OVERRIDE CARD:
#	One genre override: a genre, a name and a description, plus the button that
#	removes this card. The widgets are the record; there is nothing to apply.
#	The wizard owns the list and does the validation.

extends PanelContainer

signal remove_requested(card)

onready var genre_option = get_node("VBox/GenreRow/GenreOption")
onready var name_edit = get_node("VBox/NameRow/NameEdit")
onready var desc_edit = get_node("VBox/DescRow/DescEdit")
onready var remove_button = get_node("VBox/GenreRow/RemoveButton")


func _ready() -> void:
	remove_button.connect("pressed", self, "_on_remove_pressed")


func set_genres(genres: Array) -> void:
	var current = genre()
	genre_option.clear()
	genre_option.add_item("(choose)")
	for genre in genres:
		genre_option.add_item(str(genre))
	select_genre(current)


func select_genre(genre: String) -> void:
	if genre == "":
		genre_option.select(0)
		return
	for i in range(genre_option.get_item_count()):
		if genre_option.get_item_text(i) == genre:
			genre_option.select(i)
			return
	genre_option.add_item(genre)
	genre_option.select(genre_option.get_item_count() - 1)


func genre() -> String:
	var index = genre_option.get_selected()
	if index <= 0:
		return ""
	return genre_option.get_item_text(index)


func load_record(record: Dictionary) -> void:
	select_genre(str(record.get("genre", "")))
	name_edit.text = str(record.get("name", ""))
	desc_edit.text = str(record.get("description", ""))


func record() -> Dictionary:
	return {
		"genre": genre(),
		"name": name_edit.text.strip_edges(),
		"description": desc_edit.text.strip_edges()
	}


func _on_remove_pressed() -> void:
	emit_signal("remove_requested", self)