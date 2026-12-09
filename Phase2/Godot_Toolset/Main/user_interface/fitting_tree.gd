#FITTING TREE:
#	A Tree that is sized to the rows it holds rather than to a fixed box: a list
#	shows every row it has, up to a limit, and scrolls within itself beyond that.
#	Measures the parts the tree's own fit test counts - the row pitch, the panel
#	inset, one row separation and the column-title height - and turns them into
#	the height a list needs.
#	The tree counts the room for its horizontal scrollbar against its height even
#	while that bar is hidden, and its fit test hides the vertical bar only when
#	the content is strictly smaller than the page: an exact fit is not. ROOM is
#	what an exact fit is missing, so a list measured here stays a pixel short and
#	the bar goes away.

extends Reference

const ROOM := 13

var row_pitch := 0
var bg_offset := 0
var vseparation := 0
var title_height := 0


# Measures a tree that is already in the scene tree, so it can read the theme the
# tree is drawn with. The rows are throwaway ones: the tree measures its own
# items, and this leaves it as it found it.
func measure(tree: Tree) -> void:
	var root = tree.create_item()
	var first = tree.create_item(root)
	var second = tree.create_item(root)
	row_pitch = int(tree.get_item_area_rect(second).position.y) - int(tree.get_item_area_rect(first).position.y)
	bg_offset = int(tree.get_stylebox("bg").get_offset().y)
	vseparation = int(tree.get_constant("vseparation"))
	title_height = int(tree.get_font("font").get_height())
	title_height += int(tree.get_stylebox("title_button_normal").get_minimum_size().y)
	tree.clear()


# The height at which `rows` rows fit, with no scrollbar.
func fit_height(rows: int) -> int:
	return bg_offset + vseparation + row_pitch * rows + title_height + ROOM


# The height of a window showing `rows` of them: the next row would start past
# the edge, so the tree scrolls for the rest instead of drawing over it.
func window_height(rows: int) -> int:
	return title_height + row_pitch * rows
