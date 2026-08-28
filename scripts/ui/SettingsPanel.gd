extends Control

## Settings, debug tools, and base64 save export/import.

var _export_field: TextEdit
var _status: Label


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = UITheme.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UITheme.PAD)
	add_child(margin)

	var box := UITheme.vbox(10)
	margin.add_child(box)

	box.add_child(UITheme.heading("Settings", 18))

	box.add_child(_toggle("Skip pull animation", "skip_animation",
		"Bypasses the reveal tween entirely - for spamming pulls while testing."))
	box.add_child(_toggle("Capturing Radiance", "capturing_radiance",
		"When on, a lost 50/50 on the 3rd consecutive loss is converted to the featured character."))
	box.add_child(_toggle("Show debug buttons", "debug_buttons",
		"Reveals the +10000 primogems button on the wish screen."))

	box.add_child(UITheme.hsep())
	box.add_child(UITheme.heading("Save data", 16))

	var row := UITheme.hbox()
	var export_btn := UITheme.button("Export to field")
	export_btn.pressed.connect(_on_export)
	row.add_child(export_btn)
	var import_btn := UITheme.button("Import from field")
	import_btn.pressed.connect(_on_import)
	row.add_child(import_btn)
	var wipe := UITheme.button("Delete save")
	wipe.pressed.connect(_on_delete)
	row.add_child(wipe)
	box.add_child(row)

	_export_field = TextEdit.new()
	_export_field.custom_minimum_size.y = 130
	_export_field.placeholder_text = "base64 save string"
	_export_field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_export_field)

	_status = UITheme.muted("")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)

	if not OS.is_userfs_persistent():
		box.add_child(UITheme.label(
			"Warning: storage is not persistent in this session. Export your save to keep it.",
			12, UITheme.BAD))


func _toggle(text: String, key: String, tip: String) -> Control:
	var box := UITheme.vbox(2)
	var cb := CheckBox.new()
	cb.text = text
	cb.button_pressed = bool(PlayerData.get_setting(key))
	cb.toggled.connect(func(on: bool): PlayerData.set_setting(key, on))
	box.add_child(cb)
	var hint := UITheme.muted(tip, 11)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	return box


func _on_export() -> void:
	_export_field.text = SaveManager.export_save_base64()
	DisplayServer.clipboard_set(_export_field.text)
	_status.text = "Exported %d characters (also copied to clipboard)." % _export_field.text.length()


func _on_import() -> void:
	if SaveManager.import_save_base64(_export_field.text):
		_status.text = "Save imported."
	else:
		_status.text = "Import failed - check the string."


func _on_delete() -> void:
	SaveManager.delete_save()
	_status.text = "Save deleted, progress reset."
