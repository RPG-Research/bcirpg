#PC CONFLICT STATS:
#	Gives the conflict sessions the player character's values (the scores and the
#	Health a fight reads) and the play-through's own state (hit points, damage),
#	so the sessions do not reach into the PlayerCharacter singleton or into the
#	game's state directly.
#	The values a fight reads are abilities -- Strength and Agility to roll with,
#	Health to hold -- and they are looked up across both of the sheet's lists
#	(playerCharacterTemplate.sheet_values), so nothing here has to know which half
#	a name came from. Names are matched case-insensitively ("Health" == "HEALTH").
#	The two healths are different things. Health on the sheet is the character's
#	own value -- what their CO comes to, and the most a fight may bring them back
#	to -- while the hit points a fight spends belong to the play-through: they
#	are kept in the save, beside the flags and the place the character is in,
#	rather than written into the character document, which is the player's and
#	travels from game to game (SaveSchema.md, CharacterSchema.md q10).
#	A missing value is reported loudly instead of being treated as 0. The earlier
#	version returned 0, which is why some characters started a fight with 0 HP:
#	Health and the abilities a conflict needs were derived for a percentile
#	character only, so a character of any other system reached a fight without
#	them. They are derived for every system now, as a sheet is read in
#	(playerCharacterTemplate.ensure_derived), so what reaches the message below is
#	a character that carries none of them rather than one written as another
#	system.
#	What the character is wearing is read beside the sheet and never written into
#	it: the game derives a value per worn thing (ItemProjection) and hands them
#	over, so a value read by name here may be the character's own or one a thing
#	carries -- and the two tallies a fight rolls are the character's own value
#	plus what they are holding, which is "attack as a stat" without a shield's
#	bonus ever reaching either list of the sheet.

extends Reference

const HEALTH_VALUE = "Health"

#The values the two tallies are the character's own part of: attack is Strength
#	and defence is Agility, which is what a fight rolled before an item could be
#	held (ExtendedConflict).
const ATTACK_VALUE = "ST"
const DEFENCE_VALUE = "AG"

#The playerCharacterTemplate being read (PlayerCharacter.pc).
var _pc

#The play state the game owns and this reads and writes: {hp: number}, the
#	character's current hit points. Held as the game's Dictionary rather than
#	copied, so what a conflict spends is in the save and outlives the session.
var _state

#The values the character's worn things project, derived by the game as the fight
#	starts (ItemProjection). Read-only here and never written into the sheet: a
#	fight asks what a thing is worth, it does not put it on the character.
var _worn = []

#FUNCTION: Init
#Params: the playerCharacterTemplate to read, the play state to keep the
#	character's hit points in, and what the character is wearing, as abilities
#	(optional: a caller with no items to hand over, as a test makes one, reads
#	the sheet alone)
func _init(pc, state, worn = []):
	_pc = pc
	_state = state
	_worn = worn if typeof(worn) == TYPE_ARRAY else []

#FUNCTION: Find start problem
#Params: Array of value names the conflict needs
#Returns: "" when the PC can take part, otherwise a message explaining what is wrong
#Notes: sessions call this before anything else, so later lookups can rely on
#	the values being there.
func find_start_problem(required_values: Array) -> String:
	if _pc == null:
		return "No player character is loaded."
	var missing = []
	for value_name in required_values + [HEALTH_VALUE]:
		if _find_value(value_name) == null and not missing.has(value_name):
			missing.append(value_name)
	if missing.size() > 0:
		return ("The character '%s' is missing values this conflict needs: %s. " +
			"These are written beside the sheet when the character editor saves a " +
			"character -- in any system, since the system's values are converted " +
			"into them -- so open this character in the editor and save it, or make " +
			"one there and choose it.") % [str(_pc.name), PoolStringArray(missing).join(", ")]
	if get_hp() <= 0:
		return ("The character '%s' has %d hit points. Hit points are the " +
			"play-through's, and a play-through starts the character at the Health " +
			"the sheet carries, so this is a character whose Health is 0 or a save " +
			"whose hit points are already spent.") % [str(_pc.name), get_hp()]
	return ""

#FUNCTION: Has value
#Params: value name
#Returns: true when the PC has a value with that name, of their own or worn
func has_value(value_name: String) -> bool:
	return _find_value(value_name) != null

#FUNCTION: Get percent
#Params: value name
#Returns: score + modifier for that value
#Notes: Answered of a value the character's own sheet carries or of one a worn
#	thing projects, so a fight reads a thing by name exactly as it reads the
#	character (ItemProjection).
func get_percent(value_name: String) -> int:
	var value = _require_value(value_name)
	return int(value.score) + int(value.modifier)

