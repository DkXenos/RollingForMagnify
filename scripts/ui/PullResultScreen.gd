extends Control

## Wish results, Genshin-style:
##   1. one meteor cutscene for the batch, keyed to the best rarity pulled
##   2. one full-bleed splash art per item - name, title, star row and
##      element/weapon chips along the bottom, click anywhere to advance
##   3. a grid summary of the whole batch
##
## The Skip Animation setting jumps straight to step 3.

const MeteorCutscene := preload("res://scripts/ui/MeteorCutscene.gd")

var main: Node
var banner: BannerDef
var results: Array[PullResult] = []

var _index: int = 0
var _stage: Control          ## holds the cutscene, then the reveals
var _summary_root: Control
var _tween: Tween


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_stage)

	_build_summary()

	if bool(PlayerData.get_setting("skip_animation")):
		_show_summary()
	else:
		_play_cutscene()


## The batch's cutscene tier is the best thing in it - a 10-pull containing a
## 5-star gets the 5-star meteor.
func _best_rarity() -> int:
	var best := 3
	for r in results:
		best = maxi(best, r.rarity)
	return best


func _play_cutscene() -> void:
	_clear_stage()
	var cutscene := MeteorCutscene.new()
	cutscene.rarity = _best_rarity()
	cutscene.finished.connect(_start_reveals)
	_stage.add_child(cutscene)


func _start_reveals() -> void:
	_index = 0
	_show_reveal()


# ---------------------------------------------------------------- reveal

func _show_reveal() -> void:
	_clear_stage()
	if _index >= results.size():
		_show_summary()
		return

	var r: PullResult = results[_index]
	var rare: Color = Database.rarity_color(r.rarity)

	var card := Control.new()
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(card)

	# Splash art fills the screen; the scrim keeps the caption legible over
	# whatever art ends up here.
	card.add_child(UITheme.splash(r.item_id))
	card.add_child(UITheme.bottom_scrim(0.55, 0.94))

	# A thin rarity-coloured band along the very bottom, not a full-screen wash.
	var band := ColorRect.new()
	band.color = Color(rare.r, rare.g, rare.b, 0.9)
	band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	band.grow_vertical = Control.GROW_DIRECTION_BEGIN
	band.custom_minimum_size.y = 4
	band.offset_top = -4
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(band)

	# --- bottom-left caption block
	var caption := UITheme.vbox(8)
	caption.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	caption.offset_left = 48
	caption.offset_bottom = -56
	card.add_child(caption)

	caption.add_child(UITheme.star_row(r.rarity, 24))
	caption.add_child(UITheme.over_art(Database.item_name(r.item_id), 46, Color.WHITE))

	var title: String = Database.item_title(r.item_id)
	if title != "":
		caption.add_child(UITheme.over_art(title, 16, UITheme.MUTED))

	# Category chips: element + weapon type, with logos when the art exists.
	caption.add_child(UITheme.item_badges(r.item_id))

	var status := UITheme.over_art(_status_text(r), 15,
		UITheme.GOOD if r.is_new else UITheme.MUTED)
	caption.add_child(status)

	if r.rarity == 5:
		caption.add_child(UITheme.over_art("pity %d%s" % [r.pity_at_pull, _flip_text(r)],
			14, UITheme.ACCENT))

	# --- corner chrome
	var counter := UITheme.over_art("%d / %d" % [_index + 1, results.size()], 15, UITheme.MUTED)
	counter.set_anchors_preset(Control.PRESET_TOP_LEFT)
	counter.position = Vector2(20, 16)
	card.add_child(counter)

	var hint := UITheme.over_art("click anywhere to continue", 13, UITheme.MUTED)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.offset_right = -24
	hint.offset_bottom = -20
	card.add_child(hint)

	var skip := UITheme.button("Skip")
	skip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	skip.offset_right = -16
	skip.offset_top = 12
	skip.pressed.connect(_show_summary)
	_stage.add_child(skip)

	_animate_in(card, rare)


func _animate_in(card: Control, rare: Color) -> void:
	if is_instance_valid(_tween):
		_tween.kill()

	var flash := ColorRect.new()
	flash.color = Color(rare.r, rare.g, rare.b, 0.75)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(flash)

	card.modulate.a = 0.0
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(flash, "color:a", 0.0, 0.40)
	_tween.tween_property(card, "modulate:a", 1.0, 0.30)


func _status_text(r: PullResult) -> String:
	if r.is_new:
		return "NEW"
	if r.overflow_starglitter > 0:
		return "maxed  -  +%d Starglitter" % r.overflow_starglitter
	if r.item_kind == "character":
		return "Constellation %d" % r.constellation_after
	return "Refinement %d" % r.constellation_after


func _flip_text(r: PullResult) -> String:
	match r.won_5050:
		1: return "  -  won 50/50"
		0: return "  -  lost 50/50"
		_: return "  -  guaranteed"


# ---------------------------------------------------------------- input

## Unhandled, so the Skip button still gets its click first.
func _unhandled_input(event: InputEvent) -> void:
	if _summary_root.visible:
		return
	var advance := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance = true
	elif event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
		advance = true
	if not advance:
		return
	get_viewport().set_input_as_handled()
	# A click during the cutscene skips it; the cutscene handles that itself.
	if _stage.get_child_count() > 0 and _stage.get_child(0) is MeteorCutscene:
		return
	_index += 1
	_show_reveal()


# ---------------------------------------------------------------- summary

func _clear_stage() -> void:
	for c in _stage.get_children():
		c.queue_free()


func _show_summary() -> void:
	if is_instance_valid(_tween):
		_tween.kill()
	_clear_stage()
	_stage.visible = false
	_summary_root.visible = true


func _build_summary() -> void:
	_summary_root = Control.new()
	_summary_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_summary_root.visible = false
	add_child(_summary_root)

	var box := UITheme.vbox(12)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 16
	box.offset_right = -16
	box.offset_top = 12
	box.offset_bottom = -12
	_summary_root.add_child(box)

	box.add_child(UITheme.heading("%d wish(es) on %s" % [results.size(), banner.name]))

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for r in results:
		grid.add_child(_summary_card(r))
	box.add_child(UITheme.scroll(grid))

	var row := UITheme.hbox(10)
	var again := UITheme.button("Back to banner", 170)
	again.pressed.connect(func(): main.show_wish(banner))
	row.add_child(again)
	var inv := UITheme.button("Inventory", 170)
	inv.pressed.connect(func(): main.show_inventory(0))
	row.add_child(inv)
	box.add_child(row)


func _summary_card(r: PullResult) -> Control:
	var card := UITheme.rarity_panel(r.rarity)
	var v := UITheme.vbox(4)
	card.add_child(v)
	v.add_child(UITheme.item_portrait(r.item_id, 110, _subdir(r)))
	v.add_child(UITheme.stars(r.rarity))
	v.add_child(UITheme.muted(_status_text(r), 11))
	if r.rarity == 5:
		v.add_child(UITheme.label("pity %d%s" % [r.pity_at_pull, _flip_text(r)], 11, UITheme.ACCENT))
	return card


func _subdir(r: PullResult) -> String:
	return "characters" if r.item_kind == "character" else "relics"
