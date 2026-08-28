extends Control

## Genshin-style wish screen. This is also the banner selector: the strip of
## banner tabs across the top replaces the old separate BannerSelect screen.
##
##   +--------------------------------------------------------------+
##   |  <   [ banner ] [ banner ] [ banner ]   >      <- banner wheel|
##   |                                                               |
##   |                    banner key art (centre)                    |
##   |                                                               |
##   |  [ character info ]                      [ Wish x1 ][ x10 ]   |
##   +--------------------------------------------------------------+
##
## ART DROP-IN: assets/banners/{banner_id}.png for the key art. Without it the
## featured 5-star's splash is used, and without that a generated placeholder.

var main: Node
var banner: BannerDef

var _tab_strip: HBoxContainer
var _art_layer: Control
var _info_box: VBoxContainer
var _pull1: Button
var _pull10: Button
var _fate_label: Label
var _notice: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if banner == null and not Database.banners.is_empty():
		banner = Database.banners[0]
	_build()
	PlayerData.wallet_changed.connect(_refresh)
	_refresh()


func _build() -> void:
	# --- layer 1: banner key art, full bleed behind everything
	_art_layer = Control.new()
	_art_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art_layer)

	# --- layer 2: chrome
	var chrome := Control.new()
	chrome.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(chrome)

	_build_tab_strip(chrome)
	_build_info_panel(chrome)
	_build_wish_buttons(chrome)


# ---------------------------------------------------------------- banner wheel

func _build_tab_strip(parent: Control) -> void:
	var wrap := UITheme.hbox(8)
	wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.offset_top = 8
	parent.add_child(wrap)

	wrap.add_child(_arrow("<", -1))

	_tab_strip = UITheme.hbox(6)
	_tab_strip.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.add_child(_tab_strip)

	wrap.add_child(_arrow(">", 1))


func _arrow(glyph: String, step: int) -> Button:
	var b := UITheme.button(glyph, 40)
	b.pressed.connect(func(): _step_banner(step))
	return b


func _step_banner(step: int) -> void:
	var all := Database.banners
	if all.is_empty():
		return
	var i: int = all.find(banner)
	main.show_wish(all[wrapi(i + step, 0, all.size())])


func _rebuild_tabs() -> void:
	for c in _tab_strip.get_children():
		c.queue_free()
	for b in Database.banners:
		var active: bool = (b.id == banner.id)
		var tab := UITheme.button(b.name, 150)
		tab.custom_minimum_size.y = 44
		var sb := UITheme.panel_style(
			UITheme.PANEL_HI if active else Color(0, 0, 0, 0.5),
			Database.rarity_color(5) if active else UITheme.LINE,
			2 if active else 1)
		for state in ["normal", "hover", "pressed", "focus"]:
			tab.add_theme_stylebox_override(state, sb)
		tab.add_theme_color_override("font_color", UITheme.TEXT if active else UITheme.MUTED)
		tab.pressed.connect(func(): main.show_wish(b))
		_tab_strip.add_child(tab)


# ---------------------------------------------------------------- bottom left

func _build_info_panel(parent: Control) -> void:
	var holder := UITheme.make_panel(Color(0, 0, 0, 0.55), UITheme.LINE, 1)
	holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.offset_left = 16
	holder.offset_bottom = -16
	holder.custom_minimum_size.x = 380
	parent.add_child(holder)

	_info_box = UITheme.vbox(6)
	holder.add_child(_info_box)


func _rebuild_info() -> void:
	for c in _info_box.get_children():
		c.queue_free()

	var p: Dictionary = PlayerData.pity_info(banner)

	# Featured character block: portrait, name, title, element + weapon chips.
	if not banner.featured_5star.is_empty():
		var star_id: String = banner.featured_5star[0]
		var row := UITheme.hbox(10)
		row.add_child(UITheme.item_portrait(star_id, 72, _subdir(star_id)))

		var who := UITheme.vbox(3)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.add_child(UITheme.over_art(Database.item_name(star_id), 20))
		var title: String = Database.item_title(star_id)
		if title != "":
			who.add_child(UITheme.muted(title, 12))
		who.add_child(UITheme.item_badges(star_id))
		row.add_child(who)
		_info_box.add_child(row)

	if banner.featured_5star.size() > 1:
		var others := UITheme.hbox(6)
		for i in range(1, banner.featured_5star.size()):
			var id: String = banner.featured_5star[i]
			others.add_child(UITheme.item_portrait(id, 56, _subdir(id)))
		_info_box.add_child(others)

	if not banner.featured_4star.is_empty():
		_info_box.add_child(UITheme.muted("Featured 4-star", 11))
		var f4 := UITheme.hbox(5)
		for id in banner.featured_4star:
			f4.add_child(UITheme.item_portrait(id, 46, _subdir(id)))
		_info_box.add_child(f4)

	_info_box.add_child(UITheme.hsep())

	# Pity block.
	_info_box.add_child(UITheme.label("5-star pity  %d / %d" % [p["pity5"], p["hard5"]], 15))
	var bar := ProgressBar.new()
	bar.max_value = p["hard5"]
	bar.value = p["pity5"]
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	_info_box.add_child(bar)
	_info_box.add_child(UITheme.muted("next pull %.2f%%   -   4-star pity %d / %d" % [
		float(p["next_5star_chance"]) * 100.0, p["pity4"], p["hard4"]], 11))

	if bool(banner.r("uses_5050", false)):
		if p["guaranteed_5star"]:
			_info_box.add_child(UITheme.label("Next 5-star GUARANTEED featured", 13, UITheme.GOOD))
		else:
			_info_box.add_child(UITheme.muted("Next 5-star is a 50/50", 12))

	if bool(banner.r("uses_epitomized", false)):
		_info_box.add_child(_epitomized_block(p))


