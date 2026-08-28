extends Control

## Wish results:
##   1. one meteor cutscene for the batch, keyed to the best rarity pulled
##   2. per item, a two-phase reveal:
##        a. the element / weapon-type sigil, held for suspense
##        b. the full-bleed splash art with name, stars and category chips
##   3. a grid summary of the whole batch
##
## Clicking anywhere always advances one step: sigil -> splash -> next item.
## 3-star and 4-star pulls run through the sigil quickly; 5-stars linger.
## The Skip Animation setting jumps straight to the summary.

const MeteorCutscene := preload("res://scripts/ui/MeteorCutscene.gd")

enum Phase { CUTSCENE, SIGIL, SPLASH, SUMMARY }

## Per-rarity pacing for the sigil phase, and how long the splash fades in.
## Higher rarity = slower and more dramatic.
const PACING := {
	3: {"sigil_in": 0.12, "sigil_hold": 0.10, "scale_from": 0.86, "splash_in": 0.16,
		"sigil_px": 150, "wash": 0.30},
	4: {"sigil_in": 0.22, "sigil_hold": 0.24, "scale_from": 0.74, "splash_in": 0.26,
		"sigil_px": 185, "wash": 0.48},
	5: {"sigil_in": 0.55, "sigil_hold": 0.80, "scale_from": 0.48, "splash_in": 0.50,
		"sigil_px": 240, "wash": 0.80},
}

var main: Node
var banner: BannerDef
var results: Array[PullResult] = []

var _index: int = 0
var _phase: int = Phase.CUTSCENE
var _stage: Control
var _summary_root: Control
var _tween: Tween
var _sigil_timer: SceneTreeTimer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# This node is the click target for "click anywhere"; everything decorative
	# below it is IGNORE so events reach here instead of being swallowed.
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	_build_summary()

	if bool(PlayerData.get_setting("skip_animation")):
		_show_summary()
	else:
		_play_cutscene()


func _pacing(rarity: int) -> Dictionary:
	return PACING.get(rarity, PACING[3])


## The batch's cutscene tier is the best thing in it - a 10-pull containing a
## 5-star gets the 5-star meteor.
func _best_rarity() -> int:
	var best := 3
	for r in results:
		best = maxi(best, r.rarity)
	return best


# ---------------------------------------------------------------- cutscene

func _play_cutscene() -> void:
	_phase = Phase.CUTSCENE
	_clear_stage()
	var cutscene := MeteorCutscene.new()
	cutscene.rarity = _best_rarity()
	cutscene.finished.connect(_start_reveals)
	_stage.add_child(cutscene)


func _start_reveals() -> void:
	_index = 0
	_show_sigil()


# ---------------------------------------------------------------- phase a: sigil

func _show_sigil() -> void:
	_clear_stage()
	if _index >= results.size():
		_show_summary()
		return

	_phase = Phase.SIGIL
	var r: PullResult = results[_index]
	var p: Dictionary = _pacing(r.rarity)
	var rare: Color = Database.rarity_color(r.rarity)

	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(holder)

	# Rarity wash behind the sigil, so even the intro tells you what tier it is.
	var wash := TextureRect.new()
	wash.texture = UITheme.glow_texture(rare, 128, 1.0, float(p["wash"]))
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.stretch_mode = TextureRect.STRETCH_SCALE
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(wash)

	var sigil := UITheme.element_sigil(r.item_id, int(p["sigil_px"]))
	holder.add_child(sigil)

	# Chrome goes on the stage, not the holder: the holder scales up during the
	# intro and anything inside it would scale and drift with it.
	_add_chrome(_stage, "click to reveal")

	# Grow + fade in, then hold, then hand over to the splash. Clicking at any
	# point during this cuts straight through - see _advance().
	holder.modulate.a = 0.0
	holder.scale = Vector2.ONE * float(p["scale_from"])
	holder.pivot_offset = get_viewport_rect().size * 0.5

	if is_instance_valid(_tween):
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(holder, "modulate:a", 1.0, float(p["sigil_in"]))
	_tween.tween_property(holder, "scale", Vector2.ONE, float(p["sigil_in"]))\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	var total: float = float(p["sigil_in"]) + float(p["sigil_hold"])
	_sigil_timer = get_tree().create_timer(total)
	_sigil_timer.timeout.connect(_on_sigil_elapsed)


## Only auto-advance if the player has not already clicked past this sigil.
func _on_sigil_elapsed() -> void:
	if _phase == Phase.SIGIL:
		_show_splash()


# ---------------------------------------------------------------- phase b: splash

func _show_splash() -> void:
	_clear_stage()
	if _index >= results.size():
		_show_summary()
		return

	_phase = Phase.SPLASH
	var r: PullResult = results[_index]
	var p: Dictionary = _pacing(r.rarity)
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
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(caption)

	caption.add_child(UITheme.star_row(r.rarity, 24))
	caption.add_child(UITheme.over_art(Database.item_name(r.item_id), 46, Color.WHITE))

	var title: String = Database.item_title(r.item_id)
	if title != "":
		caption.add_child(UITheme.over_art(title, 16, UITheme.MUTED))

	caption.add_child(UITheme.item_badges(r.item_id))
	caption.add_child(UITheme.over_art(_status_text(r), 15,
		UITheme.GOOD if r.is_new else UITheme.MUTED))

	if r.rarity == 5:
		caption.add_child(UITheme.over_art("pity %d%s" % [r.pity_at_pull, _flip_text(r)],
			14, UITheme.ACCENT))

	_add_chrome(card, "click anywhere to continue")

	# Rarity flash, then fade the card in - slower for higher rarities.
	var flash := ColorRect.new()
	flash.color = Color(rare.r, rare.g, rare.b, 0.75)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(flash)

	card.modulate.a = 0.0
	if is_instance_valid(_tween):
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(flash, "color:a", 0.0, float(p["splash_in"]) + 0.10)
	_tween.tween_property(card, "modulate:a", 1.0, float(p["splash_in"]))


# ---------------------------------------------------------------- chrome

func _add_chrome(parent: Control, hint_text: String) -> void:
	var counter := UITheme.over_art("%d / %d" % [_index + 1, results.size()], 15, UITheme.MUTED)
	counter.set_anchors_preset(Control.PRESET_TOP_LEFT)
	counter.position = Vector2(20, 16)
	counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(counter)

	# Full-rect label aligned bottom-right: reliable regardless of layout timing.
	var hint := UITheme.over_art(hint_text, 13, UITheme.MUTED)
	hint.set_anchors_preset(Control.PRESET_FULL_RECT)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(hint)

	var skip := UITheme.button("Skip")
	skip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	skip.offset_right = -16
	skip.offset_top = 12
	skip.pressed.connect(_show_summary)
	_stage.add_child(skip)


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

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_advance()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_advance()


## One click = one step forward through the sequence.
func _advance() -> void:
	match _phase:
		Phase.CUTSCENE:
			_skip_cutscene()
		Phase.SIGIL:
			_show_splash()
		Phase.SPLASH:
			_index += 1
			_show_sigil()
		_:
			pass


func _skip_cutscene() -> void:
	for c in _stage.get_children():
		if c is MeteorCutscene:
			c.skip()
			return


# ---------------------------------------------------------------- summary

func _clear_stage() -> void:
	for c in _stage.get_children():
		c.queue_free()


func _show_summary() -> void:
	if is_instance_valid(_tween):
		_tween.kill()
	_phase = Phase.SUMMARY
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
