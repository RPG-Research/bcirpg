#HISTORY_VIEWER: 
# Controls output space -- will display the appropriate history array page. 
#	DKM TEMP: 5/15/22: what's here is replicated from the Game script for starting 
#		purposes. I have this working in experimental version -- will add this back
#		next. 

extends Control

onready var history_source = get_node("/root/History").historyScreensSingleton
onready var current_history = $Background/MarginContainer/Rows/GameInfo/CurrentHistory
onready var page_label = $Background/MarginContainer/Rows/Pager/Label_Page
onready var prev_page_button = $Background/MarginContainer/Rows/Pager/But_PrevPage
onready var next_page_button = $Background/MarginContainer/Rows/Pager/But_NextPage
#Which page of the history is showing: counted from zero, as the array is.
var current_history_page_no = 0

#Abstract class we instance when wanted in game as child of HistoryReference
const TextOutput = preload("res://UserInterface/Response.tscn")
const InputResponse = preload("res://UserInterface/InputResponse.tscn")


func _ready() -> void:
	print("Loaded history array size is: " + str(history_source.output_history_array.size()))
	show_page(0)
	
	$Background/MarginContainer/Rows/Header/But_Back.call_deferred("grab_focus")
	#DKM TEMP:
#	page_displayer.text = "1"
#	if(current_history.get_child_count() > 0):
#		current_history.remove_child(current_history.get_child(0))
#	var opening_res = history_source.output_history_array[0]
#	current_history.add_child(opening_res)

#Copies the response output to add to both current game output, and the 
#	history array. 
func add_display_to_game(response: Control):
	if(current_history.get_child_count() > 0):
		var prior_display = current_history.get_child(0)
		current_history.remove_child(prior_display)
		prior_display.queue_free()
	#Show a copy: the history array owns the original, and this scene frees its
	#	children when it closes.
	current_history.add_child(response.duplicate())
	
#The two buttons that page the history, each stepping one page and no further.
func _on_PrevPage_pressed() -> void:
	show_page(current_history_page_no - 1)


func _on_NextPage_pressed() -> void:
	show_page(current_history_page_no + 1)


#FUNCTION: Show one page of the history
#Params: page - the page to show, counted from zero
#Returns: Nothing; the page on screen is replaced, and the pager says which it is
#Notes: A page out of range is clamped rather than wrapped: the button that would
#	take the player past an end is disabled there, so the ends show themselves and
#	the count says how many pages there are.
func show_page(page: int) -> void:
	var pages = history_source.output_history_array.size()
	current_history_page_no = int(clamp(page, 0, max(pages - 1, 0)))
	if pages == 0:
		#A game the player has just started has not recorded anything yet. Paging an
		#	empty history used to index element 0 of nothing, so opening History from
		#	a new game failed; the screen says there is nothing instead.
		_show_page_text("No history yet.")
	else:
		add_display_to_game(history_source.output_history_array[current_history_page_no])
	var showing = current_history_page_no + 1 if pages > 0 else 0
	page_label.text = "History Page: %d of %d" % [showing, pages]
	prev_page_button.disabled = pages == 0 or current_history_page_no == 0
	next_page_button.disabled = pages == 0 or current_history_page_no >= pages - 1


#FUNCTION: Put a plain message where a page would be shown
#Params: the message
#Returns: Nothing; the page on screen is cleared first
func _show_page_text(text: String) -> void:
	if(current_history.get_child_count() > 0):
		var prior_display = current_history.get_child(0)
		current_history.remove_child(prior_display)
		prior_display.queue_free()
	var label = Label.new()
	label.text = text
	label.autowrap = true
	current_history.add_child(label) 