func _epitomized_block(p: Dictionary) -> Control:
	var v := UITheme.vbox(4)
	v.add_child(UITheme.hsep())
	v.add_child(UITheme.label("Epitomized Path   Fate Points %d / %d"
		% [p["fate_points"], int(banner.r("fate_points_needed", 1))], 13, UITheme.ACCENT))
	var row := UITheme.hbox(6)
	for id in banner.featured_5star:
		var b := UITheme.button(Database.item_name(id))
		b.toggle_mode = true
		b.button_pressed = (id == String(p["epitomized_choice"]))
		b.pressed.connect(func():
			PlayerData.set_epitomized_choice(banner, id)
			main.show_wish(banner))
		row.add_child(b)
	v.add_child(row)
	v.add_child(UITheme.muted("Switching your pick resets Fate Points.", 10))
	return v


# ---------------------------------------------------------------- bottom right

func _build_wish_buttons(parent: Control) -> void:
	var col := UITheme.vbox(8)
	col.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.offset_right = -16
	col.offset_bottom = -16
	col.alignment = BoxContainer.ALIGNMENT_END
	parent.add_child(col)

	_notice = UITheme.over_art("", 12, UITheme.BAD)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_notice)

	_fate_label = UITheme.over_art("", 13, UITheme.MUTED)
	_fate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_fate_label)

	var row := UITheme.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_END
	_pull1 = _wish_button("Wish x1", 1)
	_pull10 = _wish_button("Wish x10", 10)
	row.add_child(_pull1)
	row.add_child(_pull10)
	col.add_child(row)

	if bool(PlayerData.get_setting("debug_buttons")):
		var debug := UITheme.button("+10000 Primogems")
		debug.pressed.connect(func(): PlayerData.debug_add_primogems(10000))
		col.add_child(debug)


func _wish_button(text: String, count: int) -> Button:
	var b := UITheme.button(text, 190)
	b.custom_minimum_size.y = 58
	b.add_theme_font_size_override("font_size", 18)
	var sb := UITheme.panel_style(Color("#2b2f3c"), Database.rarity_color(5), 2)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, sb)
	b.pressed.connect(func(): _do_pull(count))
	return b


# ---------------------------------------------------------------- state

func _refresh() -> void:
	for c in _art_layer.get_children():
		c.queue_free()
	_art_layer.add_child(UITheme.banner_art(banner))
	_art_layer.add_child(UITheme.bottom_scrim(0.5, 0.9))

	var banner_title := UITheme.over_art(banner.name, 30)
	banner_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner_title.position.y = 74
	_art_layer.add_child(banner_title)

	_rebuild_tabs()
	_rebuild_info()

	var have: int = PlayerData.fate_count(banner)
	var currency := "Acquaint Fate" if banner.currency() == "acquaint_fate" else "Intertwined Fate"
	_fate_label.text = "%s  x%d      (%d primogems buys one)" % [
		currency, have, PlayerData.PRIMOS_PER_FATE]
	_pull1.disabled = not PlayerData.can_pull(banner, 1)
	_pull10.disabled = not PlayerData.can_pull(banner, 10)
	_notice.text = ""


func _do_pull(count: int) -> void:
	var results: Array[PullResult] = PlayerData.do_pull(banner, count)
	if results.is_empty():
		_notice.text = "Not enough currency for %d wish(es)." % count
		return
	main.show_pull_results(banner, results)


func _subdir(id: String) -> String:
	return "characters" if Database.item_kind(id) == "character" else "relics"
