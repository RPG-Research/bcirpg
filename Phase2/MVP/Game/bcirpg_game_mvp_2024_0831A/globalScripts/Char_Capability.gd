#CHARACTER CAPABILITY: 
#	Object to handle each character capability. These will be used for backend percentile, to cover any possible attribute, skill, power, spell, key equipment, etc

class_name Char_Capability

var name
var score = 0
var attack = false
var defend = false
var use_range = 0
var duration = -1
var impact_target
var impact_amount = 0
var uses_max = 0
var uses_current = 0
var recharge = false
var reload = false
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

#The fields a save carries, in one place for to_dict() and from_dict().
const PERSISTED_FIELDS = ["name", "score", "attack", "defend", "use_range",
	"duration", "impact_target", "impact_amount", "uses_max", "uses_current",
	"recharge", "reload", "modifier", "Game_toDisplay", "Game_Raw", "Game_Name",
	"Game_Value", "Game_Extras", "Game_Rolled"]

func to_string() -> String:
	var output_text = "name:" + str(name)
	output_text = output_text + ",score:" + str(score) + ",attack:" + str(attack)
	output_text = output_text + ",defend:" + str(defend) + ",use_range:" + str(use_range)
	output_text = output_text + ",duration:" + str(duration) + ",impact_target:" + str(impact_target)
	output_text = output_text + ",impact_amount:" + str(impact_amount) + ",uses_max:" + str(uses_max)
	output_text = output_text + ",uses_current:" + str(uses_current) + ",recharge:" + str(recharge)
	output_text = output_text + ",reload:" + str(reload) + ",modifier:" + str(modifier)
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
	for field in PERSISTED_FIELDS:
		record[field] = get(field)
	return record


#FUNCTION: Load a dictionary into this capability
#Params: the record to_dict() wrote, or one like it
#Returns: Nothing; unknown keys are ignored
func from_dict(data: Dictionary) -> void:
	for field in PERSISTED_FIELDS:
		if data.has(field):
			set(field, data[field])
	
