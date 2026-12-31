#ITEM SESSION:
#	The module document the file's editors are working on: the tree held in
#	memory, the file it was read from, and whether what it holds has been written.
#	There is one session per file per app (`find`): the window that opens on a
#	file owns it - the items list, the creatures list, the module editor, or a
#	creature window opened on its own, whichever opens first - and every other
#	window for that file is handed it rather than reading the file again. The frame
#	also keeps each session once a window has read or joined it (`hold`), so work a
#	window merged on its way out is still the file's tree when another window
#	opens it later, and so choosing another module or quitting can write what the
#	run holds (`flush`). A window opened on one node of the tree (the item's own
#	window, item_description.gd) merges its result back into the tree; a section
#	window writes the tree's own fields.
#	The file still has one writer at a time. Reading is this class's - the
#	document's shape is normalized on the way in and its problems are kept - and so
#	is writing: save is the document's own validation in front of the file half,
#	with what this run changed worked out against the document as it was read. A
#	save is a save of the module in memory, so it first merges the typing every
#	open window still holds into the one tree (`merge_open_windows`); a window
#	opened on one node merges when it closes rather than writing, and the creatures
#	list and the creature window can write their own section (`save_creatures`).
#	Which sections a save claims is the tree's own difference from the file, so an
#	edit made in one window never rewrites a section another window left alone.
#	Nothing here knows about a form or a window, so a test drives the same class
#	a screen does, and what a window redraws from is read from here rather than
#	held beside it.

extends Reference

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const ConversationsDocument = preload("res://middleware/module/ConversationsDocument.gd")
const Flags = preload("res://middleware/module/Flags.gd")
const FlagsDocument = preload("res://middleware/module/FlagsDocument.gd")

# The meta the window that owns a file sets on its content, so a second window
# opening the same file is handed the session rather than reading it again.
const SESSION_META := "held_session"
# The meta the app's frame sets on itself: one session per file for the whole run,
# so work merged by a window that then closed is still there when another window
# opens the file, and when the frame writes it on a module change or on quitting.
const STORE_META := "held_sessions"

# Whether the tree holds edits that have not been written. It is said once, here,
# so every window showing a mark answers to the same flag.
signal modified_changed(mark)

# A node's record was merged in or removed, or the whole tree was replaced (id
# ""). The window that owns the file redraws its list from this; a window showing
# one node reads it as the tree having moved under it.
signal changed(id)

# The same news for the creatures section, which has windows of its own: a
# creature definition was merged in or removed, or the section was replaced. The
# items windows do not listen to it, because an item never moves when a person is
# defined.
signal creatures_changed(id)

# A place was written into the tree through RegionsDocument, or the whole tree
# was replaced (id ""). The regions window draws its rows from this, and the
# module tree redraws what it shows of the regions; a place window re-reads the
# node it holds. RegionsDocument edits the tree in place and cannot say so
# itself, so the window that called it emits this - `emit_signal` on the session
# is the whole of the API, the way `changed` is emitted by the merges here.
signal regions_changed(id)

# A conversation was made, renamed, written or removed, or the whole tree was
# replaced (id ""). The conversations windows and the module tree draw their rows
# from this; a place window offering a conversation re-reads the names it offers.
signal conversations_changed(id)

# A flag was declared, had its subject changed or stopped being declared, or the
# whole tree was replaced (id ""). The flags window and the module tree draw
# their rows from this.
signal flags_changed(id)

# The document's reader and writer, held rather than passed around, so no caller
# is handed both a document and the class that reads it. The regions, the
# conversations and the flags have readers of their own because the rules and the
# mutations are those sections': they edit the same tree, and only the save has to
# know which section a write claims.
var api = ItemDocument.new()
var places_api = Regions.new()
var conversations_api = ConversationsDocument.new()
var flags_api = FlagsDocument.new()
# The tree as it stands in memory, and the same document as it was read. The two
# are kept apart on purpose: a save declares the sections that differ between
# them, so the document as read is what a merge compares the file against, and a
# tree that has already been edited cannot answer for what the file held.
var doc = {}
var as_read = {}
# The file the tree was read from, the revision that read was, and why the last
# read failed. A file that could not be read is the empty document: the caller
# says so rather than showing it as an empty file.
var path = ""
var revision = ""
var errors = []
# Edits live in memory until Save, so the session knows whether there are any.
var modified = false


