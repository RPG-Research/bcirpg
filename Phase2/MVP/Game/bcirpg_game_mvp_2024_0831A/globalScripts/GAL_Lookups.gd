#Methods here will take in flagged generics and the genre to search for, access the library, 
#	lookup replacement and return it


class_name Genre_Layer

var genre_dictionary
var library_path = "res://_userFiles/GAL_test.json"
var replacements_label = "REPLACEMENTS"
var genre_options_label = "GENRES"
#The English name of each genre in the options list, keyed by the same ids. An id
#	is what a game and a module store; a name is only what a screen shows.
var genre_names_label = "GENRE_NAMES"

#FUNCTION genr-ify!
#Params: genre as a string, flagged generic to be replaced
#Returns: replacement value, or, if not found, original
#Notes: This is genre layer's wrapper method to call everything needed for this translation
func genrify (genre:String, generic:String)->String:
	if(access_library()):
		var replaced_value = generic
		if(genre_dictionary[replacements_label][genre].has(generic)):
			replaced_value = genre_dictionary[replacements_label][genre][generic]
			return replaced_value
		else:
			return generic
	else:
		return generic
	
	
#FUNCTION Access Library
#Params: None now
#Returns: Successful connection or not
#Notes: This is a placeholder for whatever we're going to need to establish connection to go to the 
#	library on the server. As we are temporarily working from a JSON test, this is a local file 
#	within our built-in "user files." These populate our member variable for lookups. 
func access_library() -> bool:
	var file = File.new()
	var error = file.open(library_path, file.READ)
	if error != OK:
		print("Error accessing genre library ", error)
		return false
	else:
		genre_dictionary = parse_json(file.get_as_text())
		return true


#FUNCTION: Get Genre Options
#Params: None 
#Returns: Array containing genres from library or empty
#Notes: None
func get_genre_options() ->Array:
	var genres = [];
	if(access_library()):
		for g in genre_dictionary[genre_options_label]:
			genres.append(g)
		return genres
	else:
		return genres


#FUNCTION: Get a Genre's Name
#Params: the genre's id, as the library's options list spells it
#Returns: the English name the library gives it, or "" when it has none
#Notes: The id is what a game stores and what a module's text is tagged with;
#	this is only what a screen shows. A genre the library has no name for has no
#	name, and its id stands in for one.
func get_genre_name(genre:String) ->String:
	if(access_library() && genre_dictionary.has(genre_names_label)):
		return str(genre_dictionary[genre_names_label].get(genre, ""))
	else:
		return ""


#FUNCTION: A Genre as a Row Says It
#Params: the genre's id
#Returns: the name the library gives it, or the id when it has none
#Notes: The same rule as a system's: a row says the name, the picker that offers
#	the choice says the id and the name together.
func get_genre_shown(genre:String) ->String:
	var name = get_genre_name(genre)
	if name == "":
		return str(genre)
	return name


#FUNCTION: Get a Genre's Label
#Params: the genre's id
#Returns: the id and its name together, or the id alone when it has no name
#Notes: One spelling for every screen that names a genre, as get_game_label is
#	for systems
func get_genre_label(genre:String) ->String:
	var name = get_genre_name(genre)
	if name == "":
		return str(genre)
	return str(genre) + "  —  " + name

