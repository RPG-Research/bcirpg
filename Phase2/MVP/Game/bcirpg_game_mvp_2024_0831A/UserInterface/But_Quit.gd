#BUT_QUIT:
#	Ends the app from the main menu. A game can be set aside while the menu is up
#	(More Options leaves it in GameCurrent), so quitting asks before it discards
#	one: the question and what saving would write are GameCurrent's.

extends Button


func _on_But_Quit_button_up() -> void:
	get_node("/root/GameCurrent").ask_to_quit()
	
	
#DKM TEMP:
#tres file:
#func _saveHistory() -> void:
#	var history_screens = get_node("/root/History").historyScreensSingleton
#	assert(ResourceSaver.save("user://history.tres", history_screens)==OK)
#	#DKM TEMP: 
#	print("Saved history array size: " + str(history_screens.output_history_array.size()))
	