# A session is either holding a file's document or the empty one, so a reader
# that asks before anything is opened is answered instead of tripping over a
# document that is not there.
func _init() -> void:
	clear()


#FUNCTION: Open a file
#Params: the document's path
#Returns: whether the file was read
#Notes: The tree, the revision and the problems are this read's; the mark is
#	cleared, because a file just read is not an edit. The caller fills its own
#	fields from the document afterwards, and sets the mark once it has: a field
#	handed a value the way a hand sets it reports a change. The module the tree
#	claims is the file's own name, whatever the file says: a save then writes the
#	name the file is written under, so the two cannot drift apart.
func open(path: String) -> bool:
	var loaded = api.load_path(path)
	doc = loaded.doc
	# The document as the file held it, taken before the module's name is derived
	# onto the tree: a file that names another module is written under its own
	# name by the next save.
	as_read = doc.duplicate(true)
	var module_name = api.module_name_for(path)
	if doc.get("module", "") != module_name:
		doc["module"] = module_name
	revision = loaded.revision
	self.path = path
	errors = loaded.errors
	set_modified(false)
	emit_signal("changed", "")
	return loaded.ok


#FUNCTION: No document
#Notes: What the session holds while no module is open. The tree is the empty
#	document rather than nothing, so a reader can fill its widgets from it and a
#	save has one thing to refuse.
func clear() -> void:
	doc = api.empty_document()
	as_read = doc.duplicate(true)
	path = ""
	revision = ""
	errors = []
	set_modified(false)
	emit_signal("changed", "")


#FUNCTION: The session a window already holds for a file
#Params: the node the app's windows live in, and the file's path
#Returns: that session, or null when no window holds one
#Notes: One session per file per app, so two windows editing one document cannot
#	disagree about the revision, the mark or what the file last held, and a save
#	from either of them is the same save. The windows live in the host, and each
#	holds its content as its one child - the shape WindowOpener opens them in.
#	A content that is gone or is not one of ours is passed over.
static func find(host: Node, path: String) -> Reference:
	if host == null or path == "":
		return null
	for window in host.get_children():
		for content in window.get_children():
			if not content.has_meta(SESSION_META):
				continue
			var held = content.get_meta(SESSION_META)
			if held.get("path") == path:
				return held
	# A window that held the file may have closed; the frame keeps its session so
	# an edit merged on the way out is not lost. An entry a session has moved off -
	# it was cleared, or opened on another file - is not this file's.
	var store = host.get_meta(STORE_META, {})
	if store.has(path) and store[path] != null and store[path].get("path") == path:
		return store[path]
	return null


#FUNCTION: Keep a session for the run
#Params: the node the app's windows live in, and the session
#Returns: nothing
#Notes: What a window does once it has read or joined a file, so the tree outlives
#	the window: a node window's merge on close, a section window's unsaved work,
#	and what a module change or quitting has to write all live here. A session
#	that has moved off a path (cleared, or opened on another file) leaves the old
#	path's entry behind it rather than answering for a file it no longer holds.
static func hold(host: Node, session: Reference) -> void:
	if host == null or session == null:
		return
	var store = host.get_meta(STORE_META, {})
	for path in store.keys():
		if store[path] == session and path != session.path:
			store.erase(path)
	if session.path != "":
		store[session.path] = session
	if not host.has_meta(STORE_META):
		host.set_meta(STORE_META, store)


#FUNCTION: Merge every open window's typing into its tree
#Params: the node the app's windows live in, and the window whose own problems
#	come back without a title prefix, when one is the caller
#Returns: the problems that stopped a window from merging, as a list
#Notes: A save is a save of the module in memory, so every open window on it has
#	its change in the tree first, whichever window's Save was pressed: the forms
#	merge their records into the one tree and validate what they hold as they do,
#	so a record with no tag, or a genre named twice, is refused here rather than
#	written. Merging is all this does - writing is the save's.
static func merge_open_windows(host: Node, own = null) -> Array:
	var problems = []
	if host == null:
		return problems
	for window in host.get_children():
		if not (window is Control):
			continue
		for content in window.get_children():
			if not content.has_method("keep_draft"):
				continue
			var where = ""
			if content != own and window.has_method("window_title"):
				where = window.window_title()
			for problem in content.keep_draft():
				problems.append(str(problem) if where == "" else "%s: %s" % [where, problem])
	return problems


