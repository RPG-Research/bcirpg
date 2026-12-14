#REFUSING CONTENT:
#	Stand-in window content that can refuse its close, so a test can check that
#	a panel asks its content before it goes. It also remembers whether it was
#	asked at all, which is what tells a close that went through the asking from
#	one that went straight to the tree.

extends Control

var may_close = false
var asked = false


func confirm_close() -> bool:
	asked = true
	return may_close
