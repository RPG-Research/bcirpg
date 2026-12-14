#FILE NAMES:
#	One place for turning something a player typed into a file name, so a
#	character's id, a save's slot and anything else that becomes a path agree.
#	A typed name is never used as a path directly: everything outside
#	[A-Za-z0-9 _.-] becomes "-", which also keeps markup characters out of ids.

extends Reference


#FUNCTION: A name that is safe as a file name
#Params: the text the player typed
#Returns: the text with unsafe characters replaced, at most 80 characters, and
#	"save" when nothing usable is left
static func safe_name(text: String) -> String:
	var out = ""
	for i in range(text.length()):
		var ch = text[i]
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") \
				or (ch >= "0" and ch <= "9") or ch in " .-_":
			out += ch
		else:
			out += "-"
	out = out.strip_edges()
	if out.length() > 80:
		out = out.substr(0, 80).strip_edges()
	if out == "":
		out = "save"
	return out