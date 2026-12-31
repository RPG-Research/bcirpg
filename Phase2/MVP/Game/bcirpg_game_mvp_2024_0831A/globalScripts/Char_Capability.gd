#CHARACTER CAPABILITY:
#	Object to handle each character capability: something the character can do,
#	rather than something they are (Char_Ability). A capability is the optional
#	half of a character - a sheet may carry none - and it is what the character
#	screen's panel form makes: powers, spells, skills and the like, in any game
#	system, carrying the fields no row of a sheet has. Those are what is added
#	below: a range it is used at, a duration, what it does to what it is aimed at,
#	and how many uses are left.
#	So a value the player rolls for is an ability and never one of these, while a
#	thing the character has learned or been given is here.

extends "res://globalScripts/Char_Ability.gd"
#The path rather than the class name, because the name is registered by the
#	project's own class list and this file must parse without it.

class_name Char_Capability

var use_range = 0
var duration = -1
var impact_target
var impact_amount = 0
var uses_max = 0
var uses_current = 0
var recharge = false
var reload = false

#The fields a capability carries beside an ability's own
#	(Char_Ability.PERSISTED_FIELDS).
const CAPABILITY_FIELDS = ["use_range", "duration", "impact_target",
	"impact_amount", "uses_max", "uses_current", "recharge", "reload"]


#FUNCTION: The fields this record carries
#Params: None
#Returns: an ability's fields, with the panel's own beside them
#Notes: The parent's to_dict() and from_dict() ask for this, so a capability is
#	written out whole by that one pair of functions
#	(Char_Ability.persisted_fields).
func persisted_fields() -> Array:
	return PERSISTED_FIELDS + CAPABILITY_FIELDS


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
