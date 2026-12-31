#BUT_REMITEM:
#	The Remove button of one thing a character carries (UserInterface/ItemPanel).
#	It hands back the panel it belongs to, the way the remove button of a capability
#	hands back its panel (But_RemCap): a panel may be anywhere in the sheet, so
#	the screen that removes it is told which one and does not have to find it.
extends Button

signal rem_item_pressed(item_setting)

var item_setting


func _on_But_RemItem_button_up() -> void:
	emit_signal("rem_item_pressed", item_setting)
