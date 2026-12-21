#HISTORY: 
#	Unique handler script for root history singleton.  May be adapted for 
#		history loading and saving functionality

extends Node
 

#DKM TEMP: not a cfg? **Cannot use user
#var history_file = "user://history.tres"
var history_file = "res://_userFiles/history.tres"
var historyScreensSingleton 
var testing = false

func _ready() -> void:
	if(testing):
		historyScreensSingleton = load_history_file()
	if (historyScreensSingleton == null):
			historyScreensSingleton = HistoryScreensTemplateSingleton.new()

#The history array holds Controls that are never in the tree, so free them on quit.
func _exit_tree() -> void:
	clear_history()

#FUNCTION: Forget what the last play-through recorded
#Params: None
#Returns: Nothing; the controls are freed, since they are never in the tree
#Notes: This singleton outlives the game scene - More Options leaves and resumes
#	the same game - so a new game or a loaded save starts by clearing what the
#	previous one recorded. The save does not carry history (SaveSchema.md), so
#	what a play-through shows is only what it recorded.
func clear_history() -> void:
	for history_screen in historyScreensSingleton.output_history_array:
		if is_instance_valid(history_screen):
			history_screen.free()
	historyScreensSingleton.output_history_array.clear()

#DKM TEMP: load using tres format:
func load_history_file() -> HistoryScreensTemplateSingleton:
	if ResourceLoader.exists(history_file):
		var history = ResourceLoader.load(history_file)
		if history is HistoryScreensTemplateSingleton:
			return history		
		else: return null
	else:
		return null

