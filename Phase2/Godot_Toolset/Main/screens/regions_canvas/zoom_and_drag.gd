#ZOOM AND DRAG:
#	The canvas around the cards: the wheel zooms the container the cards hang from,
#	keeping the point under the pointer where it is, and dragging the background
#	pans. The card under the pointer draws the press itself, so this hears only the
#	room between and around them.
#	Copied from the XML editor's canvas (screens/wizards/module_creation/
#	zoom_and_drag.gd) and rebound: the zoom is pinned to the pointer by arithmetic
#	on the container's position and scale rather than by a lerped pivot, so a card
#	under the pointer stays under it however far the wheel turns, and the scale is
#	clamped so a runaway wheel cannot put the cards where they cannot be found.

extends Control

# The canvas was zoomed or panned: the view is not where it was. What listens keeps
# the view as its own preference, so the map opens again at the scale and place it
# was left at.
signal view_changed

# The control the cards hang from, which this pans and scales.
export var zoom_subcontainer_path: NodePath

# How far the cards may be shrunk and grown. One is the size they are drawn at.
const MIN_ZOOM := 0.2
const MAX_ZOOM := 2.0
# What one notch of the wheel multiplies the scale by.
const ZOOM_STEP := 1.1

onready var zoom_subcontainer = get_node(zoom_subcontainer_path)

var _panning := false


#FUNCTION: A control's rectangle on the canvas, its scale included
#Params: the control whose place on the screen is wanted
#Returns: the rectangle it is drawn in, zoom and pan counted
#Notes: Godot 3.5's get_global_rect() puts the origin through the transform but
#	leaves the size as it is, so a card under this zoom reports a rectangle bigger
#	or smaller than it draws, and a line read from it starts inside the card or
#	outside it. The size is taken with the transform's scale instead. (Godot 4's
#	get_global_rect() leaves the size unscaled too, so this stays for the
#	migration.)
static func drawn_rect(control: Control) -> Rect2:
	var xform = control.get_global_transform()
	return Rect2(xform.get_origin(), control.rect_size * xform.get_scale())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(get_global_mouse_position(), ZOOM_STEP)
			accept_event()
		elif event.button_index == BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(get_global_mouse_position(), 1.0 / ZOOM_STEP)
			accept_event()
		elif event.button_index == BUTTON_LEFT:
			_panning = event.pressed


# The pan follows the pointer wherever it goes, so a drag that leaves the canvas
# does not leave the canvas moving with the pointer after the button is up.
func _input(event: InputEvent) -> void:
	if not _panning:
		return
	if event is InputEventMouseMotion:
		zoom_subcontainer.rect_position += event.relative
	elif event is InputEventMouseButton and event.button_index == BUTTON_LEFT \
			and not event.pressed:
		_panning = false
		emit_signal("view_changed")


# Scale about a point: the point's place in the container is read before the
# scale changes and put back under the pointer after, which is what keeps a card
# under the pointer still while everything around it grows. Godot 3.5 has no
# to_local/to_global on a canvas item, so the point is taken through the item's
# transform by hand.
func _zoom_at(point: Vector2, factor: float) -> void:
	var from = zoom_subcontainer.rect_scale.x
	var to = clamp(from * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(to, from):
		return
	var local = zoom_subcontainer.get_global_transform().affine_inverse().xform(point)
	zoom_subcontainer.rect_scale = Vector2(to, to)
	zoom_subcontainer.rect_position += point - zoom_subcontainer.get_global_transform().xform(local)
	emit_signal("view_changed")
