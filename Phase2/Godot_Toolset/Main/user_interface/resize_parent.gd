extends Control

# RESIZE BORDER:
#	Dragging one moves its parent's margins. The cursor for each border comes
#	from the system theme, except for the diagonals: Godot asks X11 for the
#	cursors named "size_fdiag" and "size_bdiag", and many cursor themes
#	(Adwaita among them) do not carry those names. The request fails silently,
#	so a corner falls back to the plain arrow while the edges change shape
#	correctly. The two diagonal cursors are therefore drawn here and handed to
#	the engine once per run.

const DIAGONAL_CURSOR_SIZE := 32
const DIAGONAL_CURSOR_HOTSPOT := Vector2(16, 16)
const CURSOR_DIAGONAL := 1.41421356
# Measured off the theme's 30px horizontal resize arrow, which is what the
# engine loads for this desktop's 32px cursor size: 26 long overall, heads 9
# long and 18 across, a shaft 8 thick including its rim, and a 6 pixel shaft
# between the heads.
const CURSOR_HALF_LENGTH := 13.0
const CURSOR_HEAD_LENGTH := 9.0
const CURSOR_HEAD_HALF_SPREAD := 9.0
const CURSOR_SHAFT_HALF_WIDTH := 3.0
const CURSOR_FILL := Color(0, 0, 0, 1)
const CURSOR_RIM := Color(1, 1, 1, 1)
const CURSOR_SHADOW := Color(0, 0, 0, 0.4)
const CURSOR_FAINT_SHADOW := Color(0, 0, 0, 0.2)

var is_dragging = false
var mouse_in_resize_area = false

export(bool) var resize_left = false
export(bool) var resize_right = false
export(bool) var resize_top = false
export(bool) var resize_bottom = false

# Called when the node enters the scene tree for the first time.
func _ready():
	if resize_left || resize_right:
		set_default_cursor_shape(Control.CURSOR_HSIZE)
	if resize_top || resize_bottom:
		set_default_cursor_shape(Control.CURSOR_VSIZE)
	if (resize_left && resize_top) || (resize_right && resize_bottom):
		set_default_cursor_shape(Control.CURSOR_FDIAGSIZE)
		_install_diagonal_cursors()
	if (resize_left && resize_bottom) || (resize_right && resize_top):
		set_default_cursor_shape(Control.CURSOR_BDIAGSIZE)
		_install_diagonal_cursors()

	connect("mouse_entered", self, "_mouse_entered_resize_area")
	connect("mouse_exited", self, "_mouse_exited_resize_area")


func _mouse_entered_resize_area():
	mouse_in_resize_area = true

func _mouse_exited_resize_area():
	mouse_in_resize_area = false


func _input(event):
	# Only the left button, and only where it landed: any press used to arm the
	# resize, so a right press on the border moved it. The hover flag is the
	# tie-breaker - the borders overlap the strip at the corners - not the thing
	# that says whether there is a drag at all.
	if event is InputEventMouseButton and event.button_index == BUTTON_LEFT:
		is_dragging = event.pressed and get_global_rect().has_point(event.position)

	if mouse_in_resize_area && event is InputEventMouseMotion:
		if is_dragging:
			if resize_left:
				get_parent().margin_left += event.relative.x
			if resize_right:
				get_parent().margin_right += event.relative.x
			if resize_top:
				get_parent().margin_top += event.relative.y
			if resize_bottom:
				get_parent().margin_bottom += event.relative.y


# The cursors are a process-wide setting, so one border installs them for all
# the windows that follow.
func _install_diagonal_cursors():
	var root = get_tree().get_root()
	if root.has_meta("toolset_diagonal_cursors"):
		return
	root.set_meta("toolset_diagonal_cursors", true)
	Input.set_custom_mouse_cursor(_diagonal_cursor(true), Input.CURSOR_FDIAGSIZE, DIAGONAL_CURSOR_HOTSPOT)
	Input.set_custom_mouse_cursor(_diagonal_cursor(false), Input.CURSOR_BDIAGSIZE, DIAGONAL_CURSOR_HOTSPOT)


