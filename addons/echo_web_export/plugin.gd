@tool
extends EditorPlugin
## Registers the web demo export plugin (export_plugin.gd). Editor only; nothing at runtime.

var _exp: EditorExportPlugin


func _enter_tree() -> void:
	_exp = preload("res://addons/echo_web_export/export_plugin.gd").new()
	add_export_plugin(_exp)


func _exit_tree() -> void:
	remove_export_plugin(_exp)
	_exp = null
