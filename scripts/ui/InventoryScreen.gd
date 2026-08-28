extends Control

## Characters / Weapons / Relics, plus the free Domain Run that produces relics.

var main: Node
var start_tab: int = 0

var _tabs: TabContainer
var _relic_list: VBoxContainer
var _relic_status: Label

var _filter_slot := "all"
var _filter_set := "all"
var _filter_rarity := 0
var _sort_mode := "level"


func _ready() -> void:
	var box := UITheme.vbox(10)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(box)

	box.add_child(UITheme.heading("Inventory"))

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_tabs)

	_tabs.add_child(_characters_tab())
	_tabs.add_child(_weapons_tab())
	_tabs.add_child(_relics_tab())
	_tabs.current_tab = clampi(start_tab, 0, 2)

	PlayerData.inventory_changed.connect(_rebuild_relics)


# ---------------------------------------------------------------- characters

func _characters_tab() -> Control:
	var page := UITheme.vbox(10)
	page.name = "Characters"

	var owned: Array[String] = PlayerData.owned_character_ids()
	if owned.is_empty():
		page.add_child(UITheme.muted("No characters yet - go make a wish."))
		return page

	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for id in owned:
		grid.add_child(_character_card(id))
	page.add_child(UITheme.scroll(grid))
	return page


func _character_card(id: String) -> Control:
	var card := UITheme.rarity_panel(Database.item_rarity(id))
	var v := UITheme.vbox(4)
	card.add_child(v)
	v.add_child(UITheme.item_portrait(id, 120))
	v.add_child(UITheme.muted("C%d" % int(PlayerData.constellations.get(id, 0))))
	var b := UITheme.button("Details")
	b.pressed.connect(func(): main.show_character(id))
	v.add_child(b)
	return card


# ---------------------------------------------------------------- weapons

func _weapons_tab() -> Control:
	var page := UITheme.vbox(10)
	page.name = "Weapons"

	if PlayerData.refinements.is_empty():
		page.add_child(UITheme.muted("No weapons yet."))
		return page

	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var ids: Array = PlayerData.refinements.keys()
	ids.sort_custom(func(a, b): return Database.item_rarity(a) > Database.item_rarity(b))
	for id in ids:
		var w: WeaponDef = Database.weapons.get(id, null)
		if w == null:
			continue
		var r: int = int(PlayerData.refinements[id])
		var card := UITheme.rarity_panel(w.rarity)
		var v := UITheme.vbox(4)
		card.add_child(v)
		v.add_child(UITheme.item_portrait(id, 120, "relics"))
		v.add_child(UITheme.muted("R%d - Base ATK %d" % [r, int(w.base_atk)]))
		v.add_child(UITheme.muted("%s %s" % [
			Database.stat_display_name(w.sub_stat),
			Database.format_stat(w.sub_stat, w.sub_value_at_refinement(r)),
		], 11))
		grid.add_child(card)
	page.add_child(UITheme.scroll(grid))
	return page


# ---------------------------------------------------------------- relics

func _relics_tab() -> Control:
	var page := UITheme.vbox(10)
	page.name = "Relics"

	var top := UITheme.hbox(10)
	var domain := UITheme.button("Domain Run (free, 1-3 relics)")
	domain.pressed.connect(_on_domain_run)
	top.add_child(domain)
	_relic_status = UITheme.muted("")
	top.add_child(_relic_status)
	top.add_child(UITheme.spacer())
	page.add_child(top)

	var filters := UITheme.hbox(8)
	filters.add_child(UITheme.muted("Slot"))
	filters.add_child(_option(["all"] + Array(Database.relic_stats.get("slots", [])),
		func(v): _filter_slot = v))
	filters.add_child(UITheme.muted("Set"))
	var set_ids: Array = ["all"] + Database.relic_sets.keys()
	filters.add_child(_option(set_ids, func(v): _filter_set = v,
		func(v): return "All sets" if v == "all" else Database.relic_set_name(v)))
	filters.add_child(UITheme.muted("Rarity"))
	filters.add_child(_option(["0", "5", "4"], func(v): _filter_rarity = int(v),
		func(v): return "All" if v == "0" else v + "-star"))
	filters.add_child(UITheme.muted("Sort"))
	filters.add_child(_option(["level", "crit"], func(v): _sort_mode = v,
		func(v): return "By level" if v == "level" else "By crit value"))
	page.add_child(filters)

	_relic_list = UITheme.vbox(6)
	page.add_child(UITheme.scroll(_relic_list))
	_rebuild_relics()
	return page


