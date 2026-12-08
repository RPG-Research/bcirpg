#REFUSING CONTENT:
#	Stand-in window content that can refuse its close, so a test can check that
#	a panel asks its content before it goes.

extends Control

var may_close = false


func confirm_close() -> bool:
	return may_close