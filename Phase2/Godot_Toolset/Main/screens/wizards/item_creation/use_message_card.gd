#USE MESSAGE CARD:
#	One genre's words for a use: the genre, and the text that use shows in it when
#	it succeeds, when it fails and when it is spent. One card per genre rather than
#	one per message, because the genre is the thing being said and the three
#	messages are one author's answer for it - the same reason the item's name and
#	description are one card (ItemSchemas.md §7).
#	The widgets are the record; there is nothing to apply. The use card owns the
#	list and does the validation.

extends PanelContainer

const GenrePicker = preload("res://user_interface/genre_picker.gd")
const RowState = preload("res://user_interface/row_state.gd")

signal remove_requested(card)

onready var genre_option = get_node("VBox/GenreRow/GenreOption")
onready var success_edit = get_node("VBox/SuccessRow/SuccessEdit")
onready var failure_row = get_node("VBox/FailureRow")
onready var failure_edit = get_node("VBox/FailureRow/FailureEdit")
onready var empty_edit = get_node("VBox/EmptyRow/EmptyEdit")
onready var remove_button = get_node("VBox/GenreRow/RemoveButton")


func _ready() -> void:
	remove_button.connect("pressed", self, "_on_remove_pressed")


func set_genres(genres: Array) -> void:
	GenrePicker.fill(genre_option, genres, genre())


func select_genre(genre: String) -> void:
	GenrePicker.choose(genre_option, genre)


func genre() -> String:
	return GenrePicker.chosen(genre_option)


#FUNCTION: Whether this genre's failure text can be reached at all
#Params: true while the use's resolution is one that can fail
#Returns: nothing
#Notes: A use that always succeeds has no failure to show, so the field greys out
#	rather than vanishing - the text already typed stays where the author can see
#	it while the resolution is switched (ItemSchemas.md §3's table). What is
#	written is the use card's business: an unreachable failure is written by
#	nothing, so it comes out of the record.
func set_failure_live(on: bool) -> void:
	RowState.enabled(failure_row, on)


func load_record(record: Dictionary) -> void:
	select_genre(str(record.get("genre", "")))
	success_edit.text = str(record.get("success", ""))
	failure_edit.text = str(record.get("failure", ""))
	empty_edit.text = str(record.get("empty", ""))


func record() -> Dictionary:
	return {
		"genre": genre(),
		"success": success_edit.text.strip_edges(),
		"failure": failure_edit.text.strip_edges(),
		"empty": empty_edit.text.strip_edges()
	}


func _on_remove_pressed() -> void:
	emit_signal("remove_requested", self)
