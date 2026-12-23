#PC CONFLICT STATS:
#	Gives the conflict sessions the player character's capabilities (the scores
#	and the Health a fight reads) and the play-through's own state (hit points,
#	damage), so the sessions do not reach into the PlayerCharacter singleton or
#	into the game's state directly.
#	Capability names are matched case-insensitively ("Health" == "HEALTH").
#	The two healths are different things. Health on the sheet is the character's
#	own value -- what their CO comes to, and the most a fight may bring them back
#	to -- while the hit points a fight spends belong to the play-through: they
#	are kept in the save, beside the flags and the place the character is in,
#	rather than written into the character document, which is the player's and
#	travels from game to game (SaveSchema.md, CharacterSchema.md q10).
#	A missing capability is reported loudly instead of being treated as 0. The
#	earlier version returned 0, which is why some characters started a fight
#	with 0 HP: Health and the abilities a conflict needs were derived for a
#	percentile character only, so a character of any other system reached a fight
#	without them. They are derived for every system now, as a sheet is read in
#	(playerCharacterTemplate.ensure_derived), so what reaches the message below
#	is a character that carries none of them rather than one written as another
#	system.

extends Reference

const HEALTH_CAP = "Health"

#The playerCharacterTemplate being read (PlayerCharacter.pc).
var _pc

#The play state the game owns and this reads and writes: {hp: number}, the
#	character's current hit points. Held as the game's Dictionary rather than
#	copied, so what a conflict spends is in the save and outlives the session.
var _state

#FUNCTION: Init
#Params: the playerCharacterTemplate to read, and the play state to keep the
#	character's hit points in
func _init(pc, state):
	_pc = pc
	_state = state

#FUNCTION: Find start problem
#Params: Array of capability names the conflict needs
#Returns: "" when the PC can take part, otherwise a message explaining what is wrong
#Notes: sessions call this before anything else, so later lookups can rely on
#	the capabilities being there.
func find_start_problem(required_caps: Array) -> String:
	if _pc == null:
		return "No player character is loaded."
	var missing = []
	for cap_name in required_caps + [HEALTH_CAP]:
		if _find_cap(cap_name) == null and not missing.has(cap_name):
			missing.append(cap_name)
	if missing.size() > 0:
		return ("The character '%s' is missing capabilities this conflict needs: %s. " +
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

#FUNCTION: Has capability
#Params: capability name
#Returns: true when the PC has a capability with that name
func has_cap(cap_name: String) -> bool:
	return _find_cap(cap_name) != null

#FUNCTION: Get percent
#Params: capability name
#Returns: score + modifier for that capability
func get_percent(cap_name: String) -> int:
	var cap = _require_cap(cap_name)
	return int(cap.score) + int(cap.modifier)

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

#FUNCTION: Find capability (internal)
#Params: capability name
#Returns: the matching Char_Capability, or null when there is none
func _find_cap(cap_name: String):
	for cap in _pc.player_capabilities:
		if cap != null and str(cap.name).to_upper() == cap_name.to_upper():
			return cap
	return null

#FUNCTION: Require capability (internal)
#Params: capability name
#Returns: the matching Char_Capability
#Notes: reaching the error here means a session skipped find_start_problem() or
#	asked for a capability it did not list as required. The error names the
#	capability so it can be fixed; in debug builds the assert stops right here.
func _require_cap(cap_name: String):
	var cap = _find_cap(cap_name)
	if cap == null:
		var msg = "PcConflictStats: character '%s' has no capability '%s'; the conflict session should have listed it as required." % [str(_pc.name), cap_name]
		push_error(msg)
		assert(false, msg)
	return cap

#FUNCTION: Require the play state's hit points (internal)
#Returns: the character's current hit points
#Notes: reaching the error here means the game settled a character without
#	starting its hit points, which every door onto a character does
#	(Game._start_character_state). Reported the way a missing capability is
#	rather than read as 0, so an unseeded state is not mistaken for a spent one.
func _require_hp() -> int:
	if not _state.has("hp"):
		var msg = "PcConflictStats: the play state carries no hit points for character '%s'; the game starts them when it settles a character onto the singleton (Game._start_character_state)." % str(_pc.name)
		push_error(msg)
		assert(false, msg)
		return 0
	return int(_state["hp"])