#FUNCTION: Merge the node windows' typing and write every held file
#Params: the node the app's windows live in, and one file to write instead of all
#	of them
#Returns: the problems that stopped it, as a list; empty when everything the run
#	holds is in its file
#Notes: What the frame does when the author chooses another module or leaves the
#	app: each open window's typing is merged into its tree first, then every held
#	session that changed is validated and written. The app's File > Save names one
#	file, so a Save the author aimed at the module they are in does not rewrite a
#	session the run read earlier and left. A change the rules refuse is not
#	written and the transition is not made, so the work is still there to be fixed
#	with an explicit Save; a fault the file already had does not refuse it (a
#	module the conversion left with a bad item can still be left for another).
#	Nothing is written here on a window close: a close merges, and this is what
#	turns the merged trees into files.
static func flush(host: Node, only_path := "") -> Array:
	var problems = merge_open_windows(host)
	if not problems.empty():
		return problems
	var store = host.get_meta(STORE_META, {})
	for path in store.keys():
		if only_path != "" and path != only_path:
			continue
		var session = store[path]
		if session == null or session.get("path") != path:
			continue
		var saved = session._save_changes()
		if not saved.ok:
			for problem in saved.errors:
				problems.append(str(problem))
	return problems


#FUNCTION: The items the document holds
#Returns: the records, as the array the document holds
#Notes: The array itself rather than a copy, since it is what the windows edit.
func definitions() -> Array:
	return api.definitions_of(doc)


#FUNCTION: A record's place in the document
#Params: the record's id
#Returns: its index in the items array, or -1 when the document holds none
func index_of(id: String) -> int:
	var definitions = definitions()
	for i in range(definitions.size()):
		if typeof(definitions[i]) == TYPE_DICTIONARY and str(definitions[i].get("id", "")) == id:
			return i
	return -1


#FUNCTION: One record
#Params: the record's id
#Returns: the record the document holds under it, or {} when it holds none
#Notes: The record itself, not a copy: a form merges its edit onto what it was
#	filled from, and what it fills from is this.
func definition_for(id: String) -> Dictionary:
	var at = index_of(id)
	return definitions()[at] if at >= 0 else {}


#FUNCTION: Merge a record in
#Params: the record's id and the record
#Returns: nothing
#Notes: Replaces the record the document holds under that id, or appends it when
#	it holds none - what an editor does with what a form made, and what a window
#	that was opened on one node hands back when it closes. The array itself is
#	edited, so every window reading this tree sees the change. A document whose
#	items section is not an array has no such array to edit: `definitions_of`
#	hands back an empty one, and the record lands nowhere rather than corrupting
#	the section.
func merge(id: String, definition: Dictionary) -> void:
	var definitions = definitions()
	var at = index_of(id)
	if at >= 0:
		definitions[at] = definition
	else:
		definitions.append(definition)
	emit_signal("changed", id)


#FUNCTION: Remove a record
#Params: the record's id
#Returns: whether one was removed
func remove(id: String) -> bool:
	var at = index_of(id)
	if at < 0:
		return false
	definitions().remove(at)
	emit_signal("changed", id)
	return true


#FUNCTION: What still places a record
#Params: the record's id
#Returns: how many placements name it
#Notes: A provision places an item by tag, so removing a definition would leave
#	the document unable to load. A rename is not refused: keep rewrites the
#	placements that name the old tag. The walk behind the answer is the
#	validator's, so the refusal and the validator's complaint about the same tag
#	cannot end up disagreeing.
func place_refusal(id: String, verb: String) -> String:
	if id == "":
		return ""
	var placed = api.placements_of(doc, id).size()
	if placed == 0:
		return ""
	return "Cannot %s %s: %d placement(s) still place it" % [verb, id, placed]


