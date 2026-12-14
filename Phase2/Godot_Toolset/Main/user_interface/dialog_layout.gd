#DIALOG LAYOUT:
#	Godot 3.5 places a dialog's text from the "Dialogs" margin read once, when
#	the dialog is built - before it has a theme, so it is the default theme's
#	8px whatever theme the app puts on later. The app draws a title band whose
#	height follows the type, so the text is moved below the band here, from the
#	theme in effect, whenever the theme changes. The engine re-places the rest
#	of the dialog itself on a theme change; only the text's place is fixed at
#	construction, and only that is set here.
#
#	The margin the app's theme sets is the band plus the padding below it, so
#	the text's top is the margin as it stands. Commands that show a dialog call
#	fit with the dialog they are about to show, as the app's own screen does
#	with the dialogs in its scene.

extends Reference


static func fit(dialog: AcceptDialog) -> void:
	if dialog == null:
		return
	var label = dialog.get_label()
	if label == null:
		return
	var margin = float(dialog.get_constant("margin", "Dialogs"))
	var button_margin = float(dialog.get_constant("button_margin", "Dialogs"))
	label.margin_left = margin
	label.margin_top = margin
	label.margin_right = -margin
	label.margin_bottom = -button_margin - 10