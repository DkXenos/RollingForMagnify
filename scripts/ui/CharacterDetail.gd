extends Control

## Equip/unequip relics with live stat totals and a hover diff preview.

const InventoryScreen := preload("res://scripts/ui/InventoryScreen.gd")

var main: Node
var character_id: String = ""

var _slot_box: VBoxContainer
var _stat_box: VBoxContainer
var _swap_box: VBoxContainer
var _swap_title: Label
var _confirm: ConfirmationDialog

var _active_slot: String = ""
var _preview: RelicInstance = null


func _ready() -> void:
	var box := UITheme.vbox(10)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(box)

	var header := UITheme.hbox()
	var back := UITheme.button("< Inventory")
	back.pressed.connect(func(): main.show_inventory(0))
	header.add_child(back)
	header.add_child(UITheme.heading(Database.item_name(character_id)))
	header.add_child(UITheme.muted("C%d   %s" % [
		int(PlayerData.constellations.get(character_id, 0)),
		Database.item_subtitle(character_id),
	]))
	header.add_child(UITheme.spacer())
	box.add_child(header)

	var body := UITheme.hbox(14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)

	var left := UITheme.vbox(10)
	left.add_child(UITheme.item_portrait(character_id, 180))
	_stat_box = UITheme.vbox(3)
	var stat_panel := UITheme.make_panel()
	stat_panel.add_child(_stat_box)
	left.add_child(stat_panel)
	body.add_child(left)

	var mid := UITheme.vbox(8)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(UITheme.label("Relic slots", 16))
	_slot_box = UITheme.vbox(6)
	mid.add_child(UITheme.scroll(_slot_box))
	body.add_child(mid)

	var right := UITheme.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_swap_title = UITheme.label("Pick a slot to see candidates", 16)
	right.add_child(_swap_title)
	right.add_child(UITheme.muted("Hover a candidate to preview the stat change.", 11))
	_swap_box = UITheme.vbox(6)
	right.add_child(UITheme.scroll(_swap_box))
	body.add_child(right)

	_confirm = ConfirmationDialog.new()
	add_child(_confirm)

	PlayerData.inventory_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	_rebuild_slots()
	_rebuild_stats()
	_rebuild_swap_list()


# ---------------------------------------------------------------- slots

func _rebuild_slots() -> void:
	for c in _slot_box.get_children():
		c.queue_free()
	for slot in Database.relic_stats.get("slots", []):
		_slot_box.add_child(_slot_row(String(slot)))


func _slot_row(slot: String) -> Control:
	var r: RelicInstance = PlayerData.equipped_relic(character_id, slot)
	var card := UITheme.make_panel(UITheme.PANEL_HI if slot == _active_slot else UITheme.PANEL)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var row := UITheme.hbox(10)
	card.add_child(row)

	var info := UITheme.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(UITheme.label(slot.capitalize(), 14))
	if r == null:
		info.add_child(UITheme.muted("empty"))
	else:
		info.add_child(UITheme.label("%s +%d" % [Database.relic_set_name(r.set_id), r.level],
			13, Database.rarity_color(r.rarity)))
		info.add_child(UITheme.muted("%s %s" % [
			Database.stat_display_name(r.main_stat),
			Database.format_stat(r.main_stat, r.main_value),
		], 12))
	row.add_child(info)

	var pick := UITheme.button("Change", 90)
	pick.pressed.connect(func():
		_active_slot = slot
		_refresh())
	row.add_child(pick)

	if r != null:
		var off := UITheme.button("Unequip", 90)
		off.pressed.connect(func(): PlayerData.unequip_slot(character_id, slot))
		row.add_child(off)

	return card


# ---------------------------------------------------------------- stats