#FUNCTION: Keep a record an editor made
#Params: the tag the form was filled from, and the record
#Returns: {kept, refusal} - the tag the record was kept under ("" when nothing
#	was kept), and the sentence refusing the change when it was refused
#Notes: The one place a record is merged into the tree, whether it comes from the
#	section window's form or from a window opened on the node itself, so the rule
#	is one rule: a record replaces the one holding its tag, and a tag that was
#	changed on a loaded record is a rename. A rename takes every placement that
#	names the old tag with it, a person's kit among them, so the references follow
#	the record rather than being left behind (removal is still refused while
#	something places it: place_refusal). A rename onto a tag the section already
#	holds is refused, and the record is kept under the tag the file still defines,
#	so the rest of the edit survives and the tag the author is shown is the tag
#	that was kept. A rename leaves the record where the section holds it rather
#	than at the end, so the list the author works in does not move under them. A
#	record with no tag, or none with a default name, is not kept at all: there is
#	nothing to write and nothing to write it under.
func keep(was_id: String, definition: Dictionary) -> Dictionary:
	var id = str(definition.get("id", ""))
	if id == "" or str(definition.get("name", {}).get("default", "")) == "":
		return {"kept": "", "refusal": ""}
	if was_id != "" and was_id != id:
		if index_of(id) >= 0:
			definition["id"] = was_id
			merge(was_id, definition)
			return {"kept": was_id,
				"refusal": "Cannot rename %s: '%s' is already used" % [was_id, id]}
		for placed in api.placements_of(doc, was_id):
			placed["id"] = id
		var was_at = index_of(was_id)
		if was_at >= 0:
			definitions()[was_at] = definition
			return {"kept": id, "refusal": ""}
		remove(was_id)
	merge(id, definition)
	return {"kept": id, "refusal": ""}


#FUNCTION: The creatures the document holds
#Returns: the creature definitions, as the array the document holds
#Notes: The items section one noun over: the same records under the same kind of
#	key, edited by the same windows one noun over, on the same tree.
func creatures() -> Array:
	return api.creatures_of(doc)


func creature_index_of(id: String) -> int:
	var definitions = creatures()
	for i in range(definitions.size()):
		if typeof(definitions[i]) == TYPE_DICTIONARY and str(definitions[i].get("id", "")) == id:
			return i
	return -1


func creature_for(id: String) -> Dictionary:
	var at = creature_index_of(id)
	return creatures()[at] if at >= 0 else {}


#FUNCTION: Merge a creature in
#Params: the creature's id and the record
#Returns: nothing
#Notes: A document that defines no creature has no section to merge into, so one
#	is made the first time a person is defined - a file with no people in it is
#	not given an empty list it never wrote, while a file the editor has edited says
#	what it defines. The array itself is edited, so every window reading this tree
#	sees the change.
func merge_creature(id: String, definition: Dictionary) -> void:
	_ensure_creatures()
	var definitions = creatures()
	var at = creature_index_of(id)
	if at >= 0:
		definitions[at] = definition
	else:
		definitions.append(definition)
	emit_signal("creatures_changed", id)


#FUNCTION: Remove a creature
#Params: the creature's id
#Returns: whether one was removed
func remove_creature(id: String) -> bool:
	var at = creature_index_of(id)
	if at < 0:
		return false
	creatures().remove(at)
	emit_signal("creatures_changed", id)
	return true


#FUNCTION: What still places a creature
#Params: the creature's id
#Returns: how many occupants name it
#Notes: An occupant is placed from a creature definition, so removing one would
#	leave the document unable to load (ModuleSchemas.md §3); a rename is not
#	refused, since keep_creature rewrites the occupants that name it. The walk is
#	the validator's, so the refusal and the validator's complaint cannot disagree.
func creature_place_refusal(id: String, verb: String) -> String:
	if id == "":
		return ""
	var placed = api.occupants_of(doc, id).size()
	if placed == 0:
		return ""
	return "Cannot %s %s: %d occupant(s) still place it" % [verb, id, placed]


