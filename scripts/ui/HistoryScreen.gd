extends Control

## Last 500 pulls per banner type, plus the summary stats block.

var main: Node


func _ready() -> void:
	var box := UITheme.vbox(10)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(box)

	box.add_child(UITheme.heading("Wish History"))

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(tabs)
	for t in PlayerData.PITY_TYPES:
		tabs.add_child(_page(String(t)))


func _page(banner_type: String) -> Control:
	var page := UITheme.vbox(10)
	page.name = banner_type.capitalize()

	var stats: Dictionary = PlayerData.history_stats(banner_type)
	var panel := UITheme.make_panel(UITheme.PANEL_HI)
	var row := UITheme.hbox(24)
	panel.add_child(row)
	row.add_child(_stat("Total pulls", str(stats["total"])))
	row.add_child(_stat("5-star", str(stats["five_star"])))
	row.add_child(_stat("4-star", str(stats["four_star"])))
	row.add_child(_stat("Average 5-star pity", "%.1f" % float(stats["avg_5star_pity"])))
	row.add_child(_stat("50/50 win rate", "%.1f%% (%d flips)"
		% [float(stats["win_rate_5050"]) * 100.0, int(stats["flips"])]))
	page.add_child(panel)

	var log: Array = PlayerData.history.get(banner_type, [])
	if log.is_empty():
		page.add_child(UITheme.muted("No pulls on this banner type yet."))
		return page

	var list := UITheme.vbox(3)
	# Newest first.
	for i in range(log.size() - 1, -1, -1):
		list.add_child(_entry(log[i], i + 1))
	page.add_child(UITheme.scroll(list))
	return page


func _stat(label: String, value: String) -> Control:
	var v := UITheme.vbox(2)
	v.add_child(UITheme.muted(label, 11))
	v.add_child(UITheme.label(value, 16))
	return v


func _entry(e: Dictionary, ordinal: int) -> Control:
	var rarity: int = int(e.get("rarity", 3))
	var row := UITheme.hbox(10)

	var idx := UITheme.muted("#%d" % ordinal, 11)
	idx.custom_minimum_size.x = 50
	row.add_child(idx)

	var name_label := UITheme.label(Database.item_name(String(e.get("item_id", ""))),
		13, Database.rarity_color(rarity))
	name_label.custom_minimum_size.x = 200
	row.add_child(name_label)

	var stars := UITheme.stars(rarity)
	stars.custom_minimum_size.x = 50
	row.add_child(stars)

	var pity := UITheme.muted("pity %d" % int(e.get("pity_at_pull", 0)), 12)
	pity.custom_minimum_size.x = 80
	row.add_child(pity)

	if rarity == 5:
		match int(e.get("won_5050", -1)):
			1: row.add_child(UITheme.label("won 50/50", 12, UITheme.GOOD))
			0: row.add_child(UITheme.label("lost 50/50", 12, UITheme.BAD))
			_: row.add_child(UITheme.muted("guaranteed", 12))

	if bool(e.get("is_new", false)):
		row.add_child(UITheme.label("NEW", 12, UITheme.GOOD))
	elif int(e.get("overflow_starglitter", 0)) > 0:
		row.add_child(UITheme.muted("+%d starglitter" % int(e["overflow_starglitter"]), 12))
	elif int(e.get("constellation_after", -1)) >= 0:
		var kind: String = String(e.get("item_kind", "character"))
		row.add_child(UITheme.muted("%s%d" % ["C" if kind == "character" else "R",
			int(e["constellation_after"])], 12))

	row.add_child(UITheme.spacer())
	return row