func _option(values: Array, on_pick: Callable, labeler: Callable = Callable()) -> OptionButton:
	var ob := OptionButton.new()
	for v in values:
		var text: String = String(v).capitalize()
		if labeler.is_valid():
			text = String(labeler.call(String(v)))
		ob.add_item(text)
	ob.item_selected.connect(func(i: int):
		on_pick.call(String(values[i]))
		_rebuild_relics())
	return ob


func _on_domain_run() -> void:
	var got: Array[RelicInstance] = PlayerData.run_domain()
	var names: Array[String] = []
	for r in got:
		names.append("%d* %s %s" % [r.rarity, Database.relic_set_name(r.set_id), r.slot])
	_relic_status.text = "Found: " + ", ".join(names)


func _filtered_relics() -> Array[RelicInstance]:
	var out: Array[RelicInstance] = []
	for uid in PlayerData.relics:
		var r: RelicInstance = PlayerData.relics[uid]
		if _filter_slot != "all" and r.slot != _filter_slot:
			continue
		if _filter_set != "all" and r.set_id != _filter_set:
			continue
		if _filter_rarity != 0 and r.rarity != _filter_rarity:
			continue
		out.append(r)
	if _sort_mode == "crit":
		out.sort_custom(func(a, b): return a.crit_value() > b.crit_value())
	else:
		out.sort_custom(func(a, b): return a.level > b.level)
	return out


func _rebuild_relics() -> void:
	if _relic_list == null:
		return
	for c in _relic_list.get_children():
		c.queue_free()
	var list: Array[RelicInstance] = _filtered_relics()
	if list.is_empty():
		_relic_list.add_child(UITheme.muted("No relics match. Run a Domain."))
		return
	for r in list:
		_relic_list.add_child(relic_row(r, true))


## Shared by CharacterDetail's swap list. `with_tools` adds lock/upgrade buttons.
static func relic_row(r: RelicInstance, with_tools: bool) -> Control:
	var card := UITheme.rarity_panel(r.rarity)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var row := UITheme.hbox(12)
	card.add_child(row)

	var head := UITheme.vbox(2)
	head.custom_minimum_size.x = 230
	head.add_child(UITheme.label("%s  (%s)" % [Database.relic_set_name(r.set_id), r.slot], 14))
	head.add_child(UITheme.muted("%d-star   +%d / %d%s"
		% [r.rarity, r.level, r.max_level(), "   LOCKED" if r.locked else ""]))
	if r.equipped_by != "":
		head.add_child(UITheme.label("Equipped by %s" % Database.item_name(r.equipped_by), 11, UITheme.ACCENT))
	row.add_child(head)

	var stats := UITheme.vbox(2)
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(UITheme.label("%s  %s" % [
		Database.stat_display_name(r.main_stat),
		Database.format_stat(r.main_stat, r.main_value),
	], 14, Database.rarity_color(r.rarity)))
	for s in r.substats:
		var stat: String = String(s["stat"])
		stats.add_child(UITheme.muted("%s  %s   (%d rolls)" % [
			Database.stat_display_name(stat),
			Database.format_stat(stat, float(s["value"])),
			(s["rolls"] as Array).size(),
		], 12))
	row.add_child(stats)

	var cv := UITheme.vbox(2)
	cv.add_child(UITheme.muted("crit value"))
	cv.add_child(UITheme.label("%.1f" % (r.crit_value() * 100.0), 15))
	row.add_child(cv)

	if with_tools:
		var tools := UITheme.vbox(4)
		var lock := UITheme.button("Unlock" if r.locked else "Lock", 90)
		lock.pressed.connect(func(): PlayerData.toggle_lock(r.uid))
		tools.add_child(lock)
		var up := UITheme.button("+4 levels", 90)
		up.disabled = r.level >= r.max_level()
		up.pressed.connect(func(): PlayerData.upgrade_relic(r.uid, 4))
		tools.add_child(up)
		row.add_child(tools)

	return card