#FUNCTION: Keep a creature an editor made
#Params: the tag the form was filled from, and the record
#Returns: {kept, refusal} - the creature rule of `keep`, one noun over
#Notes: A rename rewrites every occupant that names the old tag, the way the item
#	rule rewrites every placement; a rename onto a tag the section already holds is
#	refused and the record kept under the tag the file defines. As with an item, a
#	rename leaves the record where the section holds it rather than at the end.
func keep_creature(was_id: String, definition: Dictionary) -> Dictionary:
	var id = str(definition.get("id", ""))
	if id == "" or str(definition.get("name", {}).get("default", "")) == "":
		return {"kept": "", "refusal": ""}
	if was_id != "" and was_id != id:
		if creature_index_of(id) >= 0:
			definition["id"] = was_id
			merge_creature(was_id, definition)
			return {"kept": was_id,
				"refusal": "Cannot rename %s: '%s' is already used" % [was_id, id]}
		for person in api.occupants_of(doc, was_id):
			person["creature"] = id
		var was_at = creature_index_of(was_id)
		if was_at >= 0:
			creatures()[was_at] = definition
			return {"kept": id, "refusal": ""}
		remove_creature(was_id)
	merge_creature(id, definition)
	return {"kept": id, "refusal": ""}


# The creatures section, made when the tree has none: a document that defined no
# person until now gains the section on its first one, and one whose section was
# written without its list has the list put back rather than being replaced.
func _ensure_creatures() -> void:
	var section = doc.get("creatures")
	if typeof(section) != TYPE_DICTIONARY:
		doc["creatures"] = {"creature_definitions": []}
	elif typeof(section.get("creature_definitions")) != TYPE_ARRAY:
		section["creature_definitions"] = []


#FUNCTION: The conversations the document holds
#Returns: the conversation definitions, as the array the document holds
#Notes: The items and creatures sections read through the same reader, by
#	reference, because the windows edit what they are given.
func conversations() -> Array:
	return Conversations.definitions_of(doc)


#FUNCTION: Merge a conversation in
#Params: the resref the definition is to be known by
#Returns: what ConversationsDocument.add_conversation returns - {ok, errors}
#Notes: A document that defines no conversation gains the section on its first
#	one. The definition arrives playable - one entry with one way out - so a name
#	the author is trying out can be renamed or removed without leaving a dialogue
#	that cannot be left.
func add_conversation(resref: String) -> Dictionary:
	var out = conversations_api.add_conversation(doc, resref)
	if out.ok:
		emit_signal("conversations_changed", resref)
	return out


#FUNCTION: Remove a conversation
#Params: its resref
#Returns: what ConversationsDocument.remove_conversation returns - {ok, errors},
#	refused while a talk option, a person or a reply still names it
func remove_conversation(resref: String) -> Dictionary:
	var out = conversations_api.remove_conversation(doc, resref)
	if out.ok:
		emit_signal("conversations_changed", resref)
	return out


#FUNCTION: Rename a conversation
#Params: the resref it is known by and the one it is to be known by
#Returns: what ConversationsDocument.rename_conversation returns - {ok, errors};
#	every reference follows a rename, the entries' own ids among them
func rename_conversation(from: String, to: String) -> Dictionary:
	var out = conversations_api.rename_conversation(doc, from, to)
	if out.ok:
		emit_signal("conversations_changed", to)
	return out


#FUNCTION: Write a conversation's entries
#Params: its resref and the entry list a window made of it
#Returns: what ConversationsDocument.set_entries returns - {ok, errors}
#Notes: The one write a conversation window makes: the whole list at once, so a
#	record is never caught between two edits, and the tree every window reads is
#	what the next save writes.
func set_entries(resref: String, entries: Array) -> Dictionary:
	var out = conversations_api.set_entries(doc, resref, entries)
	if out.ok:
		emit_signal("conversations_changed", resref)
	return out


#FUNCTION: The flags the document declares
#Returns: the flag_definitions, as the array the document holds
#Notes: Read through the section's own reader, by reference, because the windows
#	edit what they are given.
func flag_declarations() -> Array:
	return Flags.declarations_of(doc)


#FUNCTION: Declare a flag
#Params: the flag's name, and whose state it is - `""` for the world's own
#Returns: what FlagsDocument.add_flag returns - {ok, errors}
#Notes: A document that declares no flag gains the section on its first one.
func add_flag(name: String, spelling := "") -> Dictionary:
	var out = flags_api.add_flag(doc, name, spelling)
	if out.ok:
		emit_signal("flags_changed", name)
	return out