#FUNCTION: What the character attacks with
#Returns: their own attack, plus what they are holding
#Notes: "Attack as a stat": the character's Strength, which is the number a
#	fight's attack roll was made of, plus the score and modifier of every
#	projected value carrying attack -- a weapon's own worth, which is the
#	character's skill with it where the module names one and the flat adjustment
#	the definition states where it does not (ItemProjection).
#	A value of the sheet's own carrying attack is not counted: a fight's own
#	attack is the character's Strength and always was, and `attack` on a sheet row
#	is a fact about the character's kit that the conversion has yet to put
#	anywhere (#122).
func attack_percent() -> int:
	var total = get_percent(ATTACK_VALUE)
	for value in _worn:
		if value != null and value.attack:
			total = total + int(value.score) + int(value.modifier)
	return total

#FUNCTION: What the character defends with
#Returns: their own defence, plus every value carrying defend
#Notes: The character's Agility, which is the number an attack against them was
#	rolled against, plus every value in the view carrying defend -- the sheet's
#	own values, which is the very tally set_defense() derives, and the defence
#	every worn thing projects. An unarmoured character comes to their Agility,
#	which is the roll the fight made before anything could be worn.
#	Summed over both lists, which is what set_defense() does to write the sheet's
#	own Defence box: a rune that raises a defence where it sits and a shield that
#	raises one while it is worn come to the same number either way.
func defence_percent() -> int:
	var total = get_percent(DEFENCE_VALUE)
	for value in _values():
		if value != null and value.defend:
			total = total + int(value.score) + int(value.modifier)
	return total

#FUNCTION: Get HP
#Params: none
#Returns: the character's current hit points, as the play state holds them
#Notes: Read from the state and not from the sheet: Health on the sheet is the
#	character's own value, and the wound is the hit points this play-through has
#	spent, which the save carries (SaveSchema.md's character_state).
func get_hp() -> int:
	return int(_require_hp())

#FUNCTION: Take damage
#Params: damage amount
#Returns: nothing; lowers the character's hit points in the play state
#Notes: The character document is not touched, so damage carries over after the
#	conflict ends -- in the save, as the original design had it carry over on the
#	character -- while the character file itself stays whole, which is what a new
#	game starts from (CharacterSchema.md, "The file is the character; a play
#	borrows it").
#	Clamped at 0, which is the game's own statement that the character is dead
#	(Game.character_is_dead): a blow that lands harder than what is left costs
#	what is left, so the sheet box reads "Health: 0/50" and the play is dead,
#	rather than reading -1 or -5 hit points, which is not a state anything
#	answers for. _spend_hit_points, the room's own way of spending them, clamps
#	the same way, and the two must agree.
func take_damage(damage: int) -> void:
	_state["hp"] = max(0, _require_hp() - damage)

#FUNCTION: Every value the fight can read (internal)
#Returns: the character's own abilities and capabilities, then what they are
#	wearing
#Notes: One view, so that everything read by name here -- _find_value, has_value,
#	get_percent, and the defence tally -- reads a worn thing exactly as it reads
#	a row of the sheet, with no caller asked which of the two it means.
#	Both of the sheet's lists are in it (playerCharacterTemplate.sheet_values):
#	what a fight reads by name is Strength and Health, which are abilities, but
#	the lookup is by name alone and a capability answers for one just as well.
func _values() -> Array:
	var own = []
	if _pc != null and _pc.has_method("sheet_values"):
		own = _pc.sheet_values()
	return own + _worn


#FUNCTION: Find value (internal)
#Params: value name
#Returns: the matching Char_Ability, or null when there is none
#Notes: The character's own sheet first, so a value it carries answers for that
#	name and a worn thing cannot take its place. Case-insensitively
#	("Health" == "HEALTH"), because the module and the sheet need not agree on
#	how a name is spelled.
func _find_value(value_name: String):
	for value in _values():
		if value != null and str(value.name).to_upper() == value_name.to_upper():
			return value
	return null

#FUNCTION: Require value (internal)
#Params: value name
#Returns: the matching Char_Ability
#Notes: reaching the error here means a session skipped find_start_problem() or
#	asked for a value it did not list as required. The error names the value so
#	it can be fixed; in debug builds the assert stops right here.
func _require_value(value_name: String):
	var value = _find_value(value_name)
	if value == null:
		var msg = "PcConflictStats: character '%s' has no value '%s'; the conflict session should have listed it as required." % [str(_pc.name), value_name]
		push_error(msg)
		assert(false, msg)
	return value

#FUNCTION: Require the play state's hit points (internal)
#Returns: the character's current hit points
#Notes: reaching the error here means the game settled a character without
#	starting its hit points, which every door onto a character does
#	(Game._start_character_state). Reported the way a missing value is
#	rather than read as 0, so an unseeded state is not mistaken for a spent one.
func _require_hp() -> int:
	if not _state.has("hp"):
		var msg = "PcConflictStats: the play state carries no hit points for character '%s'; the game starts them when it settles a character onto the singleton (Game._start_character_state)." % str(_pc.name)
		push_error(msg)
		assert(false, msg)
		return 0
	return int(_state["hp"])