func _rebuild_stats() -> void:
	for c in _stat_box.get_children():
		c.queue_free()

	var now: Dictionary = PlayerData.character_stats(character_id)
	if now.is_empty():
		return
	var preview: Dictionary = now
	if _preview != null:
		preview = PlayerData.character_stats(character_id, _preview)

	var base: Dictionary = now["base"]
	_stat_box.add_child(UITheme.label("Base stats", 14))
	_stat_box.add_child(UITheme.muted("HP %d   ATK %d   DEF %d"
		% [int(base["hp"]), int(base["atk"]), int(base["def"])]))

	_stat_box.add_child(UITheme.hsep())
	_stat_box.add_child(UITheme.label("From relics", 14))
	var flat: Dictionary = now["relic_flat"]
	if flat.is_empty():
		_stat_box.add_child(UITheme.muted("nothing equipped"))
	else:
		var keys: Array = flat.keys()
		keys.sort()
		for k in keys:
			_stat_box.add_child(UITheme.muted("%s  +%s"
				% [Database.stat_display_name(k), Database.format_stat(k, float(flat[k]))], 12))

	_stat_box.add_child(UITheme.hsep())
	_stat_box.add_child(UITheme.label("Set bonuses", 14))
	var bonuses: Array = now["set_bonuses"]
	if bonuses.is_empty():
		_stat_box.add_child(UITheme.muted("none active"))
	for b in bonuses:
		var line := UITheme.muted("%s (%dpc): %s"
			% [b["set"], b["pieces"], Database.bonus_text(b["bonus"])], 11)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_stat_box.add_child(line)

	_stat_box.add_child(UITheme.hsep())
	_stat_box.add_child(UITheme.label("Final totals", 14))
	for entry in [
		["HP", "hp", false], ["ATK", "atk", false], ["DEF", "def", false],
		["CRIT Rate", "crit_rate", true], ["CRIT DMG", "crit_dmg", true],
		["Energy Recharge", "energy_recharge", true], ["Elemental Mastery", "elemental_mastery", false],
	]:
		_stat_box.add_child(_total_row(String(entry[0]), String(entry[1]), bool(entry[2]),
			now["totals"], preview["totals"]))


func _total_row(label: String, key: String, is_pct: bool, now: Dictionary, preview: Dictionary) -> Control:
	var row := UITheme.hbox(6)
	var name_label := UITheme.muted(label, 12)
	name_label.custom_minimum_size.x = 130
	row.add_child(name_label)

	var value: float = float(now[key])
	row.add_child(UITheme.label(("%.1f%%" % (value * 100.0)) if is_pct else ("%.0f" % value), 13))

	var delta: float = float(preview[key]) - value
	if _preview != null and absf(delta) > 0.0001:
		var text: String = ("%+.1f%%" % (delta * 100.0)) if is_pct else ("%+.0f" % delta)
		row.add_child(UITheme.label(text, 13, UITheme.GOOD if delta > 0.0 else UITheme.BAD))
	return row


# ---------------------------------------------------------------- swap list

func _rebuild_swap_list() -> void:
	for c in _swap_box.get_children():
		c.queue_free()
	if _active_slot == "":
		_swap_title.text = "Pick a slot to see candidates"
		return

	_swap_title.text = "Candidates for %s" % _active_slot.capitalize()
	var equipped_uid: String = ""
	var current: RelicInstance = PlayerData.equipped_relic(character_id, _active_slot)
	if current != null:
		equipped_uid = current.uid

	var candidates: Array[RelicInstance] = []
	for uid in PlayerData.relics:
		var r: RelicInstance = PlayerData.relics[uid]
		if r.slot == _active_slot and r.uid != equipped_uid:
			candidates.append(r)
	candidates.sort_custom(func(a, b): return a.crit_value() > b.crit_value())

	if candidates.is_empty():
		_swap_box.add_child(UITheme.muted("No other %s relics. Run a Domain." % _active_slot))
		return

	for r in candidates:
		_swap_box.add_child(_candidate_row(r))


func _candidate_row(r: RelicInstance) -> Control:
	var wrapper := UITheme.vbox(4)
	var row := InventoryScreen.relic_row(r, false)
	wrapper.add_child(row)

	# Hovering previews the swap; the totals panel redraws with green/red deltas.
	row.mouse_entered.connect(func():
		_preview = r
		_rebuild_stats())
	row.mouse_exited.connect(func():
		if _preview == r:
			_preview = null
			_rebuild_stats())

	var equip := UITheme.button("Equip")
	equip.pressed.connect(func(): _try_equip(r))
	wrapper.add_child(equip)
	return wrapper


func _try_equip(r: RelicInstance) -> void:
	if r.equipped_by != "" and r.equipped_by != character_id:
		_confirm.dialog_text = "%s is equipped by %s. Move it to %s?" % [
			Database.relic_set_name(r.set_id),
			Database.item_name(r.equipped_by),
			Database.item_name(character_id),
		]
		for c in _confirm.confirmed.get_connections():
			_confirm.confirmed.disconnect(c["callable"])
		_confirm.confirmed.connect(func(): _do_equip(r), CONNECT_ONE_SHOT)
		_confirm.popup_centered()
		return
	_do_equip(r)


func _do_equip(r: RelicInstance) -> void:
	_preview = null
	PlayerData.equip_relic(character_id, r.uid)
