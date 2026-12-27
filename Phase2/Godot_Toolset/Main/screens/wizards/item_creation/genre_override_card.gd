#GENRE OVERRIDE:
#	One genre override: a genre, a name and a description, plus the button that
#	removes this override. The widgets are the record; there is nothing to apply.
#	The wizard owns the list and does the validation.

extends PanelContainer

const GenrePicker = preload("res://user_interface/genre_picker.gd")

signal remove_requested(card)

onready var genre_option = get_node("VBox/GenreRow/GenreOption")
onready var name_edit = get_node("VBox/NameRow/NameEdit")
onready var desc_edit = get_node("VBox/DescRow/DescEdit")
onready var remove_button = get_node("VBox/GenreRow/RemoveButton")


func _ready() -> void:
	remove_button.connect("pressed", self, "_on_remove_pressed")


func set_genres(genres: Array) -> void:
	GenrePicker.fill(genre_option, genres, genre())


func select_genre(genre: String) -> void:
	GenrePicker.choose(genre_option, genre)


func genre() -> String:
	return GenrePicker.chosen(genre_option)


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