#FUNCTION: Stop declaring a flag
#Params: the flag's name
#Returns: what FlagsDocument.remove_flag returns - {ok, errors}
func remove_flag(name: String) -> Dictionary:
	var out = flags_api.remove_flag(doc, name)
	if out.ok:
		emit_signal("flags_changed", name)
	return out


#FUNCTION: Say whose a declared flag is
#Params: the flag's name and the subject's spelling - `""` for the world's own
#Returns: what FlagsDocument.set_subject returns - {ok, errors}
func set_flag_subject(name: String, spelling: String) -> Dictionary:
	var out = flags_api.set_subject(doc, name, spelling)
	if out.ok:
		emit_signal("flags_changed", name)
	return out


#FUNCTION: Save the flags section
#Returns: {ok, merged, errors, problems} - the save, and what the rest of the
#	document is missing
#Notes: The flags window's save, the rule of save_conversations one section over:
#	this section's own rules are the gate, and a fault elsewhere in the document
#	is reported in `problems` rather than refusing the write. A successful write
#	is read back, so the revision in hand is the written file's.
func save_flags() -> Dictionary:
	if path == "":
		return {"ok": false, "merged": false, "errors": [
			"no module is open - open one from File > Open module..."], "problems": []}
	var out = doc.duplicate(true)
	var done = flags_api.save_path(path, as_read, revision, out)
	if done.ok:
		open(path)
	return done


#FUNCTION: Save the conversations section
#Returns: {ok, merged, errors, problems} - the save, and what the rest of the
#	document is missing
#Notes: The conversations window's save, the rule of save_creatures and
#	save_regions one section over: this section's own rules are the gate, and a
#	fault elsewhere in the document is reported in `problems` rather than refusing
#	the write. A successful write is read back, so the revision in hand is the
#	written file's.
func save_conversations() -> Dictionary:
	if path == "":
		return {"ok": false, "merged": false, "errors": [
			"no module is open - open one from File > Open module..."], "problems": []}
	var out = doc.duplicate(true)
	var done = conversations_api.save_path(path, as_read, revision, out)
	if done.ok:
		open(path)
	return done


#FUNCTION: The module's system
#Params: the document
#Returns: the system the file says its numbers are written in
#Notes: Read off the document rather than off the session, since the module
#	window reads its fields from the tree and a test reads a document it may not
#	have opened. A class function so the reader stays one reader.
static func system_of(doc: Dictionary) -> String:
	return ItemDocument.new().system_of(doc)


#FUNCTION: The modified mark
#Params: whether the tree holds edits that have not been written
#Returns: nothing
#Notes: Says when it changes and nothing when it does not, so a caller can set it
#	after every field the way a form does without asking first. The mark stays up
#	once an edit has been made, even if it is typed back, which is what editors
#	do.
func set_modified(mark: bool) -> void:
	if modified == mark:
		return
	modified = mark
	emit_signal("modified_changed", mark)


#FUNCTION: Save
#Returns: what ItemDocument.save_path returns: {ok, merged, errors}
#Notes: Writes the tree this session holds - every section of it, so whichever
#	window writes, the file is the tree the windows are looking at - and the
#	fields that belong to the file rather than to any one item (the module's name,
#	the system its numbers are written in, the author's notes) are in the tree
#	like everything else: the module editor puts them there. The file this session
#	holds, never whichever module is current now: a module opened after this one
#	was not read by this session and must not be written over. What this run
#	changed is worked out against the document as it was read rather than against
#	the tree as it now stands, which is the only thing that can answer for what
#	the file held: a section this run left alone is not named, so another
#	writer's edit to it is not a conflict, and the sections it did change are the
#	ones its edits are taken from when the file has moved on. A caller that goes
#	on editing after a save reads the file back first, because a merged write is
#	not this tree and the revision in hand is then a save behind. A session with
#	no file refuses in the same words the frame's own "no module is open" reads
#	in, rather than handing the file half an empty path.
func save() -> Dictionary:
	if path == "":
		return {"ok": false, "merged": false, "errors": [
			"no module is open - open one from File > Open module..."]}
	var out = doc.duplicate(true)
	var changed = api.changed_sections(as_read, out)
	# The regions section is written by this save only when this run changed it,
	# and only then is it this save's to refuse. A module with no regions yet is
	# not held back by that rule: the section unchanged is the regions window's
	# own gate (RegionsDocument.save_path), not the items'.
	if changed.has("regions"):
		var places = places_api.report(doc).errors
		if not places.empty():
			return {"ok": false, "merged": false, "errors": places}
	# The conversations are refused here for the same reason: only a run that
	# changed them is held to their rules by this save.
	if changed.has("conversations"):
		var talk = conversations_api.errors(doc)
		if not talk.empty():
			return {"ok": false, "merged": false, "errors": talk}
	# The flags are refused here on the same rule: a run that changed this
	# section is held to its rules, and one that did not is not.
	if changed.has("flags"):
		var whose = flags_api.errors(doc)
		if not whose.empty():
			return {"ok": false, "merged": false, "errors": whose}
	return api.save_path(path, as_read, revision, out, changed)