# A double-headed arrow lying on one diagonal, drawn the way the theme draws
# its horizontal and vertical ones: black fill, a one pixel white rim, and a
# soft shadow below and to the right. A main diagonal runs down to the right; a
# back diagonal runs down to the left.
func _diagonal_cursor(main_diagonal: bool) -> ImageTexture:
	var body = _cursor_mask(main_diagonal)
	var rim = _rim_mask(body)

	var image = Image.new()
	image.create(DIAGONAL_CURSOR_SIZE, DIAGONAL_CURSOR_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.lock()
	for y in range(DIAGONAL_CURSOR_SIZE):
		for x in range(DIAGONAL_CURSOR_SIZE):
			if body[y * DIAGONAL_CURSOR_SIZE + x] or rim[y * DIAGONAL_CURSOR_SIZE + x]:
				continue
			# The shadow sits behind the arrow, so it is drawn where the arrow
			# is not and only where the arrow, offset, would have covered it.
			if _mask_at(body, x - 1, y - 1) or _mask_at(rim, x - 1, y - 1):
				image.set_pixel(x, y, CURSOR_SHADOW)
			elif _mask_at(body, x - 2, y - 2) or _mask_at(rim, x - 2, y - 2):
				image.set_pixel(x, y, CURSOR_FAINT_SHADOW)
	for y in range(DIAGONAL_CURSOR_SIZE):
		for x in range(DIAGONAL_CURSOR_SIZE):
			if rim[y * DIAGONAL_CURSOR_SIZE + x]:
				image.set_pixel(x, y, CURSOR_RIM)
			elif body[y * DIAGONAL_CURSOR_SIZE + x]:
				image.set_pixel(x, y, CURSOR_FILL)
	image.unlock()
	var texture = ImageTexture.new()
	texture.create_from_image(image)
	return texture


func _cursor_mask(main_diagonal: bool) -> Array:
	var mask = []
	mask.resize(DIAGONAL_CURSOR_SIZE * DIAGONAL_CURSOR_SIZE)
	for y in range(DIAGONAL_CURSOR_SIZE):
		for x in range(DIAGONAL_CURSOR_SIZE):
			mask[y * DIAGONAL_CURSOR_SIZE + x] = _is_cursor_body(x, y, main_diagonal)
	return mask


# Every pixel the arrow covers: the shaft between the two head bases, and a
# triangle at each end tapering to a point.
func _is_cursor_body(x: int, y: int, main_diagonal: bool) -> bool:
	var px = x + 0.5
	var py = y + 0.5
	var along = (px + py - DIAGONAL_CURSOR_SIZE) / CURSOR_DIAGONAL
	var across = (px - py) / CURSOR_DIAGONAL
	if not main_diagonal:
		var swap = along
		along = across
		across = swap
	along = abs(along)
	across = abs(across)
	if along > CURSOR_HALF_LENGTH:
		return false
	if along <= CURSOR_HALF_LENGTH - CURSOR_HEAD_LENGTH:
		return across <= CURSOR_SHAFT_HALF_WIDTH
	var taper = (CURSOR_HALF_LENGTH - along) / CURSOR_HEAD_LENGTH
	return across <= CURSOR_HEAD_HALF_SPREAD * taper


# One pixel of clearance all round the arrow, to be drawn in white.
func _rim_mask(body: Array) -> Array:
	var rim = []
	rim.resize(DIAGONAL_CURSOR_SIZE * DIAGONAL_CURSOR_SIZE)
	for y in range(DIAGONAL_CURSOR_SIZE):
		for x in range(DIAGONAL_CURSOR_SIZE):
			var cell = y * DIAGONAL_CURSOR_SIZE + x
			rim[cell] = not body[cell] and _touches(body, x, y)
	return rim


func _mask_at(mask: Array, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= DIAGONAL_CURSOR_SIZE or y >= DIAGONAL_CURSOR_SIZE:
		return false
	return mask[y * DIAGONAL_CURSOR_SIZE + x]


func _touches(mask: Array, x: int, y: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if _mask_at(mask, x + dx, y + dy):
				return true
	return false