#CHARACTER ABILITY:
#	Object to handle each character ability: a value the character is, rather than
#	something they can do. Every character and every opponent carries the whole set
#	its system states - BFRPG's six, the backend's fourteen - and the three the
#	engine derives from them (Health, Defense, Vision), so an ability is not
#	optional the way a capability is (Char_Capability, and
#	Documentation/CharacterSchema.md for what a document holds).
#	An ability is also what a thing the character wears is worth in a fight, made
#	fresh at the asking and never written into the sheet: a weapon contributes to
#	attack and a shield to defence (ItemProjection).

class_name Char_Ability

var name
var score = 0
#Whether a fight attacks or defends with this value: `attack` is the character's
#	own way of hitting and `defend` is one more thing counted into their Defence.
var attack = false
var defend = false
#What an item or an effect adds while it is active. The character's own value is
#	`score`, and this goes away with its source, which is why a fight sums the two
#	and a save keeps both (playerCharacterTemplate._co_from_sheet).
var modifier = 0

#Game system source/output values:
var Game_toDisplay = true
var Game_Raw
var Game_Name
var Game_Value = 0
var Game_Extras

#The number a dealt pool came to, for a value that was rolled: the sheet shows
#	this in place of the dice, and the dice it came from stay in Game_Raw and
#	Game_Value, which is what the system's conversion reads. A value that has not
#	been rolled carries NO_ROLLED, and so does a value typed in by hand.
const NO_ROLLED = -1
var Game_Rolled = NO_ROLLED

#The fields a save carries, in one place for to_dict() and from_dict(). A
#	capability carries these and the panel's own beside them
#	(Char_Capability.persisted_fields).
const PERSISTED_FIELDS = ["name", "score", "attack", "defend", "modifier",
	"Game_toDisplay", "Game_Raw", "Game_Name", "Game_Value", "Game_Extras",
	"Game_Rolled"]


#FUNCTION: The fields this record carries
#Params: None
#Returns: PERSISTED_FIELDS, and for a capability the panel's fields beside them
#Notes: Asked for rather than read as a constant, so that the one to_dict() and
#	from_dict() below write a capability out whole: a constant is resolved in the
#	script that names it, so a subclass overriding PERSISTED_FIELDS would not be
#	seen here.
func persisted_fields() -> Array:
	return PERSISTED_FIELDS


func to_string() -> String:
	var output_text = "name:" + str(name)
	output_text = output_text + ",score:" + str(score) + ",attack:" + str(attack)
	output_text = output_text + ",defend:" + str(defend) + ",modifier:" + str(modifier)
	output_text = output_text + ",Game_Name:" + str(Game_Name) + ",Game_Value:" + str(Game_Value)
	output_text = output_text + ",Game_Raw:" + str(Game_Raw) + ",Game_toDisplay:" + str(Game_toDisplay)
	output_text = output_text + ",Game_Extras:" + str(Game_Extras)
	return output_text


#FUNCTION: As a dictionary
#Params: None
#Returns: the fields a save carries
#Notes: Written out rather than reflected, so a field that is not meant to
#	persist cannot slip in. from_dict ignores keys it does not know and leaves
#	each default in place for keys the record does not have; values are kept as
#	loaded, because imported scores are strings and the callers int() them.
func to_dict() -> Dictionary:
	var record = {}
	for field in persisted_fields():
		record[field] = get(field)
	return record


#FUNCTION: Load a dictionary into this ability
#Params: the record to_dict() wrote, or one like it
#Returns: Nothing; unknown keys are ignored
func from_dict(data: Dictionary) -> void:
	for field in persisted_fields():
		if data.has(field):
			set(field, data[field])