#FUNCTION: Save the creatures section
#Returns: {ok, merged, errors, problems} - the save, and what the rest of the
#	document is missing
#Notes: `save` gates on the whole document's rules, which is right for the items
#	window, whose section they mostly are. The creatures window owns another
#	section - the item rules are somebody else's there - so its save gates on the
#	creatures' own and writes through `ItemDocument.write_path`, and a module with
#	pre-existing items faults can still have its people written; those faults come
#	back in `problems` for the bar to show rather than refusing the write
#	(ModuleEditor.md §8 q12, the regions editor's rule).
func save_creatures() -> Dictionary:
	if path == "":
		return {"ok": false, "merged": false, "errors": [
			"no module is open - open one from File > Open module..."], "problems": []}
	var own = api.creature_errors(doc, true)
	if not own.empty():
		return {"ok": false, "merged": false, "errors": own, "problems": []}
	var out = doc.duplicate(true)
	var done = api.write_path(path, as_read, revision, out, ["creatures"])
	done["problems"] = api.validate(doc, true)
	return done


#FUNCTION: Save the regions section
#Returns: {ok, merged, errors, problems} - the save, and what the rest of the
#	document is missing
#Notes: The regions window's save, one section over from save_creatures: the
#	regions rules are the gate, and a fault elsewhere in the document - the items'
#	or the creatures' - is reported in `problems` rather than refusing the write.
#	A successful write is read back, so the revision in hand is the written
#	file's rather than the one before it.
func save_regions() -> Dictionary:
	if path == "":
		return {"ok": false, "merged": false, "errors": [
			"no module is open - open one from File > Open module..."], "problems": []}
	var out = doc.duplicate(true)
	var done = places_api.save_path(path, as_read, revision, out)
	if done.ok:
		open(path)
	return done


# What a document's sections have to say, all of them: the items' rules and the
# regions' together, since a write here can claim whichever sections this run
# changed. A rule the file already broke is not this run's, which is what the
# before-and-after comparison in the flush is for.
func _problems(against: Dictionary) -> Array:
	var problems = api.validate(against, true)
	problems.append_array(places_api.report(against).errors)
	problems.append_array(conversations_api.errors(against))
	problems.append_array(flags_api.errors(against))
	return problems


# The write a flush makes: the merged tree is validated before it is written,
# then read back - a successful write leaves the session, its revision and the
# document as read as the file now stands. A problem the file already had when
# this session read it does not refuse the write: the items a conversion left
# with a slots string are the file's, not this run's, and choosing another module
# or quitting must not be held hostage by them. What the file already had comes
# back in `problems`, the way a creature window's section save reports the rest of
# the document (ModuleEditor.md §8 q12); only a problem this run's edits made
# refuses the transition.
func _save_changes() -> Dictionary:
	if path == "":
		return save()
	var out = doc.duplicate(true)
	var before = _problems(as_read)
	var after = _problems(out)
	var fresh = []
	for problem in after:
		if not before.has(problem):
			fresh.append(problem)
	if not fresh.empty():
		return {"ok": false, "merged": false, "errors": fresh, "problems": after}
	var changed = api.changed_sections(as_read, out)
	var done = api.write_path(path, as_read, revision, out, changed)
	done["problems"] = after
	if done.ok:
		open(path)
	return done